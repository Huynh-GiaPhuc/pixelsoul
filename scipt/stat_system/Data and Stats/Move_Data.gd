class_name MoveData
extends Resource

@export_group("StringData")
@export var move_name: StringName = &"Move"

@export_group("Data")
@export var speed_multiplier: float = 1.0
@export var static_speed:float = 1.0

@export_group("Animation")
@export var animation: StringName = &"move"
