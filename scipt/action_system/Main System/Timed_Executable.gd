class_name TimedExecutable
extends Executable

const NOT_TIMED: float = -1.0

var duration: float = NOT_TIMED
var elapsed: float = 0.0
var clockspeed_multiplier: float = 1.0

var is_TimeBased: bool:
	get:
		return duration > 0.0

var progress: float:
	get:
		if is_TimeBased:
			return clampf(elapsed / duration, 0.0, 1.0)
		elif state != State.FINISHED:
			return 0
		else:
			return 1


func _init(
p_name: String = "TimedExecutable", 
p_duration: float = NOT_TIMED
) -> void:
	super(p_name)
	duration = p_duration

#PUBLIC section ,chi doi khi tao mot loai executable moi
func update(delta: float) -> void:
	if state != State.RUNNING:
		return

	elapsed += delta * clockspeed_multiplier
	
	_update(delta * clockspeed_multiplier)
	
	if is_TimeBased and elapsed >= duration:
		finish()

func reset() -> void:
	if(state == State.RUNNING):
		interrupt()
	_on_reset()
	state = State.IDLE
	elapsed = 0.0
