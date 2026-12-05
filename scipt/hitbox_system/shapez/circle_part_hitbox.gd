
class_name Custom_Circle
extends Area2D

@export var radius: float = 64.0
@export_range(1, 360) var angle_degrees: float = 90.0
@export var segments: int = 16
@export var color: Color = Color.RED


@onready var collision_polygon: CollisionPolygon2D = $CollisionPolygon2D


func _ready() -> void:
	set_direction_vector(Vector2.RIGHT)


func set_direction_vector(direction: Vector2) -> void:
	var points = PackedVector2Array()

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
	

func set_direction_degree(direction_degree: float) -> void:
	var direction_vector = Vector2(cos(direction_degree),sin(direction_degree))
	set_direction_vector(direction_vector)
