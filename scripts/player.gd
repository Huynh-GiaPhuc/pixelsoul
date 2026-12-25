extends CharacterBody2D

@onready var collision: CollisionShape2D = $CollisionShape2D
@onready var sprite: Sprite2D = $Sprite2D
@onready var animation_tree: AnimationTree = $AnimationTree
@onready var _locomotion: AnimationNodeStateMachinePlayback = animation_tree.get(
	"parameters/playback"
) as AnimationNodeStateMachinePlayback
@onready var dash_timer: Timer = $Timer
@onready var contact_detector: Area2D = $ContactDetector

@export var speed: float = 300.0
@export var dash_speed: float = 600.0
@export var dash_duration: float = 0.2
@export var sprint_speed: float = 450.0
@export var max_tilt_degrees: float = 4.0
@export var tilt_response: float = 15.0
@export var show_debug_hitbox: bool = false

const DASH_TRAIL_INTERVAL := 0.035
const DASH_TRAIL_LIFETIME := 0.18
const FIRE_SKILL_COOLDOWN := 1.5
const LIGHTNING_SKILL_COOLDOWN := 2.5
const SKILL_RANGE := 300.0
const CONTACT_DAMAGE_INTERVAL := 1.0
const SPELL_FX_FRAMES: SpriteFrames = preload("res://asset/environment/spell_fx_frames.tres")
const SIDE_GRAVITY := 1500.0
const SIDE_JUMP_SPEED := 590.0

@export_group("Tài nguyên")
@export var max_hp: int = 100
@export var max_mana: int = 100
@export var shift_hold_threshold: float = 0.2
@export var respawn_delay: float = 2.0

@export_group("Hiệu ứng nhận đòn")
@export var invulnerability_duration: float = 0.75
@export var hit_stun_duration: float = 0.22
@export var hit_flash_duration: float = 0.16

var current_hp: int = 0
var current_mana: int = 0
var max_flask_charges: int = 0
var current_flask_charges: int = 0
var flask_heal_ratio: float = 0.0
var campfire_flask_refill_charges: int = 0
var is_dashing: bool = false
var dash_direction: Vector2 = Vector2.ZERO
var _shift_held: bool = false
var _shift_hold_time: float = 0.0
var _is_sprinting: bool = false
var _hud_health_fill: ColorRect
var _hud_mana_fill: ColorRect
var _hud_flask_label: Label
var _death_overlay: ColorRect
var _spawn_position: Vector2
var _is_dead: bool = false
var _stun_remaining: float = 0.0
var _root_remaining := 0.0
var _slow_remaining := 0.0
var _invulnerability_remaining: float = 0.0
var _hit_flash_remaining: float = 0.0
var _base_sprite_modulate: Color
var _contact_damage_remaining: float = 0.0
var _dash_trail_timer: float = 0.0
var _fire_skill_cooldown: float = 0.0
var _lightning_skill_cooldown: float = 0.0
var _facing: Vector2 = Vector2.DOWN
var _rest_rotation: float
var side_view := false
var _sprite_home: Vector2

func _ready() -> void:
	_spawn_position = global_position
	_base_sprite_modulate = sprite.modulate
	_rest_rotation = sprite.rotation
	_sprite_home = sprite.position
	_update_locomotion(Vector2.ZERO, 0.0)
	_locomotion.start(&"Idle")
	if show_debug_hitbox:
		_create_collision_outline()
	if not _load_flask_settings():
		set_process(false)
		set_physics_process(false)
		set_process_input(false)
		return
	current_hp = max_hp
	current_mana = max_mana
	current_flask_charges = max_flask_charges
	_create_hud()
	_update_hud()
	if dash_timer != null:
		dash_timer.wait_time = dash_duration
		dash_timer.one_shot = true
		if not dash_timer.timeout.is_connected(_on_dash_timer_timeout):
			dash_timer.timeout.connect(_on_dash_timer_timeout)

func _load_flask_settings() -> bool:
	var max_charges: Variant = ProjectSettings.get_setting("gameplay/health_flask_max_charges")
	var heal_ratio: Variant = ProjectSettings.get_setting("gameplay/health_flask_heal_ratio")
	var campfire_refill: Variant = ProjectSettings.get_setting("gameplay/campfire_flask_refill_charges")
	if typeof(max_charges) != TYPE_INT or int(max_charges) <= 0:
		push_error("gameplay/health_flask_max_charges must be a positive integer")
		return false
	if (
		(typeof(heal_ratio) != TYPE_FLOAT and typeof(heal_ratio) != TYPE_INT)
		or float(heal_ratio) <= 0.0
		or float(heal_ratio) > 1.0
	):
		push_error("gameplay/health_flask_heal_ratio must be greater than 0 and at most 1")
		return false
	if typeof(campfire_refill) != TYPE_INT or int(campfire_refill) < 0:
		push_error("gameplay/campfire_flask_refill_charges must be a non-negative integer")
		return false
	max_flask_charges = int(max_charges)
	flask_heal_ratio = float(heal_ratio)
	campfire_flask_refill_charges = int(campfire_refill)
	return true

func _physics_process(delta: float) -> void:
	if _is_dead:
		return
	_fire_skill_cooldown = maxf(_fire_skill_cooldown - delta, 0.0)
	_lightning_skill_cooldown = maxf(_lightning_skill_cooldown - delta, 0.0)
	_stun_remaining = maxf(_stun_remaining - delta, 0.0)
	_root_remaining = maxf(_root_remaining - delta, 0.0)
	_slow_remaining = maxf(_slow_remaining - delta, 0.0)
	_invulnerability_remaining = maxf(_invulnerability_remaining - delta, 0.0)
	_hit_flash_remaining = maxf(_hit_flash_remaining - delta, 0.0)
	_contact_damage_remaining = maxf(_contact_damage_remaining - delta, 0.0)
	_update_damage_visuals()
	_check_enemy_contact()
	if _stun_remaining > 0.0:
		velocity = Vector2(0.0, velocity.y + SIDE_GRAVITY * delta) if side_view else Vector2.ZERO
		move_and_slide()
		_update_locomotion(Vector2.ZERO, delta)
		return

	var input_dir := _movement_input()

	if _shift_held and not _is_sprinting:
		_shift_hold_time += delta
		if _shift_hold_time >= shift_hold_threshold:
			_is_sprinting = true

	var sprinting_now := _shift_held and _is_sprinting and input_dir != Vector2.ZERO
	var previous_y := velocity.y
	if is_dashing:
		velocity = dash_direction * dash_speed
	elif sprinting_now:
		velocity = input_dir * sprint_speed
	else:
		velocity = input_dir * speed
	if not is_dashing and _slow_remaining > 0.0:
		velocity *= 0.55
	if side_view and not is_dashing:
		velocity.y = minf(previous_y + SIDE_GRAVITY * delta, 950.0)
		if _root_remaining == 0.0 and is_on_floor() and Input.is_action_just_pressed(&"up"):
			velocity.y = -SIDE_JUMP_SPEED

	# Use intent so the player still faces the wall when pushing against it.
	_update_locomotion(Vector2(velocity.x, 0.0) if side_view else velocity, delta)
	move_and_slide()
	_clamp_to_viewport()
	if is_dashing:
		_dash_trail_timer -= delta
		if _dash_trail_timer <= 0.0:
			_spawn_dash_afterimage()
			_dash_trail_timer = DASH_TRAIL_INTERVAL
	_update_hud()

func _update_locomotion(motion: Vector2, delta: float) -> void:
	var moving := not motion.is_zero_approx()
	var tilt := _rest_rotation
	if moving:
		var direction := motion.normalized()
		var sector := roundi(direction.angle() / (PI / 4.0))
		_facing = Vector2.RIGHT.rotated(sector * PI / 4.0).snapped(Vector2(0.001, 0.001))
		tilt += deg_to_rad(max_tilt_degrees) * direction.x

	# Both states receive the same direction so stopping preserves the current pose.
	animation_tree.set("parameters/Idle/blend_position", _facing)
	animation_tree.set("parameters/Walk/blend_position", _facing)
	sprite.flip_h = _facing.x < 0.0
	var next_state: StringName = &"Walk" if moving else &"Idle"
	if _locomotion.is_playing() and _locomotion.get_current_node() != next_state:
		_locomotion.travel(next_state)
	sprite.rotation = lerp_angle(sprite.rotation, tilt, 1.0 - exp(-tilt_response * delta))

func _movement_input() -> Vector2:
	if _root_remaining > 0.0:
		return Vector2.ZERO
	if side_view:
		return Vector2(Input.get_axis(&"left", &"right"), 0.0)
	return Input.get_vector(&"left", &"right", &"up", &"down")

## Switches controller rules at a room gate while preserving combat resources.
func set_side_view(enabled: bool) -> void:
	if side_view == enabled:
		return
	side_view = enabled
	motion_mode = MOTION_MODE_GROUNDED if enabled else MOTION_MODE_FLOATING
	sprite.position = _sprite_home + Vector2(0.0, -24.0 if enabled else 0.0)
	var sword_pivot: Node2D = $swordpivot
	sword_pivot.call("reset_motion")
	sword_pivot.process_mode = PROCESS_MODE_DISABLED if enabled else PROCESS_MODE_INHERIT
	sword_pivot.visible = not enabled
	_facing = Vector2.RIGHT if enabled else Vector2.DOWN
	_update_locomotion(Vector2.ZERO, 0.0)

## Direction used by the side-view blade, including when standing still.
func get_side_facing() -> float:
	return -1.0 if _facing.x < 0.0 else 1.0

func _clamp_to_viewport() -> void:
	var viewport_rect := get_viewport().get_visible_rect()
	var half_size := Vector2.ZERO
	if collision.shape != null:
		half_size = collision.shape.get_rect().size * collision.global_scale.abs() * 0.5

	var min_position := viewport_rect.position + half_size
	var max_position := viewport_rect.end - half_size
	global_position = global_position.clamp(min_position, max_position)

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
	outline.default_color = Color(0.2, 0.95, 1.0, 0.9)
	outline.z_index = 3
	collision.add_child(outline)

func _check_enemy_contact() -> void:
	if _contact_damage_remaining > 0.0:
		return
	for enemy in contact_detector.get_overlapping_bodies():
		if not enemy.is_in_group("enemy") or not enemy.has_method("get_contact_damage"):
			continue
		var damage := int(enemy.call("get_contact_damage"))
		if damage <= 0:
			continue
		take_damage(damage)
		_contact_damage_remaining = CONTACT_DAMAGE_INTERVAL
		return

func take_damage(amount: int) -> void:
	if amount <= 0 or _is_dead or _invulnerability_remaining > 0.0:
		return
	_invulnerability_remaining = maxf(invulnerability_duration, 0.0)
	_hit_flash_remaining = maxf(hit_flash_duration, 0.0)
	_stun_remaining = maxf(_stun_remaining, hit_stun_duration)
	is_dashing = false
	if dash_timer != null:
		dash_timer.stop()
	_update_damage_visuals()
	current_hp = max(current_hp - amount, 0)
	_update_hud()
	if current_hp == 0:
		_die_and_respawn()

func apply_stun(duration: float) -> void:
	if duration <= 0.0 or _is_dead:
		return
	_stun_remaining = maxf(_stun_remaining, duration)
	velocity = Vector2.ZERO

func is_stunned() -> bool:
	return _is_dead or _stun_remaining > 0.0

## Applies a movement penalty without disabling the player's attacks.
func apply_mob_movement_effect(duration: float, root: bool) -> void:
	if _is_dead or duration <= 0.0:
		return
	if root:
		_root_remaining = maxf(_root_remaining, duration)
		is_dashing = false
		if dash_timer != null:
			dash_timer.stop()
	else:
		_slow_remaining = maxf(_slow_remaining, duration)

func _create_hud() -> void:
	var hud_layer := CanvasLayer.new()
	hud_layer.layer = 10
	add_child(hud_layer)

	_hud_health_fill = _create_hud_bar(hud_layer, 20.0, Color(0.85, 0.12, 0.12))
	_hud_mana_fill = _create_hud_bar(hud_layer, 42.0, Color(0.18, 0.48, 0.95))
	_hud_flask_label = Label.new()
	_hud_flask_label.position = Vector2(20.0, 62.0)
	_hud_flask_label.add_theme_font_size_override("font_size", 16)
	hud_layer.add_child(_hud_flask_label)
	_create_death_overlay()

func _create_death_overlay() -> void:
	var overlay_layer := CanvasLayer.new()
	overlay_layer.layer = 20
	add_child(overlay_layer)

	_death_overlay = ColorRect.new()
	_death_overlay.color = Color(0.02, 0.02, 0.02, 0.82)
	_death_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_death_overlay.visible = false
	overlay_layer.add_child(_death_overlay)

	var message := Label.new()
	message.text = "BẠN ĐÃ CHẾT"
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	message.add_theme_font_size_override("font_size", 48)
	_death_overlay.add_child(message)

func _die_and_respawn() -> void:
	if _is_dead:
		return
	_is_dead = true
	_root_remaining = 0.0
	_slow_remaining = 0.0
	velocity = Vector2.ZERO
	_update_locomotion(Vector2.ZERO, 0.0)
	sprite.rotation = _rest_rotation
	is_dashing = false
	_shift_held = false
	_is_sprinting = false
	_stun_remaining = 0.0
	_invulnerability_remaining = 0.0
	_hit_flash_remaining = 0.0
	_update_damage_visuals()
	collision.set_deferred("disabled", true)
	_death_overlay.visible = true

	await get_tree().create_timer(respawn_delay).timeout
	global_position = _spawn_position
	$swordpivot.reset_motion()
	current_hp = max_hp
	current_mana = max_mana
	_invulnerability_remaining = maxf(invulnerability_duration, 0.0)
	collision.set_deferred("disabled", false)
	_death_overlay.visible = false
	_is_dead = false
	_update_damage_visuals()
	_update_hud()

func _update_damage_visuals() -> void:
	var tint := _base_sprite_modulate
	if _stun_remaining > 0.0:
		tint = tint.lerp(Color(0.45, 0.72, 1.0, _base_sprite_modulate.a), 0.8)
	if _hit_flash_remaining > 0.0:
		tint = _base_sprite_modulate.lerp(Color(1.0, 0.25, 0.25, _base_sprite_modulate.a), 0.85)
	if _invulnerability_remaining > 0.0 and fposmod(_invulnerability_remaining, 0.16) < 0.08:
		tint.a *= 0.3
	sprite.modulate = tint

func _create_hud_bar(layer: CanvasLayer, y: float, fill_color: Color) -> ColorRect:
	var background := ColorRect.new()
	background.position = Vector2(20.0, y)
	background.size = Vector2(220.0, 16.0)
	background.color = Color(0.08, 0.08, 0.08, 0.9)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(background)

	var fill := ColorRect.new()
	fill.position = Vector2(2.0, 2.0)
	fill.size = Vector2(216.0, 12.0)
	fill.color = fill_color
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.add_child(fill)
	return fill

func _update_hud() -> void:
	_set_hud_fill(_hud_health_fill, float(current_hp), float(max_hp))
	_set_hud_fill(_hud_mana_fill, float(current_mana), float(max_mana))
	if _hud_flask_label != null:
		_hud_flask_label.text = "BÌNH HỒI MÁU: %d/%d (E)" % [current_flask_charges, max_flask_charges]

func _set_hud_fill(fill: ColorRect, current: float, maximum: float) -> void:
	var ratio := 0.0
	if maximum > 0:
		ratio = clampf(float(current) / float(maximum), 0.0, 1.0)
	fill.size.x = 216.0 * ratio

func _unhandled_input(event: InputEvent) -> void:
	if is_stunned():
		return
	if event.is_action_pressed("use_flask", false):
		_use_health_flask()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("skill1", false):
		_cast_fire_skill()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("skill2", false):
		_cast_lightning_skill()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.keycode == KEY_SHIFT:
		if event.pressed and not event.echo and not _shift_held:
			_shift_held = true
			_shift_hold_time = 0.0
			_is_sprinting = false
		elif not event.pressed and _shift_held:
			var should_dash := not _is_sprinting
			_shift_held = false
			_shift_hold_time = 0.0
			_is_sprinting = false
			if should_dash:
				var dir := _movement_input()
				if dir == Vector2.ZERO:
					dir = _facing
				start_dash(dir)

func start_dash(dir: Vector2) -> void:
	if is_stunned() or is_dashing or _root_remaining > 0.0:
		return
	is_dashing = true
	dash_direction = dir.normalized()
	_dash_trail_timer = DASH_TRAIL_INTERVAL
	_spawn_dash_afterimage()
	if dash_timer != null:
		dash_timer.start()
	else:
		get_tree().create_timer(dash_duration).timeout.connect(_on_dash_timer_timeout, CONNECT_ONE_SHOT)

func _on_dash_timer_timeout() -> void:
	is_dashing = false

func enter_room(spawn_position: Vector2, refill_mana: bool = true) -> void:
	_spawn_position = spawn_position
	global_position = spawn_position
	$swordpivot.reset_motion()
	velocity = Vector2.ZERO
	is_dashing = false
	_root_remaining = 0.0
	_slow_remaining = 0.0
	if refill_mana:
		current_mana = max_mana
	if dash_timer != null:
		dash_timer.stop()
	_update_hud()

func restore_flasks_at_campfire() -> void:
	current_flask_charges = mini(
		max_flask_charges,
		current_flask_charges + campfire_flask_refill_charges
	)
	_update_hud()

func _use_health_flask() -> void:
	if current_flask_charges <= 0 or current_hp >= max_hp:
		return
	current_flask_charges -= 1
	var heal_amount := maxi(roundi(float(max_hp) * flask_heal_ratio), 1)
	current_hp = mini(current_hp + heal_amount, max_hp)
	_update_hud()

func _cast_fire_skill() -> void:
	if _fire_skill_cooldown > 0.0:
		return
	_fire_skill_cooldown = FIRE_SKILL_COOLDOWN
	var target_position := _get_skill_target_position()
	_spawn_spell_effect(target_position, &"fire")

	for tree in get_tree().get_nodes_in_group("trees"):
		if tree is Node2D and (tree as Node2D).global_position.distance_to(target_position) <= 78.0:
			if tree.has_method("ignite"):
				tree.call("ignite", 3.0)
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if (
			enemy is Node2D
			and (enemy as Node2D).global_position.distance_to(target_position) <= 58.0
			and enemy.has_method("take_damage")
		):
			enemy.call("take_damage", 25)

func _cast_lightning_skill() -> void:
	if _lightning_skill_cooldown > 0.0:
		return
	_lightning_skill_cooldown = LIGHTNING_SKILL_COOLDOWN
	var target_position := _get_skill_target_position()
	_spawn_spell_effect(target_position, &"lightning")

	for puddle in get_tree().get_nodes_in_group("puddles"):
		if (
			puddle is Node2D
			and (puddle as Node2D).global_position.distance_to(target_position) <= 72.0
			and puddle.has_method("electrify")
		):
			puddle.call("electrify", 2.2)
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if (
			enemy is Node2D
			and (enemy as Node2D).global_position.distance_to(target_position) <= 48.0
			and enemy.has_method("take_damage")
		):
			enemy.call("take_damage", 18)
			if enemy.has_method("apply_stun"):
				enemy.call("apply_stun", 0.45)

func _get_skill_target_position() -> Vector2:
	var offset := get_global_mouse_position() - global_position
	return global_position + offset.limit_length(SKILL_RANGE)

func _spawn_spell_effect(center: Vector2, animation_name: StringName) -> void:
	var current_scene := get_tree().current_scene
	if current_scene == null:
		push_error("Cannot show skill effect without a current scene")
		return

	# Reuse the atlas textures so a cast does not rasterize or upload new frames.
	var effect := AnimatedSprite2D.new()
	effect.sprite_frames = SPELL_FX_FRAMES
	effect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	effect.z_index = 2
	effect.animation_finished.connect(effect.queue_free, CONNECT_ONE_SHOT)
	current_scene.add_child(effect)
	effect.global_position = center
	effect.play(animation_name)

func _spawn_dash_afterimage() -> void:
	var current_scene := get_tree().current_scene
	if current_scene == null:
		push_error("Cannot create dash trail without a current scene")
		return

	var afterimage := Sprite2D.new()
	afterimage.texture = sprite.texture
	afterimage.hframes = sprite.hframes
	afterimage.vframes = sprite.vframes
	afterimage.frame = sprite.frame
	afterimage.centered = sprite.centered
	afterimage.offset = sprite.offset
	afterimage.flip_h = sprite.flip_h
	afterimage.texture_filter = sprite.texture_filter
	afterimage.z_index = sprite.z_index - 1
	afterimage.modulate = Color(1.0, 0.82, 0.22, 0.62)
	current_scene.add_child(afterimage)
	afterimage.global_position = sprite.global_position
	afterimage.global_rotation = sprite.global_rotation
	afterimage.global_scale = sprite.global_scale

	var fade := afterimage.create_tween()
	fade.set_parallel(true)
	fade.tween_property(afterimage, "modulate:a", 0.0, DASH_TRAIL_LIFETIME)
	fade.tween_property(afterimage, "scale", afterimage.scale * 0.78, DASH_TRAIL_LIFETIME)
	fade.set_parallel(false)
	fade.tween_callback(afterimage.queue_free)
