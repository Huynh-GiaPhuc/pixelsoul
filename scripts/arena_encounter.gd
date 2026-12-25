extends Node2D

signal objective_changed(text: String)

const Roster = preload("res://scripts/arena_roster.gd")
const Monster = preload("res://scripts/arena_enemy.gd")
const VFX = preload("res://scripts/mob_attack_vfx.gd")
const ARRIVAL_TIME := 1.65
# Each row leaves room for the largest monster on every variant of the map.
const NORTH := [Vector2(260, 295), Vector2(498, 327), Vector2(718, 266), Vector2(851, 382)]
const SOUTH := [Vector2(745, 635), Vector2(518, 595), Vector2(281, 655), Vector2(151, 541)]

var wave := 0
var _act := 0
var _waves: Array
var _player: CharacterBody2D
var _arrivals: Array[Vector2] = []
var _arrival_time := 0.0
var _attack_delay := 0.0


func start(act: int, player: CharacterBody2D) -> void:
	_act = act
	_player = player
	_waves = Roster.WAVES[act]
	_prepare_wave()
	_spawn_wave()


func _prepare_wave() -> void:
	_arrivals.clear()
	for i in _waves[wave].size():
		var point: Vector2 = NORTH[i]
		if point.distance_to(_player.position) < 260.0:
			point = SOUTH[i]
		_arrivals.append(point)


func _spawn_wave() -> void:
	for i in _arrivals.size():
		var enemy := spawn_enemy(_waves[wave][i], _arrivals[i])
		enemy._recovery = 0.55 + i * 0.19
	_arrivals.clear()
	var hint := "Vung kiếm để phản tên" if Roster.Role.ARCHER in _waves[wave] else "Dọn sạch quái vật"
	if Roster.Role.BINDER in _waves[wave]:
		hint = "Hạ pháp sư để diệt các hồn ma"
	objective_changed.emit("Đợt %d/%d   ·   %s" % [wave + 1, _waves.size(), hint])


func spawn_enemy(role: int, at: Vector2) -> CharacterBody2D:
	var monster := Monster.new()
	monster.role = role
	monster.theme_index = _act
	monster.position = at
	add_child(monster)
	return monster


# Stagger attack starts even when several pursuers reach the player together.
func reserve_attack() -> bool:
	if _attack_delay > 0.0:
		return false
	_attack_delay = 0.31 - _act * 0.016
	return true


func _physics_process(delta: float) -> void:
	_attack_delay = maxf(0.0, _attack_delay - delta)


func is_clear(delta: float) -> bool:
	if _arrival_time > 0.0:
		_arrival_time = maxf(0.0, _arrival_time - delta)
		if _arrival_time == 0.0:
			_spawn_wave()
		queue_redraw()
		return false
	for child in get_children():
		if child.is_in_group(&"enemy") and child.is_alive():
			return false
	for shot in get_children():
		if shot.is_in_group(&"hostile_shot"):
			shot.queue_free()
	if wave + 1 == _waves.size():
		return true
	wave += 1
	_prepare_wave()
	_arrival_time = ARRIVAL_TIME
	objective_changed.emit("Tiếp viện   ·   Đợt %d/%d" % [wave + 1, _waves.size()])
	queue_redraw()
	return false


func _draw() -> void:
	for point in _arrivals:
		var progress := 1.0 - _arrival_time / ARRIVAL_TIME
		VFX.burst(self, point, 40.0, Color("df9fff"), progress, 0.0, true)
		VFX.aura(self, point, 48.0, Color("ffdfa2"), progress)
