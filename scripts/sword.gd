extends Area2D

@export var base_damage := 20
@export var critical_multiplier := 3.0
@export var tip := Vector2(0, -70.7)
@export var trail_color := Color("ff183b")
@onready var edge: CollisionShape2D = $CollisionShape2D


func strike(enemy: Node2D, direction: Vector2, critical: bool) -> bool:
	var amount := roundi(base_damage * critical_multiplier) if critical else base_damage
	if enemy.has_method("take_blade_hit"):
		return enemy.take_blade_hit(amount, direction)
	# The older jungle scene still exposes the original damage interface.
	enemy.take_damage(amount)
	return true


func on_critical_swing() -> void:
	pass
