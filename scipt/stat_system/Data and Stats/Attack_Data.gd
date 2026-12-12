class_name AttackData
extends Resource

@export_group("StringData")
@export var attack_name: StringName = &"Attack"

@export_group("Data")
@export var damage_multiplier: float = 1.0
@export var static_damage:float = 1.0
@export var Attack_type: String = &""

@export var duration: float = 0.5
@export var hitbox_scene: PackedScene
@export var hitbox_offset: float = 1.0

@export_group("Animation")
@export var animation: StringName = &""
