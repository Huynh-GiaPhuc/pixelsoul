extends Node2D

const ORC_SCENE: PackedScene = preload("res://scene/orc.tscn")
const SOLDIER_SCENE: PackedScene = preload("res://scene/soldier.tscn")
const SLIME_SCENE: PackedScene = preload("res://scene/slime.tscn")
const WOLF_PACK_SCENE: PackedScene = preload("res://scene/wolf_pack.tscn")
const TREE_SCENE: PackedScene = preload("res://scene/tree.tscn")
const PUDDLE_SCENE: PackedScene = preload("res://scene/puddle.tscn")
const ROOM_TEXTURE: Texture2D = preload("res://asset/environment/jungle_room.svg")
const EXIT_TEXTURE: Texture2D = preload("res://asset/environment/room_exit.svg")
const CAMPFIRE_FRAMES: SpriteFrames = preload("res://asset/environment/tree_fire_frames.tres")

enum RoomType { COMBAT, CAMPFIRE, ELITE }

var room_number: int = 1
var _player: CharacterBody2D
var _room_contents: Node2D
var _floor: Polygon2D
var _border: Line2D
var _room_label: Label
var _exit_label: Label
var _exit_area: Area2D
var _exit_visual: Sprite2D
var _ui_layer: CanvasLayer
var _route_choice_panel: PanelContainer
var _room_type: RoomType = RoomType.COMBAT
var _next_room_type: RoomType = RoomType.COMBAT
var _room_cleared: bool = false
var _transitioning: bool = false
var _route_choice_active: bool = false
var _branch_route_selected: bool = false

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
	if _route_choice_active:
		return
	if _room_cleared:
		if _exit_area.overlaps_body(_player):
			call_deferred("_advance_room")
		return
	if _alive_enemy_count() == 0:
		if room_number == 1 and not _branch_route_selected:
			_show_route_choice()
		else:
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

	var room_background := Sprite2D.new()
	room_background.texture = ROOM_TEXTURE
	room_background.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	room_background.position = Vector2(500.0, 400.0)
	room_background.z_index = -95
	add_child(room_background)

	_border = Line2D.new()
	_border.points = PackedVector2Array([
		Vector2(22.0, 22.0),
		Vector2(978.0, 22.0),
		Vector2(978.0, 778.0),
		Vector2(22.0, 778.0)
	])
	_border.closed = true
	_border.width = 6.0
	_border.z_index = -90
	add_child(_border)

func _create_room_ui() -> void:
	var ui := CanvasLayer.new()
	ui.layer = 5
	add_child(ui)
	_ui_layer = ui

	_room_label = Label.new()
	_room_label.position = Vector2(270.0, 16.0)
	_room_label.size = Vector2(460.0, 38.0)
	_room_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_label.add_theme_font_size_override("font_size", 22)
	ui.add_child(_room_label)

	var controls := Label.new()
	controls.text = "1: LỬA    2: ĐIỆN    E: BÌNH HỒI MÁU    F: KỸ NĂNG KIẾM"
	controls.position = Vector2(20.0, 758.0)
	controls.size = Vector2(620.0, 28.0)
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
	_room_type = _next_room_type
	_next_room_type = RoomType.COMBAT
	_room_contents = Node2D.new()
	_room_contents.name = "RoomContents"
	add_child(_room_contents)
	_update_room_theme()
	_place_player_at_entry()
	if _room_type != RoomType.CAMPFIRE:
		_spawn_environment()
	_spawn_enemies()
	_update_exit()
	match _room_type:
		RoomType.CAMPFIRE:
			_room_label.text = "PHÒNG %d — TRẠI LỬA AN TOÀN" % room_number
		RoomType.ELITE:
			_room_label.text = "PHÒNG %d — ELITE THỬ NGHIỆM" % room_number
		_:
			_room_label.text = "PHÒNG %d — TIÊU DIỆT HẾT QUÁI" % room_number

func _update_room_theme() -> void:
	if _room_type == RoomType.CAMPFIRE:
		_floor.color = Color(0.19, 0.14, 0.10)
		_border.default_color = Color(0.75, 0.46, 0.19)
	else:
		_floor.color = Color(0.11, 0.18, 0.11)
		_border.default_color = Color(0.24, 0.38, 0.19)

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
	if _room_type == RoomType.CAMPFIRE:
		_spawn_campfire()
		if _player.has_method("restore_flasks_at_campfire"):
			_player.call("restore_flasks_at_campfire")
		else:
			push_error("Campfire room requires player.restore_flasks_at_campfire()")
		return
	if _room_type == RoomType.ELITE:
		_spawn_elite_preview()
		return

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

func _spawn_campfire() -> void:
	var stones := Polygon2D.new()
	stones.polygon = PackedVector2Array([
		Vector2(-44.0, 12.0),
		Vector2(-29.0, -6.0),
		Vector2(27.0, -6.0),
		Vector2(44.0, 12.0),
		Vector2(25.0, 25.0),
		Vector2(-27.0, 25.0)
	])
	stones.position = Vector2(500.0, 410.0)
	stones.color = Color(0.22, 0.19, 0.16)
	stones.z_index = 1
	_room_contents.add_child(stones)

	var fire := AnimatedSprite2D.new()
	fire.sprite_frames = CAMPFIRE_FRAMES
	fire.animation = &"burn"
	fire.position = Vector2(500.0, 390.0)
	fire.scale = Vector2.ONE * 1.4
	fire.z_index = 2
	_room_contents.add_child(fire)
	fire.play()

	var label := Label.new()
	label.text = "TRẠI LỬA — ĐÃ HỒI 2 LƯỢT BÌNH"
	label.position = Vector2(360.0, 335.0)
	label.size = Vector2(280.0, 28.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 15)
	label.z_index = 3
	_room_contents.add_child(label)

func _spawn_elite_preview() -> void:
	var elite := ORC_SCENE.instantiate() as Node2D
	if elite == null:
		push_error("Elite route preview requires a Node2D root in orc.tscn")
		return
	elite.name = "EliteRoutePreview"
	elite.position = Vector2(500.0, 400.0)
	elite.scale = Vector2.ONE * 1.25
	_room_contents.add_child(elite)

	var label := Label.new()
	label.text = "ELITE — TẠM DÙNG ORC HIỆN CÓ"
	label.position = Vector2(-110.0, -98.0)
	label.size = Vector2(220.0, 26.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(1.0, 0.78, 0.25))
	elite.add_child(label)

func _show_route_choice() -> void:
	_route_choice_active = true
	_room_label.text = "CHỌN LỘ TRÌNH"
	_exit_label.text = "CHỌN MỘT NHÁNH"

	_route_choice_panel = PanelContainer.new()
	_route_choice_panel.position = Vector2(280.0, 280.0)
	_route_choice_panel.custom_minimum_size = Vector2(440.0, 240.0)
	_ui_layer.add_child(_route_choice_panel)

	var options := VBoxContainer.new()
	_route_choice_panel.add_child(options)

	var heading := Label.new()
	heading.text = "Chọn đường đi"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 24)
	options.add_child(heading)

	var easy_path := Button.new()
	easy_path.text = "Đường dễ — Trại lửa, hồi 2 lượt bình"
	easy_path.custom_minimum_size = Vector2(410.0, 48.0)
	easy_path.pressed.connect(_choose_route.bind(RoomType.CAMPFIRE))
	options.add_child(easy_path)

	var hard_path := Button.new()
	hard_path.text = "Đường khó — Elite thử nghiệm"
	hard_path.custom_minimum_size = Vector2(410.0, 48.0)
	hard_path.pressed.connect(_choose_route.bind(RoomType.ELITE))
	options.add_child(hard_path)

func _choose_route(route: RoomType) -> void:
	if not _route_choice_active:
		return
	if route != RoomType.CAMPFIRE and route != RoomType.ELITE:
		push_error("Route choice must select campfire or elite")
		return
	_route_choice_active = false
	_branch_route_selected = true
	_next_room_type = route
	_room_cleared = true
	if _route_choice_panel != null:
		_route_choice_panel.queue_free()
		_route_choice_panel = null
	call_deferred("_advance_room")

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
