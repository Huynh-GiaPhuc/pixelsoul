class_name Action
extends TimedExecutable

var executables: Array[Executable] = []
var current_index: int = 0


#utility
var is_Interuptable: bool = true

func _init(p_name: String = "Action") -> void:
	super(p_name)


# Add executable to the sequence
func add_executable(executable: Executable) -> void:
	executables.append(executable)


# Start the sequence
func start() -> void:
	super.start()
	
	if executables.is_empty():
		finish()
		return
	
	_start()
	
	current_index = 0
	executables[current_index].start()


# Update current executable
func update(delta: float) -> void:
	if state != State.RUNNING:
		return
	
	var current = executables[current_index]
	
	current.update(delta)
	
	if current.state == State.FINISHED:
		current_index += 1
		
		if current_index >= executables.size():
			finish()
		else:
			executables[current_index].start()

	elif current.state == State.INTERRUPTED:
		interrupt()
	
	#REPEAT TIMED EXE
	if state != State.RUNNING:
		return

	elapsed += delta * clockspeed_multiplier
	
	_update(delta * clockspeed_multiplier)
	
	if is_TimeBased and elapsed >= duration:
		finish()


func interrupt() -> void:
	if not is_Interuptable or state != State.RUNNING:
		return
	
	if current_index < executables.size():
		executables[current_index].interrupt()
	
	state = State.INTERRUPTED
	_on_interrupted()


# Forward animation requests
func _ready_connections() -> void:
	for executable in executables:
		executable.animation_requested.connect(
			func(animation_name):
				request_animation(animation_name)
		)

		executable.animation_progress_changed.connect(
			func(progress):
				update_animation_progress(progress)
		)
		
func reset() -> void:
	if(state == State.RUNNING):
		interrupt()
	
	_on_reset()
	
	for executable in executables:
		executable.reset()
	
	state = State.IDLE
