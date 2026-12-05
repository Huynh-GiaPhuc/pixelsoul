class_name Move_exe
extends TimedExecutable


var body: CharacterBody2D
var target_position: Vector2
var speed: float 
var tolerance: float = 2.0


func _init(
	p_target_position: Vector2 ,
	p_body: CharacterBody2D = null,
	p_speed: float = 300.0,
	p_name: String = "TimedExecutable", 
	p_duration: float = NOT_TIMED
) -> void:
	target_position = p_target_position
	body = p_body
	speed = p_speed
	super._init(p_name,p_duration)


func _update(delta: float) -> void:
	if not is_instance_valid(body):
		interrupt()
		return
	
	var distance := target_position - body.global_position
	
	if distance.length() <= tolerance:
		body.velocity = Vector2.ZERO
		body.global_position = target_position
		finish()
		return
	
	body.velocity = distance.normalized() * speed
	body.move_and_slide()
	
	if body.get_slide_collision_count() > 0:
		body.velocity = Vector2.ZERO
		interrupt()
