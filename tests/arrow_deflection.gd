# Run with Godot --headless --path . --script tests/arrow_deflection.gd
extends SceneTree

const Shot = preload("res://scripts/hostile_shot.gd")
const STEP := 1.0 / 60.0
const HOLD := Vector2(500, 250)
const SWING := Vector2(800, 550)
var hero
var pivot
var failures := 0


class Target extends StaticBody2D:
	var damage := 0

	func take_damage(amount: int) -> void:
		damage += amount


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS  ", message)
	else:
		failures += 1
		push_error(message)


func _place(body: StaticBody2D, at: Vector2, size: Vector2) -> void:
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	shape.shape.size = size
	body.add_child(shape)
	body.position = at
	root.add_child(body)


func _fire(origin := Vector2(500, 420), speed := 600.0, magic := false) -> Shot:
	hero.current_hp = 100
	pivot.reset_motion()
	for i in 12:
		pivot.advance_blade(HOLD, STEP)
	var shot := Shot.new()
	root.add_child(shot)
	shot.launch(origin, Vector2.DOWN, speed, 12, magic)
	return shot


func _fly(shot: Shot, cursor := SWING) -> void:
	for i in 35:
		if shot.is_queued_for_deletion():
			break
		pivot.advance_blade(cursor, STEP)
		shot._physics_process(STEP)


func _run() -> void:
	root.size = Vector2i(1000, 800)
	hero = load("res://scene/player.tscn").instantiate()
	hero.scale = Vector2(0.3, 0.3)
	hero.position = Vector2(500, 550)
	hero.invulnerability_duration = 0.0
	hero.hit_stun_duration = 0.0
	root.add_child(hero)
	pivot = hero.get_node("swordpivot")
	pivot.set_physics_process(false)
	var target := Target.new()
	target.add_to_group("enemy")
	target.collision_layer = 4
	_place(target, Vector2(574, 255), Vector2(40, 40))
	await physics_frame

	# The arrow crosses the turning edge between the start and end of one real tick.
	var shot := _fire(Vector2(513, 390), 3600.0)
	pivot.advance_blade(SWING, STEP)
	await physics_frame
	_check(shot.reflected and shot.velocity.x > 0 and target.damage == 0, "The arrow turns before dealing damage")
	_fly(shot)
	_check(shot.is_queued_for_deletion() and target.damage == 12 and hero.current_hp == 100, "Return hit damages the off-axis target once")
	_fly(_fire(), HOLD)
	_check(hero.current_hp == 88, "A stationary sword cannot block arrows")
	_fly(_fire(Vector2(500, 420), 600.0, true))
	_check(hero.current_hp == 88, "Magic passes through a fast swing")
	_fly(_fire(Vector2(500, 240), 30000.0), HOLD)
	_check(hero.current_hp == 88, "Fast shots cannot tunnel through the player")
	pivot._equip(pivot.sword_2)
	_fly(_fire(Vector2(500, 435)))
	_check(target.damage == 24 and hero.current_hp == 100, "The second sword can also deflect")

	_place(StaticBody2D.new(), Vector2(500, 365), Vector2(140, 3))
	await physics_frame
	for magic in [false, true]:
		shot = _fire(Vector2(500, 240), 30000.0, magic)
		_fly(shot)
		_check(not shot.reflected and shot.is_queued_for_deletion() and hero.current_hp == 100,
			"Thin cover stops %s before the blade or player" % ("magic" if magic else "arrows"))
	shot = _fire(Vector2(500, 435))
	_fly(shot)
	_check(shot.reflected and shot.is_queued_for_deletion() and target.damage == 24, "Cover blocks return shots")
	shot = _fire(Vector2(500, 525))
	shot.queue_free()
	shot._physics_process(STEP)
	_check(hero.current_hp == 100, "Clearing a wave cancels imminent hits")
	shot = _fire()
	hero.current_hp = 0
	shot._physics_process(STEP)
	_check(shot.is_queued_for_deletion() and shot.position.y == 420, "Player death clears shots")
	shot = _fire(Vector2(500, 525))
	hero.set_side_view(true)
	shot._physics_process(STEP)
	_check(shot.is_queued_for_deletion() and hero.current_hp == 100, "Shots cannot carry over to the platformer")
	print("Projectile failures = ", failures)
	quit(1 if failures else 0)
