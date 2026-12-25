extends Node2D

const ENEMY = preload("res://scripts/pride_enemy.gd")
const ARENA = preload("res://scripts/arena_encounter.gd")
const ROOM_ART := "res://asset/environment/campaign_rooms.png"
const ART_CELL := Vector2(500, 400)
const ROOM_NAMES := ["Tiền sảnh", "Phòng xét xử", "Đấu trường gương"]
const TERRAIN_TINTS := ["9e8781", "b78d64", "91a9ba", "9e99ad", "987a94", "8b9474", "b19c78"]
const ENTRY := Vector2(500.0, 664.0)
const EXIT := Vector2(500.0, 232.0)
const SIDE_ENTRY := Vector2(134.0, 649.0)
const SIDE_EXIT := Vector2(878.0, 649.0)
const SIDE_FLOOR := 670.0
const EXIT_REACH := 45.0
const GOLD := Color("#ebc786")
const BONE := Color("#e4dcd0")
const ACTS := [
	["Kiêu Ngạo", "Thánh Đường Gương Vỡ", "Lính Gác Cúi Đầu", "Quan Tòa Của Sự Hèn Mọn", "The Blind Mendicant", "The Radiant Sovereign"],
	["Tham Lam", "Hầm Lò Đúc Tội", "Kẻ Giữ Túi Vàng", "Kẻ Thiêu Hủy Của Cải", "The Almsgiver", "The Gilded Hoarder"],
	["Phẫn Nộ", "Tu Viện Băng Hỏa", "Tu Sĩ Băng Nứt", "Kẻ Hút Máu Lạnh Lùng", "The Glacial Ascetic", "The Berserker Furnace"],
	["Đố Kỵ", "Hành Lang Vô Diện", "Kẻ Vô Danh Nhạt Nhòa", "Người Vẽ Lại Khuôn Mặt", "The Faceless Wretch", "The Doppelganger Usurper"],
	["Sắc Dục", "Vườn Nhung Gai Sắt", "Kẻ Bám Xiềng", "Kẻ Trói Buộc Thân Xác", "The Iron Nun", "The Scarlet Siren"],
	["Phàm Ăn", "Hầm Xương Đói Khát", "Khẩu Phần Xác Khô", "Kẻ Cân Đong Khẩu Phần", "The Fasting Ascetic", "The Abyssal Maw"],
	["Lười Biếng", "Tháp Đồng Hồ Ngừng Nhịp", "Lính Gác Ngủ Gật", "Kẻ Đánh Thức Bằng Tiếng Chuông", "The Clockwork Zealot", "The Lethargic Sovereign"],
]

@onready var _player: CharacterBody2D = $CharacterBody2D

var _room_index := 0
var _act_index := 0
var _room: Node2D
var _background: Sprite2D
var _walls: StaticBody2D
var _terrain: Array[Rect2] = []
var _boss: CharacterBody2D
var _door_open := false
var _won := false
var _room_title: Label
var _objective: Label
var _door_label: Label
var _boss_title: Label
var _boss_health: ProgressBar
var _victory: ColorRect
var _map_title: Label
var _controls: Label
var _view_flash: ColorRect


func _ready() -> void:
	_background = Sprite2D.new()
	_background.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_background.z_index = -10
	_background.position = Vector2(500.0, 400.0)
	add_child(_background)
	$SideCombat.player = _player
	_create_hud()
	_enter_room(0)


func _physics_process(delta: float) -> void:
	if _won:
		return
	if is_instance_valid(_boss):
		_boss_health.value = _boss.get_health_ratio()
	if _room_index == 0:
		if not _door_open and not _room.is_clear(delta):
			return
	else:
		for enemy in _room.get_children():
			if enemy.is_alive():
				return

	var final_room := _room_index == 2
	if final_room and _act_index == ACTS.size() - 1:
		_show_victory()
		return
	var side_view := _room_index == 1
	if not _door_open:
		_door_open = true
		if final_room:
			_boss_title.hide()
			_boss_health.hide()
			_objective.text = "Đã hạ boss · Qua cửa bắc để tới khu kế tiếp"
		elif side_view:
			_objective.text = "Đã hạ elite · Qua cửa phải để về top-down"
		else:
			_objective.text = "Đã dọn phòng · Qua cửa bắc để đổi góc nhìn"
		_door_label.text = "CỬA MỞ"
		_door_label.show()
		_door_label.modulate = GOLD
		queue_redraw()
	var gate := SIDE_EXIT if side_view else EXIT
	if _player.position.distance_to(gate) <= EXIT_REACH and not _player.is_stunned():
		if final_room:
			_act_index += 1
			_enter_room(0)
		else:
			_enter_room(_room_index + 1)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R:
		get_viewport().set_input_as_handled()
		get_tree().reload_current_scene()


func _draw() -> void:
	_draw_terrain()
	if _room_index == 2 and not _door_open:
		return
	var gate := SIDE_EXIT if _room_index == 1 else EXIT
	var tint := GOLD if _door_open else Color("#945055")
	draw_arc(gate, 31.0, 0.0, TAU, 44, tint, 2.0, true)
	var direction := Vector2.RIGHT if _room_index == 1 else Vector2.UP
	draw_line(gate - direction * 10.0, gate + direction * 10.0, tint, 2.0, true)
	draw_line(gate + direction * 10.0, gate + direction.orthogonal() * 7.0, tint, 2.0, true)
	draw_line(gate + direction * 10.0, gate - direction.orthogonal() * 7.0, tint, 2.0, true)


func _enter_room(index: int) -> void:
	if is_instance_valid(_room):
		_room.queue_free()
	_room_index = index
	_door_open = false
	_room = ARENA.new() if index == 0 else Node2D.new()
	_room.name = "Encounter%d" % (index + 1)
	add_child(_room)
	var side_view := index == 1
	var switched: bool = _player.side_view != side_view
	_create_walls(side_view)
	_player.set_side_view(side_view)
	_player.enter_room(SIDE_ENTRY if side_view else ENTRY, false)
	_set_room_art(side_view)
	_map_title.text = String(ACTS[_act_index][1]).to_upper()
	_room_title.text = "%s · %s · Khu %d/%d" % [
		ROOM_NAMES[index], "2D" if side_view else "TOP-DOWN", _act_index + 1, ACTS.size()]
	_controls.text = (
		"A/D  Đi ngang    •    W  Nhảy    •    Nhấn chuột trái  Liên kích    •    Shift  Lướt    •    R  Chơi lại"
		if side_view else
		"WASD  Di chuyển    •    Rê chuột  Kiếm tự đánh khi chạm    •    Shift  Lướt/Chạy    •    R  Chơi lại"
	)
	_door_label.position = Vector2(803, 585) if side_view else Vector2(425, 151)
	_door_label.visible = index < 2
	_door_label.text = "CỬA KHÓA"
	_door_label.modulate = Color("#e8aeaa")
	_boss_title.hide()
	_boss_health.hide()
	_boss = null
	if switched:
		_view_flash.color.a = 0.83
		create_tween().tween_property(_view_flash, "color:a", 0.0, 0.38)
	queue_redraw()

	match index:
		0:
			_room.objective_changed.connect(_objective.set_text)
			_room.start(_act_index, _player)
		1:
			_objective.text = "Đánh bại %s" % ACTS[_act_index][3]
			_spawn(ENEMY.Kind.ELITE, Vector2(604.0, SIDE_ENTRY.y))
			if _act_index != 2:
				_spawn(ENEMY.Kind.GUARD, Vector2(488.0, SIDE_ENTRY.y), [0, 2, 0, 1, 0, 2, 1][_act_index])
		2:
			_objective.text = "Đánh bại cả hai pha của %s" % ACTS[_act_index][0]
			_boss = _spawn(ENEMY.Kind.MENDICANT, Vector2(500.0, 255.0))
			_boss.phase_changed.connect(_update_boss_title)
			_update_boss_title()
			_boss_title.show()
			_boss_health.show()


func _spawn(kind: int, at: Vector2, mob_variant: int = 0) -> CharacterBody2D:
	var enemy := ENEMY.new()
	enemy.kind = kind
	enemy.theme_index = _act_index
	enemy.mob_variant = mob_variant
	enemy.display_names.assign(ACTS[_act_index].slice(2))
	enemy.side_view = _room_index == 1
	enemy.position = at
	_room.add_child(enemy)
	return enemy


func _set_room_art(side_view: bool) -> void:
	var tile := _act_index * ROOM_NAMES.size() + _room_index
	var atlas := AtlasTexture.new()
	atlas.atlas = load(ROOM_ART) as Texture2D
	atlas.region = Rect2(Vector2(tile % 5, floori(tile / 5.0)) * ART_CELL, ART_CELL)
	atlas.filter_clip = true
	_background.texture = atlas
	_background.scale = Vector2(1000, 800) / _background.texture.get_size()
	_background.modulate = Color("#dedcdb") if side_view else Color("#eeeae6")


func _create_walls(side_view: bool) -> void:
	if is_instance_valid(_walls):
		_walls.queue_free()
	_walls = StaticBody2D.new()
	_walls.collision_mask = 0
	add_child(_walls)
	var rectangles: Array[Rect2] = [
		Rect2(0, 0, 1000, 192),
		Rect2(0, 735, 1000, 65),
		Rect2(0, 192, 83, 543),
		Rect2(917, 192, 83, 543),
	]
	if side_view:
		rectangles = [Rect2(0, SIDE_FLOOR, 1000, 130), Rect2(0, 0, 67, 800), Rect2(933, 0, 67, 800)]
	for bounds in rectangles:
		_add_terrain_collision(bounds, false)
	var offset := float(_act_index % 3) * 25.0
	if side_view:
		_terrain = [
			Rect2(260.0 + offset, 576.0, 152.0, 19.0),
			Rect2(408.0 + offset, 502.0, 140.0, 19.0),
			Rect2(617.0 - offset, 576.0, 143.0, 19.0),
		]
	elif _room_index == 0:
		_terrain = [
			Rect2(263.0 + offset, 399.0, 78.0, 57.0),
			Rect2(661.0 - offset, 454.0, 77.0, 57.0),
		]
	else:
		_terrain = [
			Rect2(292.0 + offset, 485.0, 65.0, 55.0),
			Rect2(649.0 - offset, 378.0, 68.0, 55.0),
		]
	for bounds in _terrain:
		_add_terrain_collision(bounds, side_view)


func _add_terrain_collision(bounds: Rect2, one_way: bool) -> void:
	var shape := RectangleShape2D.new()
	shape.size = bounds.size
	var wall := CollisionShape2D.new()
	wall.position = bounds.get_center()
	wall.shape = shape
	wall.one_way_collision = one_way
	_walls.add_child(wall)


func _draw_terrain() -> void:
	var stone := Color("#" + TERRAIN_TINTS[_act_index])
	for bounds in _terrain:
		var p := bounds.position
		var s := bounds.size
		if _room_index == 1:
			draw_rect(Rect2(p + Vector2(2, 5), s), Color(0.06, 0.05, 0.06, 0.64))
			draw_rect(bounds, stone.darkened(0.48))
			draw_rect(Rect2(p, Vector2(s.x, 5)), stone.lightened(0.16))
			for x in range(22, int(s.x), 23):
				draw_line(p + Vector2(x, 8), p + Vector2(x - 5, 17), stone.darkened(0.68), 2.0)
		else:
			draw_rect(Rect2(p + Vector2(7, 8), s), Color(0.05, 0.04, 0.05, 0.63))
			draw_rect(bounds, stone.darkened(0.57))
			draw_rect(Rect2(p + Vector2(4, 2), s - Vector2(8, 15)), stone.darkened(0.21))
			draw_rect(Rect2(p + Vector2(7, 6), s - Vector2(14, 27)), stone.darkened(0.34))
			draw_line(p + Vector2(7, 5), p + Vector2(s.x - 7, 5), stone.lightened(0.11), 3.0)
			draw_line(p + Vector2(s.x * 0.40, 7), p + Vector2(s.x * 0.53, s.y - 16), stone.darkened(0.55), 2.0)


func _update_boss_title() -> void:
	var phase := 1 if _boss.kind == ENEMY.Kind.MENDICANT else 2
	_boss_title.text = "%s   ·   Pha %d/2" % [_boss.get_title(), phase]
	_boss_health.value = _boss.get_health_ratio()


func _show_victory() -> void:
	_won = true
	_boss_title.hide()
	_boss_health.hide()
	_room_title.text = "Đã đánh bại bảy Tội Lỗi"
	_objective.text = "Đã hoàn thành cả bảy khu"
	_victory.show()


func _create_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 8
	add_child(layer)

	var heading := ColorRect.new()
	heading.color = Color(0.07, 0.05, 0.06, 0.91)
	heading.position = Vector2(270.0, 10.0)
	heading.size = Vector2(460.0, 104.0)
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(heading)
	_map_title = _label(heading, "", Rect2(0, 4, 460, 33), 23, GOLD)
	_room_title = _label(heading, "", Rect2(0, 36, 460, 25), 17, BONE)
	_objective = _label(heading, "", Rect2(0, 64, 460, 29), 15, BONE)
	_door_label = _label(layer, "", Rect2(425, 151, 150, 25), 13, GOLD)
	_controls = _label(layer, "", Rect2(110, 757, 780, 29), 15, BONE)

	_boss_title = _label(layer, "", Rect2(240, 685, 520, 28), 21, GOLD)
	_boss_health = ProgressBar.new()
	_boss_health.position = Vector2(270.0, 721.0)
	_boss_health.size = Vector2(460.0, 12.0)
	_boss_health.max_value = 1.0
	_boss_health.step = 0.0
	_boss_health.show_percentage = false
	_boss_health.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_health.add_theme_stylebox_override("fill", _bar_style(GOLD))
	_boss_health.add_theme_stylebox_override("background", _bar_style(Color("#3b2229")))
	layer.add_child(_boss_health)

	_victory = ColorRect.new()
	_victory.color = Color(0.06, 0.04, 0.06, 0.93)
	_victory.position = Vector2(244.0, 301.0)
	_victory.size = Vector2(512.0, 182.0)
	_victory.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_victory)
	_label(_victory, "ĐÃ HẠ BẢY TỘI LỖI", Rect2(0, 26, 512, 48), 32, GOLD)
	_label(_victory, "Bạn đã vượt qua cả bảy khu.", Rect2(0, 79, 512, 34), 19, BONE)
	_label(_victory, "R   Chơi lại", Rect2(0, 123, 512, 29), 16, BONE)
	_victory.hide()
	_view_flash = ColorRect.new()
	_view_flash.color = Color(0.14, 0.08, 0.03, 0.0)
	_view_flash.size = Vector2(1000, 800)
	_view_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_view_flash)


func _label(parent: Node, message: String, bounds: Rect2, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = message
	label.position = bounds.position
	label.size = bounds.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_y", 2)
	parent.add_child(label)
	return label


func _bar_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	return style
