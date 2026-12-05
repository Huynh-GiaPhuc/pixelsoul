class_name CharacterStats
extends Resource

@export var character_name: String = "Unknown"

@export_group("Combat")
@export var max_health: float = 100.0
@export var damage: float = 10.0
@export var defense: float = 5.0

@export_group("Movement")
@export var movement_speed: float = 200.0
