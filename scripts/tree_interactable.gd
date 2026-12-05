extends Area2D

@onready var visual: Node2D = $Visual
@onready var flames: AnimatedSprite2D = $Visual/Flames
@onready var interaction_shape: CollisionShape2D = $InteractionShape
@onready var upright_shape: CollisionShape2D = $Obstacle/UprightShape
@onready var fallen_shape: CollisionShape2D = $Obstacle/FallenShape

var _is_fallen: bool = false
var _burn_remaining: float = 0.0

func _physics_process(delta: float) -> void:
	if _burn_remaining <= 0.0:
		return
	_burn_remaining = maxf(_burn_remaining - delta, 0.0)
	if _burn_remaining == 0.0:
		flames.stop()
		flames.visible = false
		visual.modulate = Color(0.42, 0.35, 0.27)
		_fall()

func take_damage(amount: int) -> void:
	if amount > 0 and not _is_fallen:
		_fall()

func ignite(duration: float = 3.0) -> void:
	_burn_remaining = maxf(_burn_remaining, duration)
	flames.visible = true
	if not flames.is_playing():
		flames.play("burn")

func _fall() -> void:
	if _is_fallen:
		return
	_is_fallen = true
	var fall_direction := 1.0
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty() and players[0] is Node2D:
		fall_direction = signf(global_position.x - (players[0] as Node2D).global_position.x)
		if fall_direction == 0.0:
			fall_direction = 1.0
	visual.rotation = fall_direction * PI * 0.5
	interaction_shape.set_deferred("disabled", true)
	collision_layer = 0
	upright_shape.set_deferred("disabled", true)
	fallen_shape.set_deferred("disabled", false)
