extends CharacterBody2D

enum Form { WOLF, LEADER, BLOOD }

const LUNGE_WINDUP_DURATION := 0.45
const MELEE_WINDUP_DURATION := 0.4
const BLOOD_COMBO_DASHES := 2
const BLOOD_SPECIAL_COOLDOWN := 8.0

@export var is_leader: bool = false
@export var flank_angle: float = 0.0
var pack: Node

@onready var visual: Node2D = $Visual
@onready var sprite: AnimatedSprite2D = $Visual/Sprite
@onready var collision: CollisionShape2D = $CollisionShape2D

var _form: Form = Form.WOLF
var _target: Node2D
var _max_hp: int = 0
var _current_hp: int = 0
var _move_speed: float = 0.0
var _attack_damage: int = 0
var _attack_timer: float = 0.0
var _lunge_cooldown: float = 0.0
var _lunge_direction: Vector2 = Vector2.ZERO
var _lunge_speed: float = 0.0
var _lunge_remaining: float = 0.0
var _windup_remaining: float = 0.0
var _windup_lunge_duration: float = 0.0
var _melee_windup_remaining: float = 0.0
var _melee_attack_damage: int = 0
var _melee_attack_range: float = 0.0
var _attack_warning: Label
var _attack_hitbox_fill: Polygon2D
var _attack_hitbox_outline: Line2D
var _warning_pulse: float = 0.0
var _charge_indicator: Line2D
var _charge_arrow: Line2D
var _blood_combo_active: bool = false
var _blood_combo_dash_count: int = 0
var _blood_combo_wait: float = 0.0
var _blood_special_cooldown: float = 0.0
var _dead_small_wolves: int = 0
var _visual_scale: float = 1.0
var _health_fill: ColorRect
var _is_dead: bool = false

func _ready() -> void:
	_form = Form.LEADER if is_leader else Form.WOLF
	if not sprite.animation_finished.is_connected(_on_animation_finished):
		sprite.animation_finished.connect(_on_animation_finished)
	_configure_form()
	_create_collision_outline()
	_create_charge_indicators()
	_create_attack_warning()
	_create_attack_hitbox()
	_current_hp = _max_hp
	sprite.play("idle")
	_create_health_bar()
	_update_health_bar()
	_find_target()
	_clamp_to_viewport()

func _configure_form() -> void:
	var collision_radius: float
	match _form:
		Form.WOLF:
			_max_hp = 55
			_move_speed = 155.0
			_attack_damage = 12
			_visual_scale = 0.85
			collision_radius = 24.0
			sprite.modulate = Color.WHITE
		Form.LEADER:
			_max_hp = 160
			_move_speed = 112.0
			_attack_damage = 24
			_visual_scale = 1.15
			collision_radius = 28.0
			sprite.modulate = Color(1.0, 0.9, 0.72)
		Form.BLOOD:
			_max_hp = 220
			_move_speed = 145.0
			_attack_damage = 22
			_visual_scale = 1.2
			collision_radius = 30.0
			sprite.modulate = Color(1.0, 0.58, 0.52)

	visual.scale = Vector2.ONE * _visual_scale
	var unique_shape := collision.shape.duplicate() as CircleShape2D
	collision.shape = unique_shape
	unique_shape.radius = collision_radius

func _create_health_bar() -> void:
	var scale_factor := _visual_scale
	var background := ColorRect.new()
	background.position = Vector2(-26.0, -31.0) * scale_factor
	background.size = Vector2(52.0, 6.0) * scale_factor
	background.color = Color(0.08, 0.08, 0.08, 0.9)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.z_index = 5
	add_child(background)

	_health_fill = ColorRect.new()
	_health_fill.position = Vector2(1.0, 1.0) * scale_factor
	_health_fill.size = Vector2(50.0, 4.0) * scale_factor
	_health_fill.color = Color(0.85, 0.12, 0.12)
	_health_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.add_child(_health_fill)

func _update_health_bar() -> void:
	if _health_fill == null:
		return
	_health_fill.size.x = 50.0 * _visual_scale * clampf(
		float(_current_hp) / float(_max_hp),
		0.0,
		1.0
	)

func _create_charge_indicators() -> void:
	_charge_indicator = Line2D.new()
	_charge_indicator.width = 2.5
	_charge_indicator.default_color = Color(1.0, 0.6, 0.12, 0.85)
	_charge_indicator.closed = true
	_charge_indicator.z_index = 1
	_charge_indicator.visible = false
	var ring_points := PackedVector2Array()
	var radius: float = (collision.shape as CircleShape2D).radius + 8.0
	for index in range(16):
		ring_points.append(Vector2.from_angle(TAU * float(index) / 16.0) * radius)
	_charge_indicator.points = ring_points
	add_child(_charge_indicator)

	_charge_arrow = Line2D.new()
	_charge_arrow.width = 3.0
	_charge_arrow.default_color = Color(1.0, 0.78, 0.2, 0.9)
	_charge_arrow.z_index = 2
	_charge_arrow.visible = false
	add_child(_charge_arrow)

func _update_charge_indicator(progress: float) -> void:
	_charge_indicator.scale = Vector2.ONE * (1.0 + 0.15 * progress)
	_charge_indicator.width = 2.0 + 2.0 * progress
	_charge_indicator.default_color = Color(1.0, 0.12 + 0.18 * progress, 0.04, 0.6 + 0.4 * progress)

func _hide_charge_indicators() -> void:
	_charge_indicator.visible = false
	_charge_arrow.visible = false

func _create_attack_warning() -> void:
	_attack_warning = Label.new()
	_attack_warning.position = Vector2(-48.0, -66.0)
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
	if collision.shape == null or not collision.shape is CircleShape2D:
		return
	var outline := Line2D.new()
	var radius := (collision.shape as CircleShape2D).radius
	for index in range(32):
		outline.add_point(Vector2.from_angle(TAU * float(index) / 32.0) * radius)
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

func _set_attack_hitbox(center: Vector2, radius: float) -> void:
	var points := PackedVector2Array()
	for index in range(32):
		points.append(Vector2.from_angle(TAU * float(index) / 32.0) * radius)
	_attack_hitbox_fill.position = center
	_attack_hitbox_outline.position = center
	_attack_hitbox_fill.polygon = points
	_attack_hitbox_outline.points = points
	_attack_hitbox_outline.closed = true
	_attack_hitbox_fill.visible = true
	_attack_hitbox_outline.visible = true

func _hide_attack_hitbox() -> void:
	_attack_hitbox_fill.visible = false
	_attack_hitbox_outline.visible = false

func _update_attack_warning(delta: float) -> void:
	var is_winding_up := _windup_remaining > 0.0 or _melee_windup_remaining > 0.0
	_attack_warning.visible = is_winding_up
	_attack_hitbox_fill.visible = is_winding_up
	_attack_hitbox_outline.visible = is_winding_up
	if is_winding_up:
		_warning_pulse += delta * 12.0
		_attack_warning.scale = Vector2.ONE * (1.0 + 0.14 * sin(_warning_pulse))
		var remaining := _windup_remaining if _windup_remaining > 0.0 else _melee_windup_remaining
		_attack_warning.text = "! %.1fs" % remaining

func _physics_process(delta: float) -> void:
	if _is_dead:
		return

	_attack_timer = maxf(_attack_timer - delta, 0.0)
	_lunge_cooldown = maxf(_lunge_cooldown - delta, 0.0)
	_blood_special_cooldown = maxf(_blood_special_cooldown - delta, 0.0)
	if _target == null or not is_instance_valid(_target):
		_find_target()
	if _target == null:
		_windup_remaining = 0.0
		_melee_windup_remaining = 0.0
		_attack_warning.visible = false
		_hide_attack_hitbox()
		_hide_charge_indicators()
		velocity = Vector2.ZERO
		move_and_slide()
		_clamp_to_viewport()
		_play_motion_animation("idle")
		return
	_update_facing()
	_update_attack_warning(delta)

	if _windup_remaining > 0.0:
		_windup_remaining = maxf(_windup_remaining - delta, 0.0)
		velocity = Vector2.ZERO
		move_and_slide()
		_clamp_to_viewport()
		_update_charge_indicator(1.0 - _windup_remaining / LUNGE_WINDUP_DURATION)
		if _windup_remaining == 0.0:
			_begin_lunge_motion()
		return

	if _lunge_remaining > 0.0:
		_lunge_remaining = maxf(_lunge_remaining - delta, 0.0)
		velocity = _lunge_direction * _lunge_speed
		move_and_slide()
		_clamp_to_viewport()
		_play_motion_animation("walk")
		if _lunge_remaining == 0.0:
			_finish_lunge()
		return
	if _blood_combo_wait > 0.0:
		_blood_combo_wait = maxf(_blood_combo_wait - delta, 0.0)
		velocity = Vector2.ZERO
		move_and_slide()
		_clamp_to_viewport()
		_play_motion_animation("idle")
		if _blood_combo_wait == 0.0:
			_start_blood_lunge()
		return
	if _melee_windup_remaining > 0.0:
		_melee_windup_remaining = maxf(_melee_windup_remaining - delta, 0.0)
		velocity = Vector2.ZERO
		move_and_slide()
		_clamp_to_viewport()
		if _melee_windup_remaining == 0.0:
			_finish_melee_attack()
		return
	var to_player := _target.global_position - global_position
	var distance := to_player.length()
	var direction := to_player.normalized() if distance > 0.0 else Vector2.RIGHT
	if _form == Form.BLOOD:
		_move_blood_wolf(direction, distance)
	elif is_leader:
		_move_leader(direction, distance)
	else:
		_move_small_wolf(direction, distance)

func _move_small_wolf(direction: Vector2, distance: float) -> void:
	if _lunge_cooldown <= 0.0 and distance <= 260.0:
		_start_lunge(direction, 500.0, 0.24, 1.8)
		return

	var flank_position := _target.global_position + Vector2.from_angle(flank_angle) * 125.0
	var to_flank := flank_position - global_position
	if to_flank.length() > 18.0:
		velocity = to_flank.normalized() * _move_speed
		_play_motion_animation("walk")
	else:
		velocity = Vector2.ZERO
		_play_motion_animation("idle")
		if distance <= 100.0 and _attack_timer <= 0.0:
			_start_melee_attack(_attack_damage, 100.0, 0.9)
	move_and_slide()
	_clamp_to_viewport()

func _move_leader(direction: Vector2, distance: float) -> void:
	var is_charging := false
	var dash_state: Variant = _target.get("is_dashing")
	if dash_state is bool and dash_state:
		is_charging = true
	if _target is CharacterBody2D:
		is_charging = is_charging or (_target as CharacterBody2D).velocity.length() >= 380.0

	if _lunge_cooldown <= 0.0 and distance <= 270.0 and (is_charging or distance <= 115.0):
		_start_lunge(direction, 540.0, 0.25, 2.4)
		return

	if distance < 160.0:
		velocity = -direction * _move_speed * 0.8
	elif distance > 235.0:
		velocity = direction * _move_speed * 0.65
	else:
		velocity = Vector2.ZERO
	move_and_slide()
	_clamp_to_viewport()
	if distance <= 125.0 and _attack_timer <= 0.0:
		_start_melee_attack(_attack_damage, 130.0, 1.2)
	else:
		_play_motion_animation("walk" if velocity.length_squared() > 0.0 else "idle")

func _move_blood_wolf(direction: Vector2, distance: float) -> void:
	if _blood_special_cooldown <= 0.0 and distance <= 320.0:
		_blood_combo_active = true
		_blood_combo_dash_count = 0
		_start_blood_lunge()
		return
	if distance > 110.0:
		velocity = direction * _move_speed
	else:
		velocity = Vector2.ZERO
		if _attack_timer <= 0.0:
			_start_melee_attack(_attack_damage, 120.0, 0.8)
		else:
			_play_motion_animation("idle")
	move_and_slide()
	_clamp_to_viewport()
	if velocity.length_squared() > 0.0:
		_play_motion_animation("walk")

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

func _start_lunge(direction: Vector2, speed: float, duration: float, cooldown: float) -> void:
	_lunge_direction = direction.normalized() if direction.length_squared() > 0.0 else Vector2.RIGHT
	_lunge_speed = speed
	_windup_lunge_duration = duration
	_lunge_cooldown = cooldown
	_begin_lunge_windup()

func _begin_lunge_windup() -> void:
	_windup_remaining = LUNGE_WINDUP_DURATION
	_charge_indicator.visible = true
	_charge_arrow.visible = true
	var lunge_distance := _lunge_speed * _windup_lunge_duration
	var arrow_head_length := minf(18.0, lunge_distance * 0.25)
	_charge_arrow.points = PackedVector2Array([
		Vector2.ZERO,
		_lunge_direction * lunge_distance,
		_lunge_direction * (lunge_distance - arrow_head_length) + _lunge_direction.orthogonal() * 8.0,
		_lunge_direction * lunge_distance,
		_lunge_direction * (lunge_distance - arrow_head_length) - _lunge_direction.orthogonal() * 8.0
	])
	var hitbox_radius := 105.0
	if _blood_combo_active and _blood_combo_dash_count >= BLOOD_COMBO_DASHES:
		hitbox_radius = 180.0
	_set_attack_hitbox(_lunge_direction * lunge_distance, hitbox_radius)
	_update_charge_indicator(0.0)
	_play_action_animation("attack")

func _begin_lunge_motion() -> void:
	_windup_remaining = 0.0
	_attack_warning.visible = false
	_hide_attack_hitbox()
	_lunge_remaining = _windup_lunge_duration
	_hide_charge_indicators()
	sprite.play("attack")

func _start_blood_lunge() -> void:
	if _target == null or not is_instance_valid(_target):
		_blood_combo_active = false
		return
	_blood_combo_dash_count += 1
	_lunge_direction = (_target.global_position - global_position).normalized()
	if _lunge_direction == Vector2.ZERO:
		_lunge_direction = Vector2.RIGHT
	_lunge_speed = 460.0
	if _blood_combo_dash_count == 1:
		_windup_lunge_duration = 0.18
	else:
		_windup_lunge_duration = 0.18
	_begin_lunge_windup()

func _start_melee_attack(damage: int, attack_range: float, cooldown: float) -> void:
	_melee_attack_damage = damage
	_melee_attack_range = attack_range
	_melee_windup_remaining = MELEE_WINDUP_DURATION
	_attack_timer = cooldown
	_attack_warning.text = "! %.1fs" % _melee_windup_remaining
	_set_attack_hitbox(Vector2.ZERO, attack_range)
	_play_action_animation("attack")

func _finish_melee_attack() -> void:
	_melee_windup_remaining = 0.0
	_attack_warning.visible = false
	_hide_attack_hitbox()
	_damage_player(_melee_attack_damage, _melee_attack_range)

func _finish_lunge() -> void:
	if _blood_combo_active:
		if _blood_combo_dash_count < BLOOD_COMBO_DASHES:
			_blood_combo_wait = 0.24
		else:
			_finish_blood_combo()
		return
	_damage_player(_attack_damage, 105.0)
	_attack_timer = maxf(_attack_timer, 1.0)

func _finish_blood_combo() -> void:
	_blood_combo_active = false
	_blood_special_cooldown = BLOOD_SPECIAL_COOLDOWN
	_attack_timer = 0.85
	if _target == null or not is_instance_valid(_target):
		return
	if global_position.distance_to(_target.global_position) > 180.0:
		return

	if _target.has_method("apply_stun"):
		_target.call("apply_stun", 0.75)
	_damage_player(_attack_damage + 4, 180.0)
	_heal_from_pack_deaths()

func _heal_from_pack_deaths() -> void:
	var dead_count := _dead_small_wolves
	if pack != null and pack.has_method("get_dead_small_wolves"):
		dead_count = int(pack.call("get_dead_small_wolves"))
	var heal_amount := mini(
		roundi(float(_max_hp) * 0.05 * float(dead_count)),
		roundi(float(_max_hp) * 0.15)
	)
	_current_hp = mini(_max_hp, _current_hp + heal_amount)
	_update_health_bar()

func _damage_player(amount: int, max_range: float) -> void:
	if (
		_target != null
		and is_instance_valid(_target)
		and _target.has_method("take_damage")
		and global_position.distance_to(_target.global_position) <= max_range
	):
		_play_action_animation("attack")
		_target.call("take_damage", amount)

func _find_target() -> void:
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty() and players[0] is Node2D:
		_target = players[0]

func _update_facing() -> void:
	var direction_x := _target.global_position.x - global_position.x
	if direction_x != 0.0:
		visual.scale.x = absf(_visual_scale) * signf(direction_x)

func take_damage(amount: int) -> void:
	if _is_dead or amount <= 0:
		return
	_current_hp = maxi(_current_hp - amount, 0)
	_update_health_bar()
	if _current_hp == 0:
		_is_dead = true
		_windup_remaining = 0.0
		_hide_charge_indicators()
		collision_layer = 0
		collision_mask = 0
		collision.set_deferred("disabled", true)
		_hide_attack_hitbox()
		if pack != null and pack.has_method("on_wolf_died"):
			pack.call("on_wolf_died", self)
		sprite.play("death")
	else:
		_melee_windup_remaining = 0.0
		if _windup_remaining > 0.0:
			_windup_remaining = 0.0
			_hide_charge_indicators()
		_attack_warning.visible = false
		_hide_attack_hitbox()
		_play_action_animation("hurt")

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
		queue_free()

func is_alive() -> bool:
	return not _is_dead

func get_contact_damage() -> int:
	return _attack_damage

func evolve_to_blood_wolf(dead_small_wolves: int) -> void:
	if _is_dead or _form == Form.BLOOD:
		return
	var health_ratio := float(_current_hp) / float(_max_hp)
	_form = Form.BLOOD
	_dead_small_wolves = dead_small_wolves
	_configure_form()
	_current_hp = maxi(roundi(float(_max_hp) * health_ratio), 1)
	_attack_timer = 0.0
	_lunge_cooldown = 0.0
	_update_health_bar()
