extends Node2D

const WORLD := 1
const PLAYER := 2
const ENEMY := 4 | 32 # Movement bodies and the taller blade hurtboxes.
const GOLD := Color("ffc34c")
const RETURNED := Color("67f5e8")
const VIOLET := Color("bc71ff")

var velocity := Vector2.ZERO
var is_magic := false
var reflected := false
var _damage: int
var _player: CharacterBody2D
var _pivot: Node2D
var _age := 0.0


func launch(origin: Vector2, direction: Vector2, speed: float, damage: int, magic: bool = false) -> void:
	add_to_group("hostile_shot")
	process_physics_priority = 20 # Resolve after the sword sweep at priority 10.
	top_level = true
	z_index = 4
	global_position = origin
	global_rotation = direction.angle()
	velocity = direction.normalized() * speed
	_damage = damage
	is_magic = magic
	_player = get_tree().get_first_node_in_group("player") as CharacterBody2D
	if _player and not is_magic:
		_pivot = _player.get_node_or_null("swordpivot") as Node2D
	queue_redraw()


func _physics_process(delta: float) -> void:
	if is_queued_for_deletion():
		return
	_age += delta
	if (_age >= 5.0 or velocity.is_zero_approx() or not is_instance_valid(_player)
			or _player.current_hp <= 0 or _player.side_view):
		queue_free()
		return
	_advance(delta)
	if is_magic:
		queue_redraw()


func _advance(delta: float) -> void:
	# Sweep the leading point first so neither a parry nor damage can bypass cover.
	var motion := velocity * delta
	var mask := WORLD | (ENEMY if reflected else PLAYER)
	var ray := PhysicsRayQueryParameters2D.create(global_position, global_position + motion, mask)
	ray.hit_from_inside = true
	ray.collide_with_areas = reflected
	var hit := get_world_2d().direct_space_state.intersect_ray(ray)
	if (not reflected and is_instance_valid(_pivot) and not _player.is_stunned()
			and velocity.dot(_pivot.global_position - global_position) > 0.0):
		var blocked_at := INF if hit.is_empty() else global_position.distance_to(hit.position) / motion.length()
		var t: float = _pivot.parry_arrow(global_position, motion, blocked_at)
		if t >= 0.0:
			global_position += motion * t
			_reflect()
			if t < 1.0:
				_advance(delta * (1.0 - t))
			return
	if hit.is_empty():
		global_position += motion
		return
	var target: Node = hit.collider
	if target is Area2D:
		target = target.get_parent()
	if target.is_in_group("enemy" if reflected else "player") and target.has_method("take_damage"):
		target.take_damage(_damage)
	queue_free()


func _reflect() -> void:
	reflected = true
	# Aim once at the nearest exposed enemy. If none remain, reverse course.
	var direction := -velocity.normalized()
	var nearest := INF
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy.is_queued_for_deletion() or not enemy is Node2D:
			continue
		var offset: Vector2 = enemy.global_position - global_position
		if offset.is_zero_approx() or offset.length_squared() >= nearest:
			continue
		var sight := PhysicsRayQueryParameters2D.create(global_position, enemy.global_position, WORLD)
		if get_world_2d().direct_space_state.intersect_ray(sight).is_empty():
			nearest = offset.length_squared()
			direction = offset.normalized()
	velocity = direction * maxf(520.0, velocity.length() * 1.4)
	global_rotation = direction.angle()
	queue_redraw()


func _draw() -> void:
	var tint := VIOLET if is_magic else (RETURNED if reflected else GOLD)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(2, 2))
	for i in 7:
		var fade := 1.0 - i / 7.0
		var x := (-6.0 if is_magic else -15.0) - i * 3.0
		draw_rect(Rect2(x, -2, 3, 4), Color(tint, fade * 0.22))
		draw_rect(Rect2(x, -1, 3, 2), Color(tint, fade * 0.65))
	if is_magic:
		var pulse := roundf(sin(_age * 22.0))
		draw_circle(Vector2.ZERO, 9 + pulse, Color(tint, 0.25))
		for i in range(-4, 5):
			var width := 5 - absi(i)
			draw_rect(Rect2(-width, i, width * 2, 1), tint)
		draw_rect(Rect2(-3, -1, 7, 2), Color.WHITE)
		draw_rect(Rect2(-1, -3, 2, 6), Color.WHITE)
		for side in [-1, 1]:
			draw_rect(Rect2(-9 + pulse * side, 4 * side, 2, 2), tint.lightened(0.6))
	else:
		# Stepped arrowhead and split fletching, with a bright shaft over dark trim.
		draw_rect(Rect2(-16, -1.5, 15, 3), Color("412632"))
		for i in 4:
			draw_rect(Rect2(-2 - i, -1 - i, 2, 2 + 2 * i), tint)
			if i > 0:
				draw_rect(Rect2(-14 - i, -1 - i, 3, 1), tint)
				draw_rect(Rect2(-14 - i, i, 3, 1), tint.darkened(0.2))
		draw_rect(Rect2(-16, -0.5, 15, 1), tint.lightened(0.76))
		draw_rect(Rect2(-4, -2, 2, 2), Color.WHITE)
