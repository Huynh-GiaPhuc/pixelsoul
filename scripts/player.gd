extends CharacterBody2D

@onready var collision: CollisionShape2D = $CollisionShape2D
@onready var sprite: Sprite2D = $Sprite2D
@onready var dash_timer: Timer = $Timer

@export var speed: float = 300.0
@export var dash_speed: float = 600.0
@export var dash_duration: float = 0.2
@export var sprint_speed: float = 450.0

const DASH_TRAIL_INTERVAL := 0.035
const DASH_TRAIL_LIFETIME := 0.18
const FIRE_SKILL_COOLDOWN := 1.5
const LIGHTNING_SKILL_COOLDOWN := 2.5
const SKILL_RANGE := 300.0
const SPELL_EFFECT_FRAMES: SpriteFrames = preload("res://asset/environment/spell_fx_frames.tres")

@export_group("Tài nguyên")
@export var max_hp: int = 100
@export var max_mana: int = 100
@export var shift_hold_threshold: float = 0.2
@export var respawn_delay: float = 2.0

var current_hp: int = 0
var current_mana: int = 0
var is_dashing: bool = false
var dash_direction: Vector2 = Vector2.ZERO
var _shift_held: bool = false
var _shift_hold_time: float = 0.0
var _is_sprinting: bool = false
var _hud_health_fill: ColorRect
var _hud_mana_fill: ColorRect
var _death_overlay: ColorRect
var _spawn_position: Vector2
var _is_dead: bool = false
var _stun_remaining: float = 0.0
var _dash_trail_timer: float = 0.0
var _fire_skill_cooldown: float = 0.0
var _lightning_skill_cooldown: float = 0.0

func _ready() -> void:
	_spawn_position = global_position
	current_hp = max_hp
	current_mana = max_mana
	_create_hud()
	_update_hud()
	if dash_timer != null:
		dash_timer.wait_time = dash_duration
		dash_timer.one_shot = true
		if not dash_timer.timeout.is_connected(_on_dash_timer_timeout):
			dash_timer.timeout.connect(_on_dash_timer_timeout)

func _physics_process(delta: float) -> void:
	if _is_dead:
		return
	_fire_skill_cooldown = maxf(_fire_skill_cooldown - delta, 0.0)
	_lightning_skill_cooldown = maxf(_lightning_skill_cooldown - delta, 0.0)
	if _stun_remaining > 0.0:
		_stun_remaining = maxf(_stun_remaining - delta, 0.0)
		velocity = Vector2.ZERO
		move_and_slide()
		return

	var input_dir := Input.get_vector("left", "right", "up", "down")

	if _shift_held and not _is_sprinting:
		_shift_hold_time += delta
		if _shift_hold_time >= shift_hold_threshold:
			_is_sprinting = true

	if input_dir.x > 0:
		sprite.flip_h = true
	elif input_dir.x < 0:
		sprite.flip_h = false

	var sprinting_now := _shift_held and _is_sprinting and input_dir != Vector2.ZERO
	if is_dashing:
		velocity = dash_direction * dash_speed
	elif sprinting_now:
		velocity = input_dir * sprint_speed
	else:
		velocity = input_dir * speed

	move_and_slide()
	_clamp_to_viewport()
	if is_dashing:
		_dash_trail_timer -= delta
		if _dash_trail_timer <= 0.0:
			_spawn_dash_afterimage()
			_dash_trail_timer = DASH_TRAIL_INTERVAL
	_update_hud()

func _clamp_to_viewport() -> void:
	var viewport_rect := get_viewport().get_visible_rect()
	var half_size := Vector2.ZERO
	if collision.shape != null:
		half_size = collision.shape.get_rect().size * collision.global_scale.abs() * 0.5

	var min_position := viewport_rect.position + half_size
	var max_position := viewport_rect.end - half_size
	global_position = global_position.clamp(min_position, max_position)

func take_damage(amount: int) -> void:
	if amount <= 0 or _is_dead:
		return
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

func _create_hud() -> void:
	var hud_layer := CanvasLayer.new()
	hud_layer.layer = 10
	add_child(hud_layer)

	_hud_health_fill = _create_hud_bar(hud_layer, 20.0, Color(0.85, 0.12, 0.12))
	_hud_mana_fill = _create_hud_bar(hud_layer, 42.0, Color(0.18, 0.48, 0.95))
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
	velocity = Vector2.ZERO
	is_dashing = false
	_shift_held = false
	_is_sprinting = false
	_stun_remaining = 0.0
	collision.set_deferred("disabled", true)
	_death_overlay.visible = true

	await get_tree().create_timer(respawn_delay).timeout
	global_position = _spawn_position
	current_hp = max_hp
	current_mana = max_mana
	collision.set_deferred("disabled", false)
	_death_overlay.visible = false
	_is_dead = false
	_update_hud()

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

func _set_hud_fill(fill: ColorRect, current: float, maximum: float) -> void:
	var ratio := 0.0
	if maximum > 0:
		ratio = clampf(float(current) / float(maximum), 0.0, 1.0)
	fill.size.x = 216.0 * ratio

func _unhandled_input(event: InputEvent) -> void:
	if is_stunned():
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
				var dir := Input.get_vector("left", "right", "up", "down")
				if dir == Vector2.ZERO:
					dir = Vector2.RIGHT if sprite.flip_h else Vector2.LEFT
				start_dash(dir)

func start_dash(dir: Vector2) -> void:
	if is_stunned() or is_dashing:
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

func enter_room(spawn_position: Vector2) -> void:
	_spawn_position = spawn_position
	global_position = spawn_position
	velocity = Vector2.ZERO
	is_dashing = false
	if dash_timer != null:
		dash_timer.stop()

func _cast_fire_skill() -> void:
	if _fire_skill_cooldown > 0.0:
		return
	_fire_skill_cooldown = FIRE_SKILL_COOLDOWN
	var target_position := _get_skill_target_position()
	_spawn_spell_effect(target_position, "fire")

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
	_spawn_spell_effect(target_position, "lightning")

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

func _spawn_spell_effect(center: Vector2, animation_name: String) -> void:
	var current_scene := get_tree().current_scene
	if current_scene == null:
		push_error("Cannot show skill effect without a current scene")
		return
	var effect := AnimatedSprite2D.new()
	effect.sprite_frames = SPELL_EFFECT_FRAMES
	effect.animation = animation_name
	effect.scale = Vector2.ONE * 1.25
	effect.z_index = 2
	current_scene.add_child(effect)
	effect.global_position = center
	effect.animation_finished.connect(effect.queue_free, CONNECT_ONE_SHOT)
	effect.play()

func _spawn_dash_afterimage() -> void:
	var current_scene := get_tree().current_scene
	if current_scene == null:
		push_error("Cannot create dash trail without a current scene")
		return

	var afterimage := Sprite2D.new()
	afterimage.texture = sprite.texture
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
