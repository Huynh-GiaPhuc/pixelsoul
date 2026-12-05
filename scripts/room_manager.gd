extends Node2D

const ORC_SCENE: PackedScene = preload("res://scene/orc.tscn")
const SOLDIER_SCENE: PackedScene = preload("res://scene/soldier.tscn")
const SLIME_SCENE: PackedScene = preload("res://scene/slime.tscn")
const WOLF_PACK_SCENE: PackedScene = preload("res://scene/wolf_pack.tscn")
const TREE_SCENE: PackedScene = preload("res://scene/tree.tscn")
const PUDDLE_SCENE: PackedScene = preload("res://scene/puddle.tscn")
const EXIT_TEXTURE: Texture2D = preload("res://asset/environment/room_exit.png")

var room_number: int = 1
var _player: CharacterBody2D
var _room_contents: Node2D
var _floor: Polygon2D
var _border: Line2D
var _room_label: Label
var _exit_label: Label
var _exit_area: Area2D
var _exit_visual: Sprite2D
var _room_cleared: bool = false
var _transitioning: bool = false

func _ready() -> void:
	_player = get_tree().get_first_node_in_group("player") as CharacterBody2D
	if _player == null:
		push_error("RoomManager requires a player in the 'player' group")
		set_process(false)
		return
	_create_room_visuals()
	_create_room_ui()
	_create_exit()
	_start_room()

func _process(_delta: float) -> void:
	if _room_contents == null:
		return
	if _room_cleared:
		if _exit_area.overlaps_body(_player):
			call_deferred("_advance_room")
		return
	if _alive_enemy_count() == 0:
		_unlock_exit()

func _create_room_visuals() -> void:
	_floor = Polygon2D.new()
	_floor.polygon = PackedVector2Array([
		Vector2.ZERO,
		Vector2(1000.0, 0.0),
		Vector2(1000.0, 800.0),
		Vector2(0.0, 800.0)
	])
	_floor.z_index = -100
	add_child(_floor)

	_border = Line2D.new()
	_border.points = PackedVector2Array([
		Vector2(22.0, 22.0),
		Vector2(978.0, 22.0),
		Vector2(978.0, 778.0),
		Vector2(22.0, 778.0)
	])
	_border.closed = true
	_border.width = 12.0
	_border.z_index = -90
	add_child(_border)

func _create_room_ui() -> void:
	var ui := CanvasLayer.new()
	ui.layer = 5
	add_child(ui)

	_room_label = Label.new()
	_room_label.position = Vector2(270.0, 16.0)
	_room_label.size = Vector2(460.0, 38.0)
	_room_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_label.add_theme_font_size_override("font_size", 22)
	ui.add_child(_room_label)

	var controls := Label.new()
	controls.text = "Q: LỬA    E: ĐIỆN (NGẮM BẰNG CHUỘT)"
	controls.position = Vector2(20.0, 758.0)
	controls.size = Vector2(350.0, 28.0)
	controls.add_theme_font_size_override("font_size", 14)
	ui.add_child(controls)

	_exit_label = Label.new()
	_exit_label.text = "CỬA ĐÓNG"
	_exit_label.size = Vector2(150.0, 30.0)
	_exit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_exit_label.add_theme_font_size_override("font_size", 16)
	ui.add_child(_exit_label)

func _create_exit() -> void:
	_exit_area = Area2D.new()
	_exit_area.collision_layer = 0
	_exit_area.collision_mask = 2
	var exit_shape := CollisionShape2D.new()
	var exit_circle := CircleShape2D.new()
	exit_circle.radius = 38.0
	exit_shape.shape = exit_circle
	_exit_area.add_child(exit_shape)

	_exit_visual = Sprite2D.new()
	_exit_visual.texture = EXIT_TEXTURE
	_exit_visual.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_exit_visual.z_index = 2
	_exit_area.add_child(_exit_visual)
	_exit_area.body_entered.connect(_on_exit_body_entered)
	add_child(_exit_area)

func _start_room() -> void:
	_room_cleared = false
	_transitioning = false
	_room_contents = Node2D.new()
	_room_contents.name = "RoomContents"
	add_child(_room_contents)
	_update_room_theme()
	_place_player_at_entry()
	_spawn_environment()
	_spawn_enemies()
	_update_exit()
	_room_label.text = "PHÒNG %d — TIÊU DIỆT HẾT QUÁI" % room_number

func _update_room_theme() -> void:
	var floor_colors: Array[Color] = [
		Color(0.15, 0.17, 0.20),
		Color(0.17, 0.15, 0.20),
		Color(0.13, 0.19, 0.19),
		Color(0.20, 0.16, 0.13)
	]
	_floor.color = floor_colors[(room_number - 1) % floor_colors.size()]
	_border.default_color = _floor.color.lightened(0.4)

func _spawn_environment() -> void:
	var tree_positions: Array[Vector2] = [
		Vector2(350.0, 270.0),
		Vector2(670.0, 520.0)
	]
	var puddle_positions: Array[Vector2] = [
		Vector2(500.0, 600.0),
		Vector2(790.0, 270.0)
	]
	if room_number % 2 == 0:
		tree_positions.reverse()
		puddle_positions.reverse()
	for spawn_position in tree_positions:
		_add_environment_object(TREE_SCENE, spawn_position)
	for spawn_position in puddle_positions:
		_add_environment_object(PUDDLE_SCENE, spawn_position)

func _add_environment_object(scene: PackedScene, spawn_position: Vector2) -> void:
	var instance := scene.instantiate() as Node2D
	if instance == null:
		push_error("Environment scenes must have a Node2D root")
		return
	instance.position = spawn_position
	_room_contents.add_child(instance)

func _spawn_enemies() -> void:
	var spawn_points: Array[Vector2] = [
		Vector2(210.0, 150.0),
		Vector2(500.0, 155.0),
		Vector2(800.0, 150.0),
		Vector2(230.0, 400.0),
		Vector2(500.0, 400.0),
		Vector2(770.0, 400.0),
		Vector2(250.0, 650.0),
		Vector2(750.0, 650.0)
	]
	spawn_points.shuffle()
	var enemy_count := mini(3 + int((room_number - 1) / 2), 6)
	var base_scenes: Array[PackedScene] = [ORC_SCENE, SOLDIER_SCENE, SLIME_SCENE]
	var pack_added := false
	for index in range(enemy_count):
		var enemy_scene: PackedScene
		if room_number % 2 == 1 and not pack_added and index == 0:
			enemy_scene = WOLF_PACK_SCENE
			pack_added = true
		else:
			enemy_scene = base_scenes.pick_random()
		var enemy := enemy_scene.instantiate() as Node2D
		if enemy == null:
			push_error("Enemy scenes must have a Node2D root")
			continue
		enemy.position = spawn_points[index]
		_room_contents.add_child(enemy)

func _alive_enemy_count() -> int:
	var count := 0
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if not _room_contents.is_ancestor_of(enemy):
			continue
		if not enemy.has_method("is_alive"):
			push_error("Enemy %s does not implement is_alive()" % enemy.name)
			continue
		if bool(enemy.call("is_alive")):
			count += 1
	return count

func _unlock_exit() -> void:
	_room_cleared = true
	_exit_visual.modulate = Color(0.58, 1.0, 0.62)
	_room_label.text = "PHÒNG %d ĐÃ SẠCH — ĐI TỚI CỬA XANH" % room_number
	_exit_label.text = "SANG PHÒNG KHÁC"
	if _exit_area.overlaps_body(_player):
		call_deferred("_advance_room")

func _update_exit() -> void:
	var exit_side := (room_number - 1) % 4
	match exit_side:
		0:
			_exit_area.position = Vector2(950.0, 400.0)
			_exit_label.position = Vector2(740.0, 385.0)
		1:
			_exit_area.position = Vector2(500.0, 55.0)
			_exit_label.position = Vector2(425.0, 108.0)
		2:
			_exit_area.position = Vector2(50.0, 400.0)
			_exit_label.position = Vector2(95.0, 385.0)
		_:
			_exit_area.position = Vector2(500.0, 745.0)
			_exit_label.position = Vector2(425.0, 660.0)
	_exit_visual.rotation = 0.0
	_exit_visual.modulate = Color(1.0, 0.62, 0.52)
	_exit_label.text = "CỬA ĐÓNG"

func _place_player_at_entry() -> void:
	var exit_side := (room_number - 1) % 4
	var entry_position: Vector2
	match exit_side:
		0:
			entry_position = Vector2(70.0, 400.0)
		1:
			entry_position = Vector2(500.0, 745.0)
		2:
			entry_position = Vector2(930.0, 400.0)
		_:
			entry_position = Vector2(500.0, 55.0)
	if _player.has_method("enter_room"):
		_player.call("enter_room", entry_position)
	else:
		_player.global_position = entry_position

func _on_exit_body_entered(body: Node2D) -> void:
	if body == _player and _room_cleared:
		call_deferred("_advance_room")

func _advance_room() -> void:
	if not _room_cleared or _transitioning:
		return
	_transitioning = true
	room_number += 1
	var previous_contents := _room_contents
	remove_child(previous_contents)
	previous_contents.queue_free()
	_room_contents = null
	_start_room()
