class_name ChargeData
extends Resource

@export_group("StringData")
@export var charge_name: String = "Unknown"

@export_group("Data")
@export var duration: float = 1.0
@export var charge_indicator_scene: PackedScene
@export var indicator_offset: float = 1.0

@export_group("Animation")
@export var animation: StringName = &"charge"
