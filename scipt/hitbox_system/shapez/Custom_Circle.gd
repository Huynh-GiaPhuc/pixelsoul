
class_name Custom_Circle
extends Area2D

@export var radius: float = 64.0
@export_range(1, 360) var angle_degrees: float = 90.0
@export var segments: int = 32
@export var color: Color = Color("#FF0000")


@onready var collision_polygon: CollisionPolygon2D = $CollisionPolygon2D

var transparency:float = 1.0
var points: PackedVector2Array = PackedVector2Array()

func _init(
	p_radius: float = 64.0,
	p_angle_degrees: float = 90.0,
	p_segments: int = 32,
	p_color: Color = Color("#FF0000")
) -> void:
	radius = p_radius
	angle_degrees = p_angle_degrees
	segments = p_segments
	color = p_color

func _ready() -> void:
	set_direction_vector(Vector2.RIGHT)


func set_direction_vector(direction: Vector2) -> void:
	points.clear()

	var half_angle = deg_to_rad(angle_degrees / 2.0)
	var center_angle = direction.angle()

	# Start at the center
	points.append(Vector2.ZERO)

	# Generate the circular arc
	for i in range(segments + 1):
		var t = float(i) / segments
		var angle = center_angle - half_angle + t * half_angle * 2.0

		var point = Vector2(
			cos(angle),
			sin(angle)
		) * radius

		points.append(point)

	collision_polygon.polygon = points
	queue_redraw()
	

func set_direction_degree(direction_degree: float) -> void:
	var direction_vector = Vector2(cos(direction_degree),sin(direction_degree))
	set_direction_vector(direction_vector)

func _draw() -> void:
	print(points[0])
	if points.is_empty():
		return

	draw_colored_polygon(
		points,
		Color(color, transparency * 0.5)
	)
	
	points.append(points[0])

	draw_polyline(
		points,
		Color(color, transparency),
		2.0,
		true
	)

static func Create(
	scene: PackedScene,
	p_radius: float = 64.0,
	p_angle: float = 90.0,
	p_segments: int = 32,
	p_color: Color = Color.RED
) -> Custom_Circle:
	var circle := scene.instantiate() as Custom_Circle
	
	if circle == null:
		return null
	
	circle.radius = p_radius
	circle.angle_degrees = p_angle
	circle.segments = p_segments
	circle.color = p_color
	
	return circle
