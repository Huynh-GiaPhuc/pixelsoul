class_name FloatingText
extends Node2D

@onready var label: Label = $Label

@export var float_distance: float = 40.0
@export var duration: float = 0.7

func display(
	text: String,
	color: Color = Color.WHITE
) -> void:
	label.text = text
	label.modulate = color

	var tween = create_tween()

	tween.set_parallel(true)

	tween.tween_property(
		self,
		"position:y",
		position.y - float_distance,
		duration
	)

	tween.tween_property(
		label,
		"modulate:a",
		0.0,
		duration
	)

	tween.chain().tween_callback(queue_free)
