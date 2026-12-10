extends Area2D

@export_group("Cấu hình Sát thương Kiếm")
@export var base_damage: float = 20.0
@export var min_swing_distance: float = 30.0
@export var min_speed_threshold: float = 200.0
@export var hit_cooldown: float = 0.4

@export_group("Hiệu ứng Kiếm Phóng (Crit & Store)")
@export var projectile_scene: PackedScene

var last_position: Vector2 = Vector2.ZERO
var accumulated_distance: float = 0.0
var current_speed: float = 0.0
var enemy_cooldowns: Dictionary = {}
var has_stored_projectile: bool = false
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

	var satisfied_distance = accumulated_distance >= min_swing_distance
	var satisfied_speed = current_speed >= min_speed_threshold
	if (satisfied_distance or satisfied_speed) and not _swing_locked:
		_swing_locked = true

	if satisfied_distance and satisfied_speed and not has_stored_projectile:
		has_stored_projectile = true
		accumulated_distance = 0.0
		print("Đã lưu trữ 1 viên đạn kiếm. Nhấn F để phóng.")

	var overlapping_targets = get_overlapping_bodies() + get_overlapping_areas()
	for target in overlapping_targets:
		_try_deal_damage(target, satisfied_distance and satisfied_speed)

	if _swing_locked and current_speed < min_speed_threshold * 0.25:
		_swing_locked = false
		accumulated_distance = 0.0

func _unhandled_input(event: InputEvent) -> void:
	if not visible or _is_wielder_stunned():
		return

	if event.is_action_pressed("sword_skill", false) and has_stored_projectile:
		_release_stored_projectile()
		has_stored_projectile = false
		get_viewport().set_input_as_handled()

func _try_deal_damage(target: Node, is_crit: bool) -> void:
	if not target.is_in_group("enemy") or not target.has_method("take_damage") or target in enemy_cooldowns:
		return

	var satisfied_distance = accumulated_distance >= min_swing_distance
	var satisfied_speed = current_speed >= min_speed_threshold

	if satisfied_distance or satisfied_speed:
		var damage_multiplier = 1.5 if is_crit else 1.0
		var final_damage = int(base_damage * damage_multiplier)

		target.take_damage(final_damage)
		enemy_cooldowns[target] = hit_cooldown
		accumulated_distance = 0.0

func _reset_swing_tracking() -> void:
	last_position = global_position
	accumulated_distance = 0.0
	current_speed = 0.0
	_swing_locked = false

func _release_stored_projectile() -> void:
	if not projectile_scene:
		print("Chưa gán PackedScene cho projectile_scene trong Inspector!")
		return

	var proj = projectile_scene.instantiate()
	proj.global_position = global_position

	var shoot_dir = Vector2.UP.rotated(global_rotation)
	proj.setup(shoot_dir, global_rotation)

	get_tree().current_scene.add_child(proj)
	print("Đã phóng đạn kiếm đã lưu.")

func _is_wielder_stunned() -> bool:
	var wielder := get_parent().get_parent()
	return wielder != null and wielder.has_method("is_stunned") and bool(wielder.call("is_stunned"))
