extends CharacterBody2D
class_name SlimeEnemy

@export_enum("Small", "Medium", "Large") var slime_size: int = 2
@export var fuse_after_seconds: float = 8.0
@export var fusion_range: float = 90.0
@export var safe_distance_multiplier: float = 3.0
@export var target_group: String = "player"

@onready var visual: Node2D = $Visual
@onready var sprite: AnimatedSprite2D = $Visual/Sprite
@onready var collision: CollisionShape2D = $CollisionShape2D

var max_hp: int = 0
var current_hp: int = 0
var move_speed: float = 0.0
var contact_damage: int = 0
var _health_fill: ColorRect
var _target: Node2D
var _slime_scene: PackedScene
var _undamaged_time: float = 0.0
var _attack_timer: float = 0.0
var _is_dead: bool = false
var _is_fusing: bool = false
var _passive_after_split: bool = false
var _death_animation_finished: bool = false

func _ready() -> void:
	_configure_size()
	current_hp = max_hp
	if not sprite.animation_finished.is_connected(_on_animation_finished):
		sprite.animation_finished.connect(_on_animation_finished)
	sprite.play("idle")
	_create_health_bar()
	_update_health_bar()
	_slime_scene = load("res://scene/slime.tscn") as PackedScene
	if _slime_scene == null:
		push_error("Could not load res://scene/slime.tscn")
	_find_target()
	_clamp_to_viewport()

func _configure_size() -> void:
	var visual_scale: float
	var collision_radius: float
	match slime_size:
		0:
			max_hp = 25
			move_speed = 145.0
			contact_damage = 5
			visual_scale = 0.5
			collision_radius = 12.5
		1:
			max_hp = 70
			move_speed = 105.0
			contact_damage = 10
			visual_scale = 0.75
			collision_radius = 17.5
		_:
			slime_size = 2
			max_hp = 180
			move_speed = 75.0
			contact_damage = 20
			visual_scale = 1.0
			collision_radius = 23.75

	visual.scale = Vector2.ONE * visual_scale
	var unique_shape := collision.shape.duplicate() as CircleShape2D
	collision.shape = unique_shape
	unique_shape.radius = collision_radius

func _create_health_bar() -> void:
	var scale_factor := visual.scale.x
	var background := ColorRect.new()
	background.position = Vector2(-22.0, -30.0) * scale_factor
	background.size = Vector2(44.0, 5.0) * scale_factor
	background.color = Color(0.08, 0.08, 0.08, 0.9)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.z_index = 5
	add_child(background)

	_health_fill = ColorRect.new()
	_health_fill.position = Vector2(1.0, 1.0) * scale_factor
	_health_fill.size = Vector2(42.0, 3.0) * scale_factor
	_health_fill.color = Color(0.85, 0.12, 0.12)
	_health_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.add_child(_health_fill)

func _update_health_bar() -> void:
	if _health_fill == null:
		return
	var full_width := 42.0 * visual.scale.x
	_health_fill.size.x = full_width * clampf(float(current_hp) / float(max_hp), 0.0, 1.0)

func _physics_process(delta: float) -> void:
	if _is_dead or _is_fusing:
		return

	_undamaged_time += delta
	_attack_timer = maxf(_attack_timer - delta, 0.0)
	if _target == null or not is_instance_valid(_target):
		_find_target()
	if _try_fuse():
		return
	if _target == null:
		velocity = Vector2.ZERO
		move_and_slide()
		_clamp_to_viewport()
		_play_motion_animation("idle")
		return

	if _passive_after_split:
		_retreat_from_player()
		return

	_chase_and_attack()

func _find_target() -> void:
	var targets: Array[Node] = get_tree().get_nodes_in_group(target_group)
	if not targets.is_empty() and targets[0] is Node2D:
		_target = targets[0]

func _chase_and_attack() -> void:
	var to_target := _target.global_position - global_position
	var direction := to_target.normalized() if to_target.length_squared() > 0.0 else Vector2.RIGHT
	sprite.flip_h = direction.x < 0.0
	var contact_distance := _get_collision_radius(collision, direction)
	var target_collision := _target.get_node_or_null("CollisionShape2D") as CollisionShape2D
	contact_distance += _get_collision_radius(target_collision, direction) + 12.0

	if to_target.length() > contact_distance:
		velocity = direction * move_speed
		_play_motion_animation("walk")
	else:
		velocity = Vector2.ZERO
		if _attack_timer <= 0.0 and _target.has_method("take_damage"):
			_target.take_damage(contact_damage)
			_attack_timer = 1.0
			_play_action_animation("attack")
		else:
			_play_motion_animation("idle")
	move_and_slide()
	_clamp_to_viewport()

func _retreat_from_player() -> void:
	var to_player := _target.global_position - global_position
	var distance := to_player.length()
	if distance < _get_safe_distance():
		var away := -to_player.normalized() if distance > 0.0 else Vector2.RIGHT
		velocity = away * move_speed * 1.25
		sprite.flip_h = away.x < 0.0
		_play_motion_animation("walk")
	else:
		velocity = Vector2.ZERO
		_play_motion_animation("idle")
	move_and_slide()
	_clamp_to_viewport()

func _clamp_to_viewport() -> void:
	var viewport_rect := get_viewport().get_visible_rect()
	var half_size := Vector2.ZERO
	if collision.shape != null:
		half_size = collision.shape.get_rect().size * collision.global_scale.abs() * 0.5

	var min_position := viewport_rect.position + half_size
	var max_position := viewport_rect.end - half_size
	var viewport_center := viewport_rect.position + viewport_rect.size * 0.5
	if min_position.x > max_position.x:
		min_position.x = viewport_center.x
		max_position.x = viewport_center.x
	if min_position.y > max_position.y:
		min_position.y = viewport_center.y
		max_position.y = viewport_center.y
	global_position = global_position.clamp(min_position, max_position)

func _get_safe_distance() -> float:
	var player_attack_range := 100.0
	var sword_pivot := _target.get_node_or_null("swordpivot")
	if sword_pivot != null:
		var configured_range: Variant = sword_pivot.get("max_radius")
		if configured_range is float or configured_range is int:
			player_attack_range = float(configured_range) * absf(sword_pivot.global_scale.x)
	return player_attack_range * safe_distance_multiplier

func _get_collision_radius(shape_node: CollisionShape2D, direction: Vector2) -> float:
	if shape_node == null or shape_node.shape == null:
		return 0.0
	var half_size := shape_node.shape.get_rect().size * shape_node.global_scale.abs() * 0.5
	return absf(direction.x) * half_size.x + absf(direction.y) * half_size.y

func _try_fuse() -> bool:
	if slime_size >= 2 or _undamaged_time < fuse_after_seconds:
		return false

	for candidate in get_tree().get_nodes_in_group("slimes"):
		if candidate == self or not (candidate is SlimeEnemy):
			continue
		var other := candidate as SlimeEnemy
		if not _can_fuse_with(other):
			continue

		var merged_size := slime_size + 1
		var merged_position := (global_position + other.global_position) * 0.5
		var merged := _spawn_slime(merged_size, merged_position, false)
		if merged == null:
			return false

		_is_fusing = true
		other._is_fusing = true
		_disable_collision()
		other._disable_collision()
		_is_dead = true
		other._is_dead = true
		queue_free()
		other.queue_free()
		return true
	return false

func _can_fuse_with(other: SlimeEnemy) -> bool:
	return (
		not other._is_dead
		and not other._is_fusing
		and other.slime_size == slime_size
		and other._undamaged_time >= other.fuse_after_seconds
		and global_position.distance_to(other.global_position) <= fusion_range
	)

func _spawn_slime(size: int, spawn_position: Vector2, passive: bool) -> SlimeEnemy:
	if _slime_scene == null:
		push_error("Cannot spawn slime because its scene failed to load")
		return null
	var instance := _slime_scene.instantiate() as SlimeEnemy
	if instance == null:
		push_error("The slime scene root must use SlimeEnemy")
		return null
	instance.slime_size = size
	instance._passive_after_split = passive
	var room_parent := get_parent()
	if room_parent == null:
		push_error("Cannot spawn a split slime without its room parent")
		return null
	room_parent.add_child(instance)
	instance.global_position = spawn_position
	return instance

func take_damage(amount: int) -> void:
	if _is_dead or amount <= 0:
		return
	_undamaged_time = 0.0
	current_hp -= amount
	_update_health_bar()
	if current_hp <= 0:
		_die()
	else:
		_play_action_animation("hurt")

func _die() -> void:
	if _is_dead:
		return
	_is_dead = true
	_disable_collision()
	sprite.play("death")

func _finish_death() -> void:
	if _death_animation_finished:
		return
	_death_animation_finished = true
	if slime_size == 0:
		queue_free()
		return

	var away := Vector2.UP
	if _target != null and is_instance_valid(_target):
		away = (global_position - _target.global_position).normalized()
	if away == Vector2.ZERO:
		away = Vector2.UP
	var side := away.orthogonal()
	var child_size := slime_size - 1
	for offset in [-1.0, 1.0]:
		var spawn_position: Vector2 = global_position + away * 16.0 + side * 18.0 * offset
		_spawn_slime(child_size, spawn_position, true)
	queue_free()

func _play_motion_animation(animation_name: String) -> void:
	if sprite.is_playing() and sprite.animation in ["attack", "hurt", "death"]:
		return
	if sprite.animation != animation_name or not sprite.is_playing():
		sprite.play(animation_name)

func _play_action_animation(animation_name: String) -> void:
	if sprite.animation != animation_name or not sprite.is_playing():
		sprite.play(animation_name)

func _on_animation_finished() -> void:
	if _is_dead and sprite.animation == "death":
		_finish_death()

func _disable_collision() -> void:
	collision_layer = 0
	collision_mask = 0
	collision.set_deferred("disabled", true)

func is_alive() -> bool:
	return not _is_dead or (not _is_fusing and slime_size > 0 and not _death_animation_finished)
