extends Node2D

const Blade = preload("res://scripts/sword.gd")
const BladeEffects = preload("res://scripts/blade_effects.gd")
# Bound the movement of the tip as well as the hilt between contact tests.
const SWEEP_STEP := 2.0
const HIT_PAUSE := 0.033
const RECOIL_TIME := 0.135
const CRIT_SPEED := 550.0
const CRIT_TRAVEL := 145.0

@export_group("Sword motion")
@export var max_radius := 100.0
@export var follow_speed := 840.0
@export var rotation_speed := 11.5
@export var recoil_distance := 38.0
@export_group("Đổi Kiếm")
@export var sword_1: Blade
@export var sword_2: Blade
@export var start_with_sword_1 := true

var active_sword: Blade
var _effects := BladeEffects.new()
var _query := PhysicsShapeQueryParameters2D.new()
# Store the last world pose so player movement is swept too, including dashes.
var _pose: Transform2D
var _recoil_left := 0.0
var _kick := Vector2.ZERO
var _twist := 0.0
var _swing_travel := 0.0
var _blocked_by: Node2D
# Arrows resolve after melee. Keep the actual edge poses, including early stops.
var _parry_poses: Array[Transform2D] = []
var _parry_steps := 0
var _parry_frame := -1


func _ready() -> void:
	process_physics_priority = 10 # Resolve against this tick's player and enemy positions.
	add_child(_effects)
	move_child(_effects, 0)
	_equip(sword_1 if start_with_sword_1 else sword_2)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("swap", false) and is_visible_in_tree():
		_equip(sword_2 if active_sword == sword_1 else sword_1)
		get_viewport().set_input_as_handled()


func _equip(blade: Blade) -> void:
	_parry_poses.clear()
	var first := active_sword == null
	active_sword = blade
	for item in [sword_1, sword_2]:
		item.visible = item == blade
		item.monitorable = item == blade
		item.monitoring = false # The sweep below is the sole melee damage source.
	_query.collide_with_areas = true
	_query.shape = blade.edge.shape
	_query.collision_mask = blade.collision_mask
	if first:
		reset_motion()
	else:
		_effects.reset(blade.trail_color)
		_swing_travel = 0.0
		blade.global_transform = _pose


func reset_motion() -> void:
	_parry_poses.clear()
	_recoil_left = 0.0
	_swing_travel = 0.0
	_blocked_by = null
	_pose = Transform2D(0.0, global_scale, 0.0, global_position)
	active_sword.global_transform = _pose
	_effects.reset(active_sword.trail_color)


func _physics_process(delta: float) -> void:
	advance_blade(get_global_mouse_position(), delta)


func advance_blade(cursor: Vector2, delta: float) -> void:
	_parry_poses.clear()
	if not is_visible_in_tree():
		return
	var wielder := get_parent()
	if wielder.has_method("is_stunned") and wielder.is_stunned():
		_swing_travel = 0.0
		_recoil_left = 0.0
		_pose = active_sword.global_transform
		_effects.advance(delta, _pose * active_sword.tip)
		return
	var next := _rebound(delta) if _recoil_left > 0.0 else _follow(cursor, delta)
	# A dash during recoil can pull the player well past a waiting blade.
	# Reel it in at the same capped speed, still testing the return path.
	var tether := max_radius + recoil_distance
	if next.origin.distance_to(global_position) > tether:
		var limit := global_position + (next.origin - global_position).limit_length(tether)
		next.origin = _pose.origin.move_toward(limit, follow_speed * delta)
	_sweep(next, delta)
	active_sword.global_transform = _pose
	_effects.advance(delta, _pose * active_sword.tip)


func _follow(cursor: Vector2, delta: float) -> Transform2D:
	var offset := cursor - global_position
	var angle := _pose.get_rotation()
	if offset.length_squared() > 4.0:
		angle = rotate_toward(angle, offset.angle() + PI / 2.0, rotation_speed * delta)
	# Aim the middle of the cutting edge at the cursor when in reach.
	var reach := clampf(offset.length() + active_sword.edge.position.y * global_scale.y, 0, max_radius)
	var target := global_position + Vector2.UP.rotated(angle) * reach
	var hilt := _pose.origin.move_toward(target, follow_speed * delta)
	return Transform2D(angle, global_scale, 0.0, hilt)


func _rebound(delta: float) -> Transform2D:
	var before := minf(_recoil_left / RECOIL_TIME, 1.0)
	_recoil_left = maxf(0.0, _recoil_left - delta)
	var after := minf(_recoil_left / RECOIL_TIME, 1.0)
	var step := before * before - after * after
	return Transform2D(_pose.get_rotation() + _twist * step, global_scale, 0.0, _pose.origin + _kick * step)


func _sweep(next: Transform2D, delta: float) -> void:
	var space := get_world_2d().direct_space_state
	var start := _pose
	var turn := angle_difference(start.get_rotation(), next.get_rotation())
	var travel := start.origin.distance_to(next.origin) + absf(turn) * active_sword.tip.length() * global_scale.y
	var steps := maxi(1, ceili(travel / SWEEP_STEP))
	var tip_motion := next * active_sword.tip - start * active_sword.tip
	# Only a sustained, fast arc earns a critical. Resting contact still deals base damage.
	var fast_arc := (_recoil_left <= 0.0 and absf(turn) > 1.2 * delta
		and tip_motion.length() >= CRIT_SPEED * delta)
	if not fast_arc:
		_swing_travel = 0.0
	var parrying := fast_arc and get_tree().has_group("hostile_shot")
	if parrying:
		_parry_steps = steps
		_parry_frame = Engine.get_physics_frames()

	# Include the starting pose: an enemy can walk into a stationary blade.
	var correction := Vector2.ZERO
	var touching: Node2D
	for i in range(steps + 1):
		var last_tip := _pose * active_sword.tip
		_pose = start.interpolate_with(next, float(i) / steps)
		_pose.origin += correction
		_query.transform = _pose * active_sword.edge.transform
		if parrying:
			_parry_poses.append(_query.transform.affine_inverse())
		var hit := space.get_rest_info(_query)
		if hit.is_empty():
			if fast_arc and _swing_travel < CRIT_TRAVEL:
				_swing_travel += last_tip.distance_to(_pose * active_sword.tip)
				if _swing_travel >= CRIT_TRAVEL:
					active_sword.on_critical_swing()
			continue
		var enemy := instance_from_id(hit.collider_id) as Node2D
		if enemy is Area2D:
			enemy = enemy.get_parent() as Node2D
		if not enemy or not enemy.is_in_group("enemy") or not enemy.has_method("take_damage"):
			continue
		# Keep the edge on the near side of the contact plane. Carry only
		# the correction forward so the blade can still slide off tangentially.
		var push := _separate(hit.point, hit.normal)
		_pose.origin += push
		correction += push
		if enemy != _blocked_by and enemy != touching and _impact(enemy, hit, tip_motion, turn):
			_blocked_by = enemy
			return
		touching = enemy
	# Pressing against one target must not auto-hit when its immunity expires.
	_blocked_by = touching


## Returns the time of blade contact within this tick, or -1 for a miss.
func parry_arrow(origin: Vector2, motion: Vector2, blocked_at: float) -> float:
	if _parry_poses.is_empty() or _parry_frame != Engine.get_physics_frames() or not is_visible_in_tree():
		return -1.0
	var edge := active_sword.edge.shape.get_rect().grow(4.0 / global_scale.x)
	# Sample the arrow and sword at the same time, even for very fast shots.
	var samples := maxi(_parry_steps, ceili(motion.length() / SWEEP_STEP))
	for i in range(samples + 1):
		var t := float(i) / samples
		var pose := roundi(t * _parry_steps)
		if t >= blocked_at or pose >= _parry_poses.size():
			break
		var head := origin + motion * t
		if edge.has_point(_parry_poses[pose] * head):
			_effects.impact(head, -motion.normalized(), false)
			return t
	return -1.0


func _separate(point: Vector2, normal: Vector2) -> Vector2:
	var edge := _query.transform
	var half_size := active_sword.edge.shape.get_rect().size * 0.5
	var extent := absf(normal.dot(edge.x)) * half_size.x + absf(normal.dot(edge.y)) * half_size.y
	var depth := extent - (edge.origin - point).dot(normal)
	return normal * maxf(0.0, depth + 0.35)


func _impact(enemy: Node2D, hit: Dictionary, motion: Vector2, turn: float) -> bool:
	var normal: Vector2 = hit.normal
	var critical := _swing_travel >= CRIT_TRAVEL
	if not active_sword.strike(enemy, -normal, critical):
		return false
	_swing_travel = 0.0
	# Kick back along the contact normal with a little of the reversed swing.
	_kick = (normal - motion.normalized() * 0.45).normalized() * recoil_distance
	_twist = -signf(turn) * 0.23
	_recoil_left = HIT_PAUSE + RECOIL_TIME
	_effects.impact(hit.point, normal, critical)
	return true
