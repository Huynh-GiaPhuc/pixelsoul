extends Area2D

@onready var sprite: AnimatedSprite2D = $Visual/Sprite

var _electric_remaining: float = 0.0
var _shock_cooldown: float = 0.0

func _ready() -> void:
	sprite.play("idle")

func _physics_process(delta: float) -> void:
	if _electric_remaining <= 0.0:
		if sprite.animation != "idle":
			sprite.play("idle")
		return
	_electric_remaining = maxf(_electric_remaining - delta, 0.0)
	_shock_cooldown -= delta
	if sprite.animation != "electric":
		sprite.play("electric")
	if _shock_cooldown <= 0.0:
		_shock_overlapping_enemies()
		_shock_cooldown = 0.45

func electrify(duration: float = 2.2) -> void:
	_electric_remaining = maxf(_electric_remaining, duration)
	_shock_cooldown = 0.0
	sprite.play("electric")

func _shock_overlapping_enemies() -> void:
	for body in get_overlapping_bodies():
		if not body.is_in_group("enemy") or not body.has_method("take_damage"):
			continue
		body.take_damage(8)
		if body.has_method("apply_stun"):
			body.call("apply_stun", 0.3)
