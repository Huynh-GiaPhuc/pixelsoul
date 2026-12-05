class_name Follow_exe
extends TimedExecutable

var body: CharacterBody2D
var target: Node2D
var speed: float 
var tolerance: float = 2.0
var finish_on_stop: bool = false


func _init(
	p_target: Node2D,
	p_body: CharacterBody2D = null,
	p_speed: float = 300.0,
	p_name: String = "Follow", 
	p_duration: float = NOT_TIMED,
	p_tolerance: float = 2.0,
	p_finish_on_stop = false
) -> void:
	target = p_target
	body = p_body
	speed = p_speed
	tolerance = p_tolerance
	finish_on_stop = p_finish_on_stop
	super._init(p_name,p_duration)


func _update(delta: float) -> void:
	if not is_instance_valid(body):
		interrupt()
		return
	
	var distance := target.global_position - body.global_position
	
	if distance.length() <= tolerance:
		body.velocity = Vector2.ZERO
		if finish_on_stop :
			finish()
		return
	
	body.velocity = distance.normalized() * speed
	body.move_and_slide()
	
	#if body.get_slide_collision_count() > 0:
		#body.velocity = Vector2.ZERO
		#interrupt()
