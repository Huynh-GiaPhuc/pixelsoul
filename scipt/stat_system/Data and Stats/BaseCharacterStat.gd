class_name BaseCharacterStats
extends Resource

@export_group("StringData")
@export var character_name: String = "Unknown"

@export_group("Combat")
@export var max_health: float = 100.0
@export var damage: float = 10.0
@export var defense: float = 5.0

@export var crit_chance: float = 0.0
@export var crit_mult: float = 2.0

@export_group("Movement")
@export var movement_speed: float = 200.0
@export var weight: float = 1.0
