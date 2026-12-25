# Run with Godot --headless --path . --script tests/arena_encounters.gd
extends SceneTree

const Roster = preload("res://scripts/arena_roster.gd")
const Role = Roster.Role
const Move = Roster.Move
const Shot = preload("res://scripts/hostile_shot.gd")
var game
var hero
var room
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS  ", message)
	else:
		failures += 1
		push_error(message)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _run() -> void:
	root.size = Vector2i(1000, 800)
	game = load("res://scene/pride_act.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	hero = game._player
	hero.get_node("swordpivot").set_physics_process(false)
	await _campaign_waves()
	game._act_index = 0
	game._enter_room(0)
	room = game._room
	game.set_physics_process(false)
	await _fighters()
	await _shooters()
	await _summons()
	print("Arena failures = ", failures)
	quit(1 if failures else 0)


func _campaign_waves() -> void:
	for act in 7:
		game._act_index = act
		game._enter_room(0)
		room = game._room
		await _ticks(2)
		var waves: Array = Roster.WAVES[act]
		var valid := true
		for i in waves.size():
			var roles := []
			for mob in room.get_children():
				roles.append(mob.role)
				valid = valid and mob.hp == Roster.MONSTERS[mob.role].hp
				valid = valid and mob._sprite.texture.get_size() == Vector2(240, 384)
				mob.take_damage(5000)
			valid = valid and roles == waves[i] and not game._door_open
			var shot := Shot.new()
			room.add_child(shot)
			shot.launch(Vector2(500, 610), Vector2.DOWN, 400.0, 20)
			await _ticks(3)
			valid = valid and not is_instance_valid(shot) and hero.current_hp == 100
			if i + 1 < waves.size():
				valid = valid and not game._door_open and room._arrival_time > 0.0
				await _ticks(100)
		_check(valid and game._door_open, "Act %d spawns the full roster and opens only after the last wave" % (act + 1))
		hero.global_position = game.EXIT
		await _ticks(3)
		_check(hero.side_view and game._room_index == 1 and not game._door_open
			and game._room.get_child_count() == (1 if act == 2 else 2), "Act %d keeps its platformer lineup" % (act + 1))


func _fixture(role: int, at: Vector2, player_at: Vector2):
	for child in room.get_children():
		child.queue_free()
	await _ticks(2)
	hero.enter_room(player_at)
	hero.current_hp = 100
	hero._invulnerability_remaining = 0.0
	hero._stun_remaining = 0.0
	room._attack_delay = 0.0
	var enemy = room.spawn_enemy(role, at)
	# Let Godot register the shapes before the first physics query.
	enemy.set_physics_process(false)
	await _ticks(2)
	enemy.set_physics_process(true)
	return enemy


func _fighters() -> void:
	var lancer = await _fixture(Role.LANCER, Vector2(295, 315), Vector2(295, 578))
	_check(not lancer._steering.clear_shot(lancer, hero.position), "Cover breaks line of sight")
	var went_around := false
	for i in 140:
		await physics_frame
		if lancer.position.y > 398 and lancer.position.y < 456:
			went_around = absf(lancer.position.x - 302.0) > 56.0
		if hero.current_hp < 100:
			break
	_check(went_around and hero.current_hp < 100, "Lancer rounds cover and lands an attack")
	_check(lancer._choose_move(100.0, true) in [Move.THRUST, Move.SWEEP], "Lancer switches to melee up close")

	var tank = await _fixture(Role.BULWARK, Vector2(500, 405), Vector2(500, 507))
	var archer = room.spawn_enemy(Role.ARCHER, Vector2(589, 410))
	archer.apply_stun(3.0)
	await _ticks(30)
	tank.take_blade_hit(20, Vector2.LEFT)
	archer.take_damage(20)
	_check(tank.hp == 235 and archer.hp == 80 and tank._guarded == archer, "Bulwark blocks 75% for itself and an exposed ally")
	await _ticks(11)
	_check(tank.position.x > 491.0 and tank.position.x < 500.0, "Bulwark resists knockback")
	tank.apply_stun(0.5)
	await _ticks(16)
	archer.take_damage(20)
	_check(archer.hp == 60, "Stunning the Bulwark breaks its protection")
	tank = await _fixture(Role.BULWARK, Vector2(500, 405), Vector2(500, 507))
	tank._special_delay = 3.0
	await _ticks(40)
	_check(hero.current_hp == 85 and hero._stun_remaining > 0.30, "Bash inflicts a brief extended stun")

	var stalker = await _fixture(Role.STALKER, Vector2(500, 324), Vector2(500, 590))
	await _ticks(8)
	_check(absf(stalker.position.x - 500) > 10, "Stalker approaches from a flank")
	var seen := []
	var retreated := false
	for i in 155:
		await physics_frame
		if stalker._action not in seen:
			seen.append(stalker._action)
		if stalker._action == Move.FOLLOW_UP and stalker.velocity.dot(stalker.position - hero.position) > 0:
			retreated = true
	_check(Move.DASH in seen and Move.SLASH in seen and Move.FOLLOW_UP in seen and retreated,
		"Stalker dashes, double slashes, and withdraws")

	var mauler = await _fixture(Role.MAULER, Vector2(500, 420), Vector2(500, 528))
	await _ticks(45)
	_check(hero.current_hp == 100 and mauler._windup > 0.0, "Mauler warns before crushing")
	await _ticks(16)
	_check(hero.current_hp == 65, "Crushing blow deals 35 damage")
	mauler.take_damage(130)
	mauler._start_move(Move.QUAKE, Vector2.DOWN, 108.0)
	_check(mauler._enraged() and mauler._duration < Roster.MOVES[Move.QUAKE].windup,
		"Mauler attacks faster below 35% HP")
	mauler = await _fixture(Role.MAULER, Vector2(500, 340), Vector2(500, 520))
	await _ticks(5)
	_check(mauler._action == Move.QUAKE, "Mauler opens with Earthquake outside hammer range")
	await _ticks(220)
	_check(mauler._action == Move.CRUSH and hero.current_hp == 40,
		"After Earthquake the Mauler closes the gap and lands its crushing blow")


func _shooters() -> void:
	var archer = await _fixture(Role.ARCHER, Vector2(500, 470), Vector2(500, 566))
	archer._recovery = 0.5
	await _ticks(15)
	_check(archer.position.y < 440, "Archer retreats from melee")
	hero.position = Vector2(500, 706)
	await _ticks(12)
	_check(absf(archer.velocity.x) > 70, "Archer strafes at bow range")
	hero.velocity = Vector2(200, 0)
	archer._start_move(Move.VOLLEY, Vector2.DOWN, 300.0)
	var lines: Array = archer._aim_lines.duplicate()
	_check(archer._strike_direction.x > 0.15 and lines.size() == 3, "Spread aims ahead of a moving player")
	await _ticks(46)
	_check(get_nodes_in_group(&"hostile_shot").size() == 3 and archer._aim_lines == lines,
		"Three arrows follow the locked warning")
	archer._mob_next = 2
	_check(archer._choose_move(300.0, true) == Move.POWER and archer._choose_move(300.0, false) == -1,
		"Archer waits for a clear shot before drawing a power arrow")

	var binder = await _fixture(Role.BINDER, Vector2(500, 333), Vector2(500, 583))
	binder._start_move(Move.RITUAL, Vector2.DOWN, 250.0)
	hero.position.x += 160.0
	await _ticks(72)
	_check(hero.current_hp == 100 and binder._cast_point == Vector2(500, 583), "Dark ritual stays on its marked tile and can be dodged")
	binder._start_move(Move.BOLT, binder.position.direction_to(hero.position), 300.0)
	await _ticks(37)
	var bolt = get_first_node_in_group(&"hostile_shot")
	_check(is_instance_valid(bolt) and bolt.is_magic, "Binder fires a magic projectile")


func _summons() -> void:
	var binder = await _fixture(Role.BINDER, Vector2(500, 288), Vector2(500, 620))
	await _ticks(60)
	_check(binder._living_summons() == 2 and binder._summons[0]._side != binder._summons[1]._side,
		"Binder summons a pair of flanking Wisps")
	binder._summon_wisps()
	binder._summon_wisps()
	_check(binder._living_summons() == 3, "A Binder can have at most three Wisps")
	binder._summons[0].take_damage(25)
	await _ticks(2)
	_check(binder._living_summons() == 2, "Fallen Wisps free a summon slot")
	binder._summon_wisps()
	var other = room.spawn_enemy(Role.BINDER, Vector2(205, 300))
	other._summon_wisps()
	binder.take_damage(110)
	await _ticks(2)
	_check(get_nodes_in_group(&"enemy").size() == 3 and other._living_summons() == 2,
		"Killing a Binder clears only its own Wisps")
