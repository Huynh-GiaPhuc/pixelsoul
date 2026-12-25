extends "res://scripts/pride_enemy.gd"

const Roster = preload("res://scripts/arena_roster.gd")
const Steering = preload("res://scripts/arena_steering.gd")
const Shot = preload("res://scripts/hostile_shot.gd")
const Role = Roster.Role
const Move = Roster.Move
const BARRIER := Color("80edff")
const MAGIC := Color("da91ff")
const PHYSICAL := Color("ff8465")
const ARROW := Color("ffcf58")
const LINK_RANGE := 172.0
const SUMMON_LIMIT := 3
const VOLLEY_ANGLES := [-0.25, 0.0, 0.25]
const ARCHER_SEQUENCE := [Move.ARROW, Move.VOLLEY, Move.POWER]
const RUSHES := [Move.CHARGE, Move.DASH, Move.BASH, Move.BITE]

var role := Role.LANCER
var _steering := Steering.new()
var _side := 1.0
var _special_delay := 0.0
var _ward_time := 0.0
var _guarded: CharacterBody2D
var _summons: Array[CharacterBody2D] = []
var _action := -1
var _duration := 0.0
var _rush_remaining := 0.0
var _rush_hit := false
var _aim_lines: Array[Vector2] = []


func _apply_kind(_new_kind: Kind) -> void:
	_stats = Roster.MONSTERS[role]
	_max_hp = int(_stats.hp)
	_configure_body(_stats.texture, 43.0)
	_side = -1.0 if get_index() % 2 == 0 else 1.0


func _enraged() -> bool:
	return role == Role.MAULER and get_health_ratio() < 0.35


func _physics_process(delta: float) -> void:
	if not is_alive() or not is_instance_valid(_player):
		return
	_tick_status(delta)
	_special_delay = maxf(0.0, _special_delay - delta)
	_ward_time = maxf(0.0, _ward_time - delta)
	if is_instance_valid(_guarded) and not _linked():
		_guarded = null
	_animate_pose()
	if _knockback_time > 0.0:
		_advance_knockback(delta)
		if _windup > 0.0 and _action in RUSHES:
			_cast_origin = global_position
		elif _windup > 0.0 and _mob_cast.has("speed"):
			_plot_shots()
		return
	if _stun_time > 0.0 or _player.current_hp <= 0 or not _player.is_physics_processing():
		velocity = Vector2.ZERO
		return
	if _rush_remaining > 0.0:
		_advance_rush(delta)
		return
	if _windup > 0.0:
		_windup = maxf(0.0, _windup - delta)
		if _windup == 0.0:
			_resolve_attack()
		return
	if _impact > 0.0:
		return
	var offset := _player.global_position - global_position
	var distance := offset.length()
	var direction := offset.normalized() if distance > 0.01 else Vector2.DOWN
	_facing = posmod(roundi(direction.angle() / (PI / 4.0)), 8)
	if _action == Move.SLASH:
		if _recovery <= 0.0:
			_start_move(Move.FOLLOW_UP, direction, distance)
		return
	var visible_player := _steering.clear_shot(self, _player.global_position)
	if _recovery <= 0.0:
		var choice := _choose_move(distance, visible_player)
		# An unobstructed ray does not mean the whole body fits past a corner.
		if choice in RUSHES and test_move(global_transform, _rush_motion(choice, direction, distance)):
			choice = -1
		if choice >= 0 and get_parent().reserve_attack():
			_start_move(choice, direction, distance)
			return
	_move_in_formation(direction, distance, visible_player, delta)


func _choose_move(distance: float, clear: bool) -> int:
	if role == Role.BINDER and _special_delay == 0.0 and _living_summons() < SUMMON_LIMIT:
		return Move.SUMMON
	if role == Role.BULWARK and _special_delay == 0.0:
		if distance < 215.0 or _vulnerable_ally(LINK_RANGE) != null:
			return Move.GUARD
	if not clear:
		return -1
	match role:
		Role.LANCER:
			if distance <= 116.0 and _mob_next % 2 == 1:
				return Move.SWEEP
			if distance <= 145.0:
				return Move.THRUST
			if distance <= 255.0 and _special_delay == 0.0:
				return Move.CHARGE
		Role.BULWARK:
			if distance <= 137.0:
				return Move.BASH if _mob_next % 2 == 0 else Move.SLAM
		Role.STALKER:
			if distance <= 97.0:
				return Move.SLASH
			if distance < 210.0 and _special_delay == 0.0:
				return Move.DASH
		Role.ARCHER:
			if distance < 490.0:
				return ARCHER_SEQUENCE[_mob_next % ARCHER_SEQUENCE.size()]
		Role.MAULER:
			if distance <= 132.0 and _action != Move.CRUSH:
				return Move.CRUSH
			if distance <= 194.0 and _action != Move.QUAKE:
				return Move.QUAKE
		Role.BINDER:
			if distance <= 475.0:
				return Move.BOLT if _mob_next % 2 == 0 else Move.RITUAL
		Role.WISP:
			if distance <= 100.0:
				return Move.BITE
	return -1


func _move_in_formation(direction: Vector2, distance: float, clear: bool, delta: float) -> void:
	var target := _player.global_position
	var flank := direction.orthogonal() * _side
	var desired := direction
	var speed := float(_stats.speed) * (1.0 + 0.022 * theme_index)
	if clear:
		match role:
			Role.ARCHER, Role.BINDER:
				if distance < 240.0:
					desired = -direction + flank * 0.38
					if role == Role.BINDER:
						var ally := _nearest_fighter()
						if ally:
							desired += global_position.direction_to(ally.global_position) * 0.85
				elif distance <= 335.0:
					desired = flank
					speed *= 0.72
			Role.BULWARK:
				var ally := _vulnerable_ally(340.0)
				if ally and distance > 148.0 and (_special_delay < 1.5 or _ward_time > 0.0):
					target = ally.global_position + ally.global_position.direction_to(target) * 91.0
					desired = global_position.direction_to(target) if global_position.distance_to(target) > 12.0 else Vector2.ZERO
			Role.LANCER:
				target += _player.velocity.limit_length(300.0) * minf(0.34, distance / 900.0)
				desired = global_position.direction_to(target)
			Role.STALKER, Role.WISP:
				if _recovery > 0.15 and _action in [Move.FOLLOW_UP, Move.BITE]:
					desired = flank - direction * 0.8
				elif distance > 105.0:
					desired = direction + flank * (1.1 if distance < 270.0 else 0.55)
			Role.MAULER:
				if _enraged():
					speed *= 1.38
		# Heavy attackers commit to recovery. Back off if the player stepped
		# through the charge so the next windup remains visible.
		if role in [Role.BULWARK, Role.MAULER, Role.LANCER] and _recovery > 0.0 and _action != -1:
			speed *= 0.35
		if distance < 54.0 and desired.dot(direction) > 0.65:
			desired = -direction if distance < 42.0 else Vector2.ZERO
	velocity = _steering.steer(self, desired, target, delta) * speed
	move_and_slide()


func _vulnerable_ally(limit: float) -> CharacterBody2D:
	return _closest_ally([Role.ARCHER, Role.BINDER], limit)


func _nearest_fighter() -> CharacterBody2D:
	return _closest_ally([Role.LANCER, Role.BULWARK, Role.MAULER, Role.STALKER], 380.0)


func _closest_ally(roles: Array, limit: float) -> CharacterBody2D:
	var nearest: CharacterBody2D
	for ally in get_parent().get_children():
		if ally == self or not ally.is_in_group(&"enemy") or not ally.is_alive() or ally.role not in roles:
			continue
		var gap := global_position.distance_to(ally.global_position)
		if gap < limit and _steering.clear_shot(self, ally.global_position):
			nearest = ally
			limit = gap
	return nearest


func _rush_motion(action: int, direction: Vector2, distance: float) -> Vector2:
	var attack: Dictionary = Roster.MOVES[action]
	var stop_short := float(attack.width) + 6.0
	if distance > 100.0:
		var lead := _player.velocity.limit_length(300.0) * 0.19
		direction = global_position.direction_to(_player.global_position + lead)
	return direction * clampf(distance - stop_short, 1.0, float(attack.reach))


func _start_move(action: int, direction: Vector2, distance: float) -> void:
	velocity = Vector2.ZERO
	_action = action
	_mob_cast = Roster.MOVES[action]
	_duration = float(_mob_cast.windup) * (0.68 if _enraged() else 1.0)
	_windup = _duration
	_cast_origin = global_position
	_strike_direction = direction
	_strike_length = float(_mob_cast.get("reach", 0))
	_cast_point = _cast_origin
	if action in RUSHES:
		var motion := _rush_motion(action, direction, distance)
		_strike_direction = motion.normalized()
		_strike_length = motion.length()
	elif _mob_cast.has("speed"):
		# Predict once at draw time. Turning after the warning evades the shot.
		var lead_time := minf(0.52, distance / float(_mob_cast.speed))
		var lead := _player.velocity.limit_length(300.0) * lead_time
		var aim := _player.global_position + lead
		if not global_position.is_equal_approx(aim):
			_strike_direction = global_position.direction_to(aim)
		_plot_shots()
	elif action == Move.RITUAL:
		_cast_point = _player.global_position
	elif action == Move.CRUSH:
		_cast_point += direction * minf(distance, 78.0)
	_facing = posmod(roundi(_strike_direction.angle() / (PI / 4.0)), 8)


func _plot_shots() -> void:
	_cast_origin = global_position
	_aim_lines.clear()
	for angle in VOLLEY_ANGLES if _action == Move.VOLLEY else [0.0]:
		var end := _cast_origin + _strike_direction.rotated(angle) * 1050.0
		var ray := PhysicsRayQueryParameters2D.create(_cast_origin, end, 1)
		var wall := get_world_2d().direct_space_state.intersect_ray(ray)
		_aim_lines.append(wall.get("position", end))


func _resolve_attack() -> void:
	_impact = IMPACT_DURATION
	_recovery = float(_mob_cast.get("recovery", 0.40)) * (0.73 if _enraged() else 1.0 - 0.03 * theme_index)
	match _action:
		Move.GUARD:
			_ward_time = 1.85
			_guarded = _vulnerable_ally(LINK_RANGE)
			_special_delay = 5.6
		Move.SUMMON:
			_summon_wisps()
			_special_delay = 7.0
		Move.ARROW, Move.VOLLEY, Move.POWER, Move.BOLT:
			for end in _aim_lines:
				var shot := Shot.new()
				get_parent().add_child(shot)
				shot.launch(global_position, global_position.direction_to(end),
					float(_mob_cast.speed), int(_mob_cast.damage), _action == Move.BOLT)
			_mob_next += 1
			_side *= -1.0
		Move.CHARGE, Move.DASH, Move.BASH, Move.BITE:
			_rush_remaining = _strike_length
			_rush_hit = false
			if _action in [Move.CHARGE, Move.DASH]:
				_special_delay = 3.35
			if _action == Move.BASH:
				_mob_next += 1
		Move.THRUST, Move.SLASH:
			_hit_lane(_strike_length)
			_mob_next += 1
		_:
			if _player.global_position.distance_to(_cast_point) <= _strike_length + PLAYER_HIT_MARGIN:
				_hurt_player()
			_mob_next += 1
			if _action == Move.FOLLOW_UP:
				_side *= -1.0


func _advance_rush(delta: float) -> void:
	# Sweep only the ground actually travelled. An intervening pillar or enemy
	# ends the charge, and the player can still step out of its path.
	var speed := 1200.0 if _action == Move.DASH else 830.0
	var step := minf(_rush_remaining, speed * delta)
	var before := global_position
	var collision := move_and_collide(_strike_direction * step)
	_rush_remaining = 0.0 if collision else maxf(0.0, _rush_remaining - step)
	if not _rush_hit:
		var nearest := Geometry2D.get_closest_point_to_segment(_player.global_position, before, global_position)
		if _player.global_position.distance_to(nearest) <= float(_mob_cast.width) + PLAYER_HIT_MARGIN:
			_hurt_player()
			_rush_hit = true
	if _rush_remaining == 0.0:
		_impact = IMPACT_DURATION


func _hit_lane(length: float) -> void:
	var offset := _player.global_position - _cast_origin
	var along := offset.dot(_strike_direction)
	if along >= -PLAYER_HIT_MARGIN and along <= length + PLAYER_HIT_MARGIN:
		if absf(offset.cross(_strike_direction)) <= float(_mob_cast.width) + PLAYER_HIT_MARGIN:
			_hurt_player()


func _hurt_player() -> void:
	if not _steering.clear_shot(self, _player.global_position):
		return
	var hp_before: int = _player.current_hp
	_player.take_damage(int(_mob_cast.damage))
	if _action == Move.BASH and _player.current_hp < hp_before:
		_player.apply_stun(0.46)


func _living_summons() -> int:
	_summons = _summons.filter(func(w): return is_instance_valid(w) and w.is_alive())
	return _summons.size()


func _summon_wisps() -> void:
	var remaining := mini(2, SUMMON_LIMIT - _living_summons())
	if remaining <= 0:
		return
	var shape := CircleShape2D.new()
	shape.radius = Roster.MONSTERS[Role.WISP].radius + 3.0
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.collision_mask = 1 | 2 | 4
	for angle in [0.0, PI, PI * 0.5, -PI * 0.5, PI * 0.25, -PI * 0.75, -PI * 0.25, PI * 0.75]:
		var point := global_position + _strike_direction.orthogonal().rotated(angle) * 62.0
		query.transform = Transform2D(0, point)
		if not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
			continue
		if _player.global_position.distance_to(point) < 80.0 or not _steering.clear_shot(self, point):
			continue
		var wisp: CharacterBody2D = get_parent().spawn_enemy(Role.WISP, point)
		wisp._side = 1.0 if _summons.size() % 2 else -1.0
		wisp._recovery = 0.60 + 0.22 * _summons.size()
		_summons.append(wisp)
		remaining -= 1
		if remaining == 0:
			break


func _linked() -> bool:
	return (_ward_time > 0.0 and is_instance_valid(_guarded) and _guarded.is_alive()
		and global_position.distance_to(_guarded.global_position) <= LINK_RANGE
		and _steering.clear_shot(self, _guarded.global_position))


func _protected() -> bool:
	if _ward_time > 0.0:
		return true
	if role in [Role.ARCHER, Role.BINDER]:
		for ally in get_parent().get_children():
			if ally.is_in_group(&"enemy") and ally.is_alive() and ally._guarded == self and ally._linked():
				return true
	return false


func _apply_damage(amount: int) -> bool:
	if _protected():
		amount = ceili(amount * 0.25)
	if not super._apply_damage(amount):
		return false
	if not is_alive():
		for wisp in _summons:
			if is_instance_valid(wisp):
				wisp.hp = 0
				wisp.queue_free()
	return true


func take_blade_hit(amount: int, direction: Vector2) -> bool:
	if not super.take_blade_hit(amount, direction):
		return false
	if role == Role.BULWARK:
		_knockback *= 0.16
	elif role == Role.MAULER:
		_knockback *= 0.44
	_rush_remaining = 0.0
	return true


func apply_stun(duration: float) -> void:
	super.apply_stun(duration)
	_ward_time = 0.0
	_rush_remaining = 0.0
	_action = -1


func _animate_pose() -> void:
	_sprite.position.x = 0.0
	_sprite.rotation = 0.0
	_sprite.scale = Vector2.ONE * float(_stats.height) / 43.0
	if role == Role.WISP:
		_sprite.position.y -= 5.0 + 3.0 * sin(_bob_phase)
	if _enraged() and _flash_time <= 0.0:
		_sprite.modulate = Color(1.45, 0.76, 0.63, _sprite.modulate.a)
	if _windup > 0.0:
		var load_up := 1.0 - _windup / _duration
		_sprite.position -= _strike_direction * 6.0 * load_up
		_sprite.scale *= Vector2(1.0 + 0.09 * load_up, 1.0 - 0.09 * load_up)
		_sprite.rotation = -_strike_direction.x * 0.16 * load_up
	elif _impact > 0.0:
		_sprite.position += _strike_direction * 8.0 * _impact / IMPACT_DURATION
	elif _rush_remaining > 0.0:
		_sprite.rotation = _strike_direction.x * 0.26


func _bar_top() -> float:
	return -roundf(float(_stats.height) * 0.74) - 9.0


func _draw_health_bar() -> void:
	var width := float(_stats.radius) * 2.0
	var at := Vector2(-width * 0.5, _bar_top())
	var fill := Color("f5c06b") if not _enraged() else Color("ff5841")
	if _ward_time > 0.0:
		fill = BARRIER
	draw_rect(Rect2(at, Vector2(width, 4)).grow(2.0), INK)
	draw_rect(Rect2(at, Vector2(width, 4)), Color("602736"))
	draw_rect(Rect2(at, Vector2(ceilf(width * get_health_ratio()), 4)), fill)
	for threshold in range(60, _max_hp, 60):
		var marker := at + Vector2(roundf(width * threshold / _max_hp), 0)
		draw_rect(Rect2(marker, Vector2(1, 4)), INK)


func _draw() -> void:
	if not is_alive():
		return
	super._draw()
	if _ward_time > 0.0:
		VFX.aura(self, Vector2(0, -14), 45, BARRIER, _ward_time * 0.5)
		if is_instance_valid(_guarded):
			var ally := to_local(_guarded.global_position) + Vector2(0, -14)
			draw_line(Vector2(0, -14), ally, Color(BARRIER, 0.42), 5)
			draw_line(Vector2(0, -14), ally, BARRIER, 1.5)
			VFX.aura(self, ally, 38, BARRIER, _ward_time * 0.5)
	if _enraged():
		VFX.aura(self, Vector2(0, -15), 48, Color("ff5522"), 0.5 + 0.5 * sin(_bob_phase))
	if _rush_remaining > 0.0:
		var tint := MAGIC if role in [Role.STALKER, Role.WISP] else PHYSICAL
		var tail := to_local(_cast_origin).limit_length(85.0)
		for i: int in [-1, 0, 1]:
			var at := Vector2(0, -12) + _strike_direction.orthogonal() * i * 10.0
			draw_line(at, at + tail, Color(tint, 0.6), 5.0)


func _draw_attack() -> void:
	var impact := clampf(_impact / IMPACT_DURATION, 0.0, 1.0)
	var progress := 1.0 - _windup / _duration
	var at := to_local(_cast_origin)
	var tint := MAGIC if role in [Role.BINDER, Role.WISP, Role.STALKER] else PHYSICAL
	if _action == Move.GUARD or _action == Move.SUMMON:
		if _action == Move.GUARD:
			tint = BARRIER
		VFX.aura(self, at, _strike_length, tint, progress)
	elif _mob_cast.has("speed"):
		if _action != Move.BOLT:
			tint = ARROW
		for endpoint in _aim_lines:
			var end := to_local(endpoint)
			if _windup > 0.0:
				draw_dashed_line(at, end, Color(tint, 0.60), 2.0, 10.0)
				var width := 4.0 if _action == Move.POWER else 2.0
				draw_line(at, at.lerp(end, progress), Color(tint, 0.85), width)
			else:
				draw_line(at, at + (end - at).limit_length(45.0), Color(tint, impact), 5.0)
	elif _mob_cast.has("width"):
		VFX.lane(self, at, _strike_direction, _strike_length, float(_mob_cast.width), tint, progress, impact)
	else:
		VFX.burst(self, to_local(_cast_point), _strike_length, tint, progress, impact,
			_action in [Move.CRUSH, Move.RITUAL])
	if _windup > 0.0:
		_draw_windup_title(_mob_cast.title, tint)
