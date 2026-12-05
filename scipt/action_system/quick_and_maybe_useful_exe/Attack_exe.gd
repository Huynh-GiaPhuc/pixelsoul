
class_name Attack_exe
extends TimedExecutable

var body: Node2D
var target: Node2D

var hitbox_scene: PackedScene
var hitbox: Custom_Circle

var attack_direction: Vector2 = Vector2.RIGHT
var attack_damage: int = 10

var hitbox_parent: Node


func _init(
	p_hitbox_scene: PackedScene,
	p_body: Node2D = null,
	p_target: Node2D = null,
	p_duration: float = 1.0,
	p_damage: int = 10
) -> void:
	super._init("Attack", p_duration)
	target = p_target
	body = p_body
	hitbox_scene = p_hitbox_scene
	attack_damage = p_damage


func _start() -> void:
	if hitbox_scene == null:
		finish()
		return

	hitbox = hitbox_scene.instantiate() as Custom_Circle

	if hitbox == null:
		finish()
		return
	
	hitbox_parent = body.get_tree().current_scene
	hitbox_parent.add_child(hitbox)
	
	if(body and target):
		attack_direction = body.global_position.direction_to(target.global_position)
	
	if body:
		hitbox.global_position = body.global_position
		+ attack_direction.normalized() * 10
	
	
	#FOR TESTING DELETE WHEN DONE
	hitbox.radius = 400
	hitbox.angle_degrees = 210
	
	hitbox.set_direction_vector(attack_direction)

	hitbox.monitoring = true


func _update(delta: float) -> void:
	if not is_instance_valid(hitbox):
		return

	# Follow the attacker
	hitbox.global_position = body.global_position


func _on_finished() -> void:
	remove_hitbox()


func _on_interrupted() -> void:
	remove_hitbox()


func remove_hitbox() -> void:
	if is_instance_valid(hitbox):
		hitbox.queue_free()

	hitbox = null
