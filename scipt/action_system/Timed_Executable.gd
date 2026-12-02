class_name TimedExecutable
extends Executable

var duration: float = 1.0
var elapsed: float = 0.0
var speed_multiplier: float = 1.0

var progress: float:
	get:
		return clampf(elapsed / duration, 0.0, 1.0)


func _init(p_name: String = "TimedExecutable", p_duration: float = 1.0) -> void:
	super(p_name)
	duration = p_duration

#PUBLIC section ,chi doi khi tao mot loai executable moi
func update(delta: float) -> void:
	if state != State.RUNNING:
		return

	elapsed += delta * speed_multiplier
	
	_update(delta * speed_multiplier)
	
	if elapsed >= duration:
		finish()
