extends RefCounted

# Draws all tells on the actor canvas. Geometry and combat timing stay in the caller.
const INK := Color("#18151e")
const WARM := Color("#fff1c4")


static func lane(canvas: CanvasItem, at: Vector2, direction: Vector2, reach: float,
	width: float, tint: Color, progress: float, impact: float) -> void:
	canvas.draw_set_transform(at, direction.angle())
	var end := Vector2(reach, 0)
	# Soft bands mark the whole threat. The bright moving strokes show direction and timing.
	canvas.draw_line(Vector2.ZERO, end, Color(INK, 0.55), width * 2.0, true)
	canvas.draw_line(Vector2.ZERO, end, Color(tint, 0.25 + progress * 0.20), width * 2.0, true)
	if impact > 0:
		canvas.draw_line(Vector2.ZERO, end, Color(tint, 0.38 * impact), width * 2.0, true)
		canvas.draw_line(Vector2.ZERO, end, Color(WARM, 0.9 * impact), maxf(4.0, width * 0.7), true)
		for index in range(1, 6):
			var point := Vector2(reach * index / 6.0, sin(float(index) * 7.1) * width * 0.63)
			_spark(canvas, point, 4.0 + impact * 5.0, Color(WARM, impact))
	else:
		for index in range(1, 4):
			var point := Vector2(reach * float(index) / 4.0, 0)
			var wings := minf(width * 0.72, 14.0)
			var intensity := 0.78 + 0.22 * sin(PI * clampf(progress * 1.4 - index * 0.14, 0.0, 1.0))
			var mark := PackedVector2Array([point + Vector2(-10, -wings), point, point + Vector2(-10, wings)])
			canvas.draw_polyline(mark, Color(INK, 0.9), 5.0, true)
			canvas.draw_polyline(mark, Color(tint.lightened(0.40), intensity), 2.5, true)
		var tip := Vector2(reach * progress, 0)
		canvas.draw_line(tip - Vector2(17.0, 0), tip + Vector2(8, 0), Color(WARM, 0.45 + progress * 0.5), 3.0, true)
	canvas.draw_set_transform(Vector2.ZERO)


static func burst(canvas: CanvasItem, at: Vector2, radius: float, tint: Color,
	progress: float, impact: float, center_mark: bool) -> void:
	canvas.draw_circle(at, radius, Color(INK, 0.24))
	canvas.draw_circle(at, radius, Color(tint, 0.09 + progress * 0.12))
	if impact > 0:
		var wave := lerpf(radius * 0.48, radius, 1.0 - impact)
		canvas.draw_arc(at, wave, 0, TAU, 40, Color(tint, impact), 7.0, true)
		canvas.draw_arc(at, wave, 0, TAU, 40, Color(WARM, impact), 2.0, true)
		for index in range(8):
			var pos := at + Vector2.from_angle(TAU * float(index) / 8.0) * wave
			_spark(canvas, pos, 5.0, Color(tint, impact))
		return
	_arc_segments(canvas, at, radius, tint, progress)
	var inner := lerpf(radius * 0.81, radius * 0.27, progress)
	canvas.draw_arc(at, inner, 0, TAU, 34, Color(tint.lightened(0.14), 0.24 + progress * 0.48), 2.0, true)
	if center_mark:
		_spark(canvas, at, 7.0 + progress * 3.0, Color(WARM, 0.6 + progress * 0.4))


static func pool(canvas: CanvasItem, at: Vector2, radius: float, tint: Color, remaining: float) -> void:
	var strength := clampf(remaining * 2.0, 0.0, 1.0)
	canvas.draw_circle(at, radius, Color(INK, 0.43 * strength))
	canvas.draw_circle(at, radius, Color(tint, 0.27 * strength))
	for index in range(7):
		var angle := float(index) * 2.4
		var point := at + Vector2.from_angle(angle) * radius * (0.35 + 0.47 * float(index % 3) / 2.0)
		var bubble := 3.0 + absf(sin(remaining * 9.0 + angle)) * 5.0
		canvas.draw_arc(point, bubble, -PI, 0, 8, Color(tint.lightened(0.24), strength), 1.5, true)
	canvas.draw_arc(at, radius, 0, TAU, 32, Color(tint, 0.60 * strength), 2.0, true)


static func travel(canvas: CanvasItem, at: Vector2, destination: Vector2,
	tint: Color, progress: float, impact: float) -> void:
	for i in range(1, 5):
		var p := at.lerp(destination, float(i) / 5.0)
		_spark(canvas, p, 3.0 + float(i) * 0.6, Color(tint, 0.3 + progress * 0.55))
	burst(canvas, destination, 21.0, tint, progress, impact, true)


static func aura(canvas: CanvasItem, at: Vector2, radius: float, tint: Color,
	progress: float) -> void:
	_arc_segments(canvas, at, radius, tint, progress)
	for index in range(4):
		_spark(canvas, at + Vector2.from_angle(PI * 0.25 + index * PI * 0.5) * radius, 4.0, tint)


static func _arc_segments(canvas: CanvasItem, at: Vector2, radius: float, tint: Color, progress: float) -> void:
	for index in range(4):
		var angle := index * PI * 0.5 + PI * 0.05
		canvas.draw_arc(at, radius, angle, angle + PI * 0.40, 10, Color(INK, 0.88), 6.0, true)
		canvas.draw_arc(at, radius, angle, angle + PI * 0.40, 10,
			Color(tint.lightened(progress * 0.35), 0.82 + 0.18 * progress), 2.5, true)


static func _spark(canvas: CanvasItem, at: Vector2, size: float, tint: Color) -> void:
	canvas.draw_line(at - Vector2(size, 0), at + Vector2(size, 0), tint, 1.8, true)
	canvas.draw_line(at - Vector2(0, size), at + Vector2(0, size), tint, 1.8, true)
