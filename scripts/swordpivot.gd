extends Node2D

@export_group("Cấu hình Kiếm")
@export var max_distance: float = 40.0
@export var follow_speed: float = 25.0
@export var distance: float
@export var max_radius: float = 100.0
@export_range(0.1, 5.0, 0.1) var sensitivity: float = 1.0
@export var rotation_speed: float = 50.0
@onready var sword = $sword2

@export_group("Đổi Kiếm")
@export var sword_1: Area2D
@export var sword_2: Area2D
@export var start_with_sword_1: bool = true

var active_sword: Area2D
var _warned_missing_sword: bool = false
var _is_dragging: bool = false

func _ready() -> void:
	if max_radius <= 0.0:
		max_radius = 100.0

	if sword_1 == null:
		sword_1 = get_node_or_null("sword")
	if sword_2 == null:
		sword_2 = get_node_or_null("sword2")

	if sword_1 != null and sword_2 != null:
		if start_with_sword_1:
			_equip_sword(sword_1, sword_2)
		else:
			_equip_sword(sword_2, sword_1)
	elif sword_1 != null:
		active_sword = sword_1
		active_sword.visible = true
	elif sword_2 != null:
		active_sword = sword_2
		active_sword.visible = true
	elif sword != null and sword is Area2D:
		active_sword = sword
		active_sword.visible = true

func _process(delta: float) -> void:
	if delta <= 0.0:
		return

	if active_sword == null:
		if not _warned_missing_sword:
			push_warning("swordpivot: active_sword đang null! Kiểm tra lại tên node 'sword'/'sword2' hoặc Inspector.")
			_warned_missing_sword = true
		return

	if _is_wielder_stunned() and _is_dragging:
		_end_swing()

	var mouse_world_pos: Vector2 = get_global_mouse_position()
	var to_mouse: Vector2 = mouse_world_pos - global_position
	var raw_dist: float = to_mouse.length()

	var limit_radius: float = max_radius if max_radius > 0.0 else max_distance
	var clamped_dist: float = min(raw_dist * sensitivity, limit_radius)
	distance = clamped_dist

	var dir: Vector2 = to_mouse.normalized() if raw_dist > 0.001 else Vector2.UP
	var target_global_pos: Vector2 = global_position + dir * clamped_dist

	active_sword.global_position = active_sword.global_position.lerp(
		target_global_pos,
		clamp(follow_speed * delta, 0.0, 1.0)
	)

	var target_angle: float = dir.angle() + PI * 0.5
	active_sword.global_rotation = lerp_angle(
		active_sword.global_rotation,
		target_angle,
		clamp(rotation_speed * delta, 0.0, 1.0)
	)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_begin_swing()
		else:
			_end_swing()
		get_viewport().set_input_as_handled()
		return

	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		if sword_1 == null or sword_2 == null:
			return
		if active_sword == sword_1:
			_equip_sword(sword_2, sword_1)
		else:
			_equip_sword(sword_1, sword_2)

## Returns whether the active blade is being swung by a mouse drag.
func is_swinging() -> bool:
	return _is_dragging

func _begin_swing() -> void:
	if active_sword == null or _is_wielder_stunned():
		return
	_is_dragging = true
	_reset_swing_tracking(active_sword)

func _end_swing() -> void:
	_is_dragging = false
	if active_sword != null:
		_reset_swing_tracking(active_sword)

func _reset_swing_tracking(sword_to_reset: Area2D) -> void:
	sword_to_reset.set("last_position", sword_to_reset.global_position)
	sword_to_reset.set("accumulated_distance", 0.0)
	sword_to_reset.set("current_speed", 0.0)
	sword_to_reset.set("_swing_locked", false)

func _is_wielder_stunned() -> bool:
	var wielder := get_parent()
	return wielder != null and wielder.has_method("is_stunned") and bool(wielder.call("is_stunned"))

func _equip_sword(equip: Area2D, unequip: Area2D) -> void:
	if _is_dragging:
		_end_swing()
	active_sword = equip

	unequip.visible = false
	unequip.set_process(false)
	unequip.set_process_unhandled_input(false)
	unequip.set_deferred("monitoring", false)
	unequip.set_deferred("monitorable", false)

	equip.visible = true
	equip.set_process(true)
	equip.set_process_unhandled_input(true)
	equip.set_deferred("monitoring", true)
	equip.set_deferred("monitorable", true)
	equip.global_position = global_position
	equip.last_position = equip.global_position
	equip.accumulated_distance = 0.0
