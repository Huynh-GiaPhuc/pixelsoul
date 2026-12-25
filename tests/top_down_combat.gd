# Run with Godot --headless --path . --script tests/top_down_combat.gd
extends SceneTree

const STEP := 1.0 / 60.0
var game
var hero
var pivot
var cursor := Vector2.ZERO
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
	else:
		print("PASS  ", message)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
		pivot.advance_blade(cursor, STEP)


func _run() -> void:
	root.size = Vector2i(1000, 800)
	game = load("res://scene/pride_act.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	hero = game.get_node("CharacterBody2D")
	pivot = hero.get_node("swordpivot")
	# Drive the same physics code with fixed world coordinates instead of the desktop cursor.
	pivot.set_physics_process(false)
	hero.enter_room(Vector2(500, 550))
	var guard = game._room.get_child(0)
	var behind = game._room.get_child(1)
	for enemy in game._room.get_children():
		enemy.apply_stun(10.0)
	guard.position = Vector2(500, 445)
	behind.position = Vector2(500, 330)
	var health: int = guard.hp
	cursor = Vector2(500, 240)
	await _ticks(1)
	_check(pivot.active_sword.global_position.distance_to(hero.position) <= 14.01, "Hilt speed is capped")
	await _ticks(1)
	var first_tip: Vector2 = pivot.active_sword.to_global(pivot.active_sword.tip)
	_check(guard.hp == health - 20 and behind.hp == behind._max_hp, "Only the first target takes contact damage without a click")
	_check(first_tip.y >= guard.position.y + 19, "Blade stops at the near edge")
	_check(guard.is_damage_immune() and guard._sprite.modulate.a < 0.9, "Hit makes the guard translucent")
	guard.take_damage(10)
	_check(not guard.take_blade_hit(10, Vector2.UP) and guard.hp == health - 20, "Spell and blade damage share immunity")
	await _ticks(9)
	_check(guard.position.y < 405 and pivot.active_sword.to_global(pivot.active_sword.tip).y > first_tip.y + 30, "Enemy and blade separate in opposite directions")
	await _ticks(34)
	_check(not guard.is_damage_immune() and guard._sprite.modulate.a == 1.0, "Guard becomes vulnerable after the flash")
	_check(guard.hp == health - 20, "Resting against a target does not repeat damage on a timer")
	cursor = Vector2(740, 550)
	await _ticks(17)
	_check(pivot.active_sword.global_position.x > 590, "The blade slides free when aim changes")
	cursor = Vector2(450, 200)
	await _ticks(22)
	_check(not is_instance_valid(guard) or guard.hp < health - 20, "A fresh sweep hits again")

	# A sweep above the feet still connects with the upper body.
	game._enter_room(0)
	hero.enter_room(Vector2(500, 550))
	for enemy in game._room.get_children():
		enemy.apply_stun(10.0)
	guard = game._room.get_child(0)
	cursor = Vector2(285, 573)
	await _ticks(18)
	guard.position = Vector2(543, 453)
	guard.hp = 100
	cursor = Vector2(615, 354)
	await _ticks(14)
	_check(guard.hp == 40, "A fast, wide sweep connects above the feet and earns a critical")
	var tip: Vector2 = pivot.active_sword.to_global(pivot.active_sword.tip)
	_check(pivot._effects._points[-1].is_equal_approx(tip), "Trail follows the visible sword tip")
	var pinned = game._room.get_child(2)
	pinned.position = Vector2(886, 338)
	pinned.take_blade_hit(1, Vector2.RIGHT)
	await _ticks(10)
	_check(pinned.position.x > 886 and pinned.position.x <= 896.1, "Knockback stops at walls")

	game._enter_room(1)
	var elite = game._room.get_child(0)
	elite.apply_stun(5.0)
	elite.position = hero.position + Vector2(80, 0)
	cursor = elite.position
	await _ticks(20)
	_check(not pivot.visible and pivot._effects._points.is_empty() and elite.hp == elite._max_hp, "Side view disables blade and clears its trail")
	for i in 3:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		root.push_input(click, true)
		click.pressed = false
		root.push_input(click, true)
		await _ticks(17)
	_check(elite.hp == elite._max_hp - 106 and not elite.is_damage_immune(), "Platformer keeps the 26 / 32 / 48 click combo")

	game._enter_room(2)
	var boss = game._boss
	boss.apply_stun(8.0)
	cursor = Vector2(500, 230)
	await _ticks(15)
	_check(pivot.visible and boss.hp == boss._max_hp, "Room change does not sweep across the map")
	var swap := InputEventAction.new()
	swap.action = "swap"
	swap.pressed = true
	root.push_input(swap, true)
	_check(pivot.active_sword == pivot.sword_2, "Weapon swap selects the second sword")
	boss.position = Vector2(500, 510)
	await _ticks(3)
	_check(boss.hp < boss._max_hp and boss.is_damage_immune(), "Moving onto the second blade also triggers contact")
	await _ticks(8)
	_check(absf(boss.position.y - 495) < 1.0, "Boss knockback is lighter")
	cursor = Vector2(730, 664)
	await _ticks(22)
	boss.take_damage(10000)
	var phase_two_hp: int = boss.hp
	boss.take_damage(10000)
	_check(boss.kind == game.ENEMY.Kind.SOVEREIGN and boss.hp == phase_two_hp and phase_two_hp > 0, "Phase change preserves immunity")
	print("Combat failures = ", failures)
	quit(1 if failures else 0)
