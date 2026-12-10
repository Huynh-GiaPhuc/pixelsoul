extends Area2D

@export_group("Cấu hình Sát thương Kiếm")
@export var base_damage: float = 20.0
@export var min_swing_distance: float = 30.0
@export var min_speed_threshold: float = 200.0
@export var hit_cooldown: float = 0.4

var last_position: Vector2 = Vector2.ZERO
var accumulated_distance: float = 0.0
var current_speed: float = 0.0
var enemy_cooldowns: Dictionary = {}
var activate: bool = true
var _swing_locked: bool = false

func _ready() -> void:
	last_position = global_position

func _process(delta: float) -> void:
	if not visible or delta <= 0:
		return

	for enemy in enemy_cooldowns.keys():
		enemy_cooldowns[enemy] -= delta
		if enemy_cooldowns[enemy] <= 0:
			enemy_cooldowns.erase(enemy)

	if _is_wielder_stunned():
		_reset_swing_tracking()
		return

	var pivot := get_parent()
	if pivot == null or not pivot.has_method("is_swinging") or not bool(pivot.call("is_swinging")):
		_reset_swing_tracking()
		return

	var frame_distance = global_position.distance_to(last_position)
	accumulated_distance += frame_distance
	current_speed = frame_distance / delta
	last_position = global_position

	var swing_ready := accumulated_distance >= min_swing_distance or current_speed >= min_speed_threshold
	if swing_ready and not _swing_locked:
		_swing_locked = true

	var overlapping_targets = get_overlapping_bodies() + get_overlapping_areas()
	for target in overlapping_targets:
		_try_deal_damage(target)

	if _swing_locked and current_speed < min_speed_threshold * 0.25:
		_swing_locked = false
		accumulated_distance = 0.0

func _try_deal_damage(target: Node) -> void:
	if not target.is_in_group("enemy") or not target.has_method("take_damage") or target in enemy_cooldowns:
		return

	var satisfied_distance = accumulated_distance >= min_swing_distance
	var satisfied_speed = current_speed >= min_speed_threshold

	if satisfied_distance or satisfied_speed:
		var damage_multiplier = 1.0

		if satisfied_distance and satisfied_speed:
			damage_multiplier = 3.0
			print("CRITICAL SWING! Hệ số: 3.0x")
		else:
			print("Normal Swing. Hệ số: 1.0x")

		var final_damage = int(base_damage * damage_multiplier)
		target.take_damage(final_damage)

		enemy_cooldowns[target] = hit_cooldown
		accumulated_distance = 0.0

func _reset_swing_tracking() -> void:
	last_position = global_position
	accumulated_distance = 0.0
	current_speed = 0.0
	_swing_locked = false

func _is_wielder_stunned() -> bool:
	var wielder := get_parent().get_parent()
	return wielder != null and wielder.has_method("is_stunned") and bool(wielder.call("is_stunned"))
