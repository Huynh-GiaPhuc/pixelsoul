extends CharacterBody2D

@export_group("Chỉ số Enemy")
@export var max_hp: int = 100
@export var move_speed: float = 120.0
@export var attack_damage: int = 15
@export var attack_range: float = 45.0
@export var attack_cooldown: float = 1.0

@export_group("Đòn đánh thứ hai")
@export var attack2_damage: int = 30
@export var attack2_range: float = 85.0
@export var attack2_cooldown: float = 1.8
@export var attack_hit_frame: int = 3
@export var attack2_hit_frame: int = 4

@export_group("Mục tiêu")
@export var target_group: String = "player"

@onready var sprite: AnimatedSprite2D = $Sprite2D
@onready var collision: CollisionShape2D = $CollisionShape2D

var current_hp: int = 0
var _health_fill: ColorRect
var _target: Node2D = null
var _attack_timer: float = 0.0
var _attack2_timer: float = 0.0
var _is_dead: bool = false
var _active_attack: String = ""
var _active_attack_range: float = 0.0
var _active_hit_frame: int = 0
var _active_attack_damage: int = 0
var _attack_hit_applied: bool = false
var _attack_warning: Label
var _attack_hitbox_fill: Polygon2D
var _attack_hitbox_outline: Line2D
var _warning_pulse: float = 0.0

func _ready() -> void:
	add_to_group("enemy")
	current_hp = max_hp
	_create_collision_outline()
	_create_health_bar()
	_create_attack_warning()
	_create_attack_hitbox()
	_update_health_bar()
	if not sprite.animation_finished.is_connected(_on_animation_finished):
		sprite.animation_finished.connect(_on_animation_finished)
	sprite.play("default")
	_find_target()
	_clamp_to_viewport()

func _create_health_bar() -> void:
	var background := ColorRect.new()
	background.position = Vector2(-30.0, -65.0)
	background.size = Vector2(60.0, 8.0)
	background.color = Color(0.08, 0.08, 0.08, 0.9)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.z_index = 5
	add_child(background)

	_health_fill = ColorRect.new()
	_health_fill.position = Vector2.ONE
	_health_fill.size = Vector2(58.0, 6.0)
	_health_fill.color = Color(0.85, 0.12, 0.12)
	_health_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.add_child(_health_fill)

func _update_health_bar() -> void:
	var health_ratio := 0.0
	if max_hp > 0:
		health_ratio = clampf(float(current_hp) / float(max_hp), 0.0, 1.0)
	_health_fill.size.x = 58.0 * health_ratio

func _create_attack_warning() -> void:
	_attack_warning = Label.new()
	_attack_warning.position = Vector2(-48.0, -104.0)
	_attack_warning.size = Vector2(96.0, 36.0)
	_attack_warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_attack_warning.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_attack_warning.add_theme_font_size_override("font_size", 22)
	_attack_warning.add_theme_color_override("font_color", Color(1.0, 0.12, 0.06))
	_attack_warning.add_theme_color_override("font_outline_color", Color(0.1, 0.02, 0.02))
	_attack_warning.add_theme_constant_override("outline_size", 5)
	_attack_warning.z_index = 10
	_attack_warning.visible = false
	add_child(_attack_warning)

func _create_collision_outline() -> void:
	if collision.shape == null:
		return
	var rect := collision.shape.get_rect()
	var outline := Line2D.new()
	outline.points = PackedVector2Array([
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y)
	])
	outline.closed = true
	outline.width = 2.0
	outline.default_color = Color(1.0, 0.8, 0.18, 0.85)
	outline.z_index = 3
	collision.add_child(outline)

func _create_attack_hitbox() -> void:
	_attack_hitbox_fill = Polygon2D.new()
	_attack_hitbox_fill.color = Color(1.0, 0.05, 0.03, 0.16)
	_attack_hitbox_fill.z_index = 0
	_attack_hitbox_fill.visible = false
	add_child(_attack_hitbox_fill)

	_attack_hitbox_outline = Line2D.new()
	_attack_hitbox_outline.width = 2.5
	_attack_hitbox_outline.default_color = Color(1.0, 0.12, 0.08, 0.95)
	_attack_hitbox_outline.z_index = 0
	_attack_hitbox_outline.visible = false
	add_child(_attack_hitbox_outline)

func _set_attack_hitbox_radius(radius: float) -> void:
	var points := PackedVector2Array()
	for index in range(32):
		points.append(Vector2.from_angle(TAU * float(index) / 32.0) * radius)
	_attack_hitbox_fill.polygon = points
	_attack_hitbox_outline.points = points
	_attack_hitbox_outline.closed = true
	_attack_hitbox_fill.visible = true
	_attack_hitbox_outline.visible = true

func _hide_attack_hitbox() -> void:
	_attack_hitbox_fill.visible = false
	_attack_hitbox_outline.visible = false

func _update_attack_warning(delta: float) -> void:
	var is_winding_up := (
		not _active_attack.is_empty()
		and not _attack_hit_applied
		and sprite.animation == _active_attack
	)
	_attack_warning.visible = is_winding_up
	_attack_hitbox_fill.visible = is_winding_up
	_attack_hitbox_outline.visible = is_winding_up
	if is_winding_up:
		_warning_pulse += delta * 12.0
		_attack_warning.scale = Vector2.ONE * (1.0 + 0.12 * sin(_warning_pulse))
		var frames_left := maxf(
			float(_active_hit_frame - sprite.frame) - sprite.frame_progress,
			0.0
		)
		var frame_rate := sprite.sprite_frames.get_animation_speed(_active_attack) * sprite.speed_scale
		if frame_rate > 0.0:
			_attack_warning.text = "! %.1fs" % (frames_left / frame_rate)

func _physics_process(delta: float) -> void:
	if _is_dead:
		return

	if _attack_timer > 0.0:
		_attack_timer -= delta
	if _attack2_timer > 0.0:
		_attack2_timer -= delta

	if _target != null and is_instance_valid(_target):
		var horizontal_offset := _target.global_position.x - global_position.x
		if horizontal_offset != 0.0:
			sprite.flip_h = horizontal_offset < 0.0

	_update_attack_hit()
	_update_attack_warning(delta)
	if not _active_attack.is_empty() and sprite.animation == _active_attack and sprite.is_playing():
		velocity = Vector2.ZERO
		move_and_slide()
		_clamp_to_viewport()
		return

	if _target == null or not is_instance_valid(_target):
		_find_target()
		velocity = Vector2.ZERO
		move_and_slide()
		_clamp_to_viewport()
		_play_motion_animation("default")
		return

	var to_target: Vector2 = _target.global_position - global_position
	var dist: float = to_target.length()
	var direction := to_target.normalized() if dist > 0.0 else Vector2.RIGHT
	var contact_distance := _get_collision_radius(collision, direction)
	var target_collision := _target.get_node_or_null("CollisionShape2D") as CollisionShape2D
	contact_distance += _get_collision_radius(target_collision, direction) + 12.0
	var effective_attack2_range: float = maxf(attack2_range, contact_distance)

	if dist > max(attack_range, effective_attack2_range):
		velocity = to_target.normalized() * move_speed
		move_and_slide()
		_play_motion_animation("walk")
	else:
		velocity = Vector2.ZERO
		move_and_slide()
		_try_attack(dist, effective_attack2_range)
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

func _get_collision_radius(shape_node: CollisionShape2D, direction: Vector2) -> float:
	if shape_node == null or shape_node.shape == null:
		return 0.0

	var half_size := shape_node.shape.get_rect().size * shape_node.global_scale.abs() * 0.5
	return absf(direction.x) * half_size.x + absf(direction.y) * half_size.y

func _find_target() -> void:
	var nodes: Array[Node] = get_tree().get_nodes_in_group(target_group)
	if nodes.size() > 0 and nodes[0] is Node2D:
		_target = nodes[0]

func _try_attack(dist: float, effective_attack2_range: float) -> void:
	if _is_action_animation_playing():
		return

	if dist <= attack_range and _attack_timer <= 0.0:
		_start_attack("attack", attack_damage, attack_range, attack_hit_frame, attack_cooldown)
	elif dist <= effective_attack2_range and _attack2_timer <= 0.0:
		_start_attack("attack2", attack2_damage, effective_attack2_range, attack2_hit_frame, attack2_cooldown)
	else:
		_play_motion_animation("default")

func _start_attack(
	animation_name: String,
	damage: int,
	attack_range_for_move: float,
	hit_frame: int,
	cooldown: float
) -> void:
	_active_attack = animation_name
	_active_attack_range = attack_range_for_move
	_active_hit_frame = hit_frame
	_active_attack_damage = damage
	_attack_hit_applied = false
	_attack_warning.visible = true
	_set_attack_hitbox_radius(attack_range_for_move)
	if animation_name == "attack":
		_attack_timer = cooldown
	else:
		_attack2_timer = cooldown
	sprite.play(animation_name)

func _update_attack_hit() -> void:
	if _active_attack.is_empty() or _attack_hit_applied:
		return
	if sprite.animation != _active_attack or sprite.frame < _active_hit_frame:
		return
	_attack_hit_applied = true
	_attack_warning.visible = false
	_hide_attack_hitbox()
	if _target == null or not is_instance_valid(_target) or not _target.has_method("take_damage"):
		return

	if global_position.distance_to(_target.global_position) <= _active_attack_range:
		_target.take_damage(_active_attack_damage)

func take_damage(amount: int) -> void:
	if _is_dead:
		return

	current_hp -= amount
	_update_health_bar()
	print("Quái nhận: ", amount, " sát thương! | Máu còn lại: ", max(current_hp, 0))
	if current_hp <= 0:
		_is_dead = true
		velocity = Vector2.ZERO
		collision_layer = 0
		collision_mask = 0
		$CollisionShape2D.set_deferred("disabled", true)
		sprite.play("death")
		return

	sprite.play("hurt")

func _play_motion_animation(animation_name: String) -> void:
	if _is_action_animation_playing():
		return
	if sprite.animation != animation_name or not sprite.is_playing():
		sprite.play(animation_name)

func _is_action_animation_playing() -> bool:
	return sprite.is_playing() and sprite.animation in ["attack", "attack2", "hurt"]

func _on_animation_finished() -> void:
	if _is_dead and sprite.animation == "death":
		queue_free()
	elif sprite.animation == _active_attack:
		_active_attack = ""
		_attack_warning.visible = false

func is_alive() -> bool:
	return not _is_dead

func get_contact_damage() -> int:
	return attack_damage
