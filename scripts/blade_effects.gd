extends Node2D

# Store points in world space so strafing leaves a wake instead of moving it.
const TRAIL_TIME := 0.155
const SPARK_TIME := 0.23
var _points := PackedVector2Array()
var _bands: Array[Line2D] = []
var _color: Color
var _tip := Vector2.ZERO
var _spark_origin: Vector2
var _spark_angle: float
var _spark_time := 0.0
var _critical := false


func _ready() -> void:
	top_level = true
	global_transform = Transform2D.IDENTITY
	z_index = 2
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = additive
	var taper := Curve.new()
	taper.add_point(Vector2(0, 0))
	taper.add_point(Vector2(0.7, 0.8))
	taper.add_point(Vector2(1, 1))
	for width in [21.0, 9.0, 3.0]:
		var band := Line2D.new()
		band.width = width
		band.width_curve = taper
		band.gradient = Gradient.new()
		band.joint_mode = Line2D.LINE_JOINT_ROUND
		band.use_parent_material = true
		add_child(band)
		_bands.append(band)


func reset(color: Color) -> void:
	_color = color
	_spark_time = 0.0
	_points.clear()
	for i in _bands.size():
		var tint := color.lightened(0.6) if i == 2 else color
		_bands[i].clear_points()
		_bands[i].gradient.colors = PackedColorArray([
			Color(tint, 0.0), Color(tint, [0.17, 0.68, 1.0][i])])
	queue_redraw()


func advance(delta: float, tip: Vector2) -> void:
	_tip = tip
	_spark_time = maxf(0.0, _spark_time - delta)
	_points.append(tip)
	while _points.size() > ceili(TRAIL_TIME / delta):
		_points.remove_at(0)
	for band in _bands:
		band.points = _points
	queue_redraw()


func impact(point: Vector2, normal: Vector2, critical: bool) -> void:
	_spark_origin = point
	_spark_angle = normal.angle()
	_spark_time = SPARK_TIME
	_critical = critical


func _draw() -> void:
	if _points.is_empty():
		return
	draw_circle(_tip, 6.0, Color(_color, 0.16))
	draw_circle(_tip, 2.0, Color("ffdac4"))
	if _spark_time <= 0.0:
		return
	var fade := _spark_time / SPARK_TIME
	var radius := 65.0 if _critical else 47.0
	var hot := Color("fff4bd", fade)
	var fire := Color(_color.lerp(Color("ffb434"), 0.45), fade)
	var flash := maxf(0.0, fade * 2.0 - 1.0)
	draw_circle(_spark_origin, radius * 0.45 * flash, Color(_color, 0.35 * flash))
	# A short four-point flash and staggered, pixel-sized fragments along the edge.
	for i in 4:
		var ray := Vector2.from_angle(_spark_angle + 0.3 + i * PI / 2.0)
		var length := radius * (0.56 if i % 2 else 0.91) * flash
		draw_line(_spark_origin, _spark_origin + ray * length, hot, 3.0 * flash)
	for i in (14 if _critical else 10):
		var dir := Vector2.from_angle(_spark_angle + i * 2.4)
		var reach := radius * (0.55 + 0.45 * absf(sin(i * 7.0)))
		var pos := _spark_origin + dir * reach * (1.0 - fade * fade)
		pos.y += 16.0 * (1.0 - fade) ** 2
		draw_line(pos.round(), (pos - dir * fade * 11.0).round(), fire if i % 3 else hot, 2.0)
