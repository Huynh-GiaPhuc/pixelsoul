extends RefCounted

const WORLD := 1
const LOOK_AHEAD := 34.0
const PERSONAL_SPACE := 68.0
const HEADINGS := 16

var _detour := Vector2.ZERO
var _detour_time := 0.0


func clear_shot(body: CharacterBody2D, target: Vector2) -> bool:
	var ray := PhysicsRayQueryParameters2D.create(body.global_position, target, WORLD)
	return body.get_world_2d().direct_space_state.intersect_ray(ray).is_empty()


func steer(body: CharacterBody2D, desired: Vector2, target: Vector2, delta: float) -> Vector2:
	_detour_time = maxf(0.0, _detour_time - delta)
	if desired.is_zero_approx():
		return Vector2.ZERO
	var heading := (desired.normalized() + _separation(body)).normalized()
	var offset := target - body.global_position
	var distance := LOOK_AHEAD
	if heading.dot(offset.normalized()) > 0.85:
		# Short probes let us reach a player standing flush against a wall.
		distance = clampf(offset.length() * 0.2, 4.0, LOOK_AHEAD)
	# Test the actual foot circle against both terrain and other enemies.
	if not body.test_move(body.global_transform, heading * distance):
		return heading

	# Favor the same side of a pillar until we've rounded its corner.
	var preference := heading
	if _detour_time > 0.0:
		preference += _detour * 0.95
	_detour = _open_direction(body, preference, distance)
	if _detour.is_zero_approx() and distance > 8.0:
		# In a crowd a smaller step can open up an escape route.
		_detour = _open_direction(body, preference, 8.0)
	_detour_time = 0.28
	return _detour


func _open_direction(body: CharacterBody2D, preference: Vector2, distance: float) -> Vector2:
	var best := Vector2.ZERO
	var best_score := -INF
	for index in HEADINGS:
		var candidate := Vector2.from_angle(TAU * index / HEADINGS)
		var score := candidate.dot(preference)
		if score > best_score and not body.test_move(body.global_transform, candidate * distance):
			best_score = score
			best = candidate
	return best


func _separation(body: CharacterBody2D) -> Vector2:
	var push := Vector2.ZERO
	for ally in body.get_parent().get_children():
		if ally == body or not ally is CharacterBody2D or not ally.is_in_group(&"enemy"):
			continue
		var away: Vector2 = body.global_position - ally.global_position
		var distance := away.length()
		if distance < PERSONAL_SPACE:
			push += away.normalized() * (1.0 - distance / PERSONAL_SPACE)
	return push.limit_length(0.75)
