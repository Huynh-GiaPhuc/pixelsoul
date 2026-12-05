class_name Executable
extends RefCounted

#region Signals

signal execute_started(execute_name: String)
signal execute_finished(execute_name: String)
signal execute_interrupted(execute_name: String)

signal animation_requested(animation_name: StringName)
signal animation_progress_changed(progress: float)

#endregion

enum State {
	IDLE,
	RUNNING,
	FINISHED,
	INTERRUPTED
}

#region Variables

var execute_name: String
var state := State.IDLE


#endregion


func _init(p_name: String = "Executable") -> void:
	execute_name = p_name

#PUBLIC section , chi doi khi tao mot loai executable moi
#region public

#progress handling
func start() -> void:
	if state != State.IDLE:
		return
	
	_start()
	
	state = State.RUNNING
	execute_started.emit(execute_name)


func update(delta: float) -> void:
	#IMPORTANT LINE,REMEMBER TO ADD
	if state != State.RUNNING:
		return
	
	_update(delta)


func finish() -> void:
	if state != State.RUNNING:
		return

	state = State.FINISHED
	_on_finished()
	
	#DEBUG_TEMP
	print("Execution " + execute_name + " finished")
	
	execute_finished.emit(execute_name)

func interrupt() -> void:
	if state != State.RUNNING:
		return

	state = State.INTERRUPTED
	_on_interrupted()
	
	#DEBUG_TEMP
	print("Execution " + execute_name + " interupted")
	execute_interrupted.emit(execute_name)

func reset() -> void:
	if(state == State.RUNNING):
		interrupt()
	_on_reset()
	state = State.IDLE

#animation handling
func request_animation(animation_name: StringName) -> void:
	animation_requested.emit(animation_name)


func update_animation_progress(progress: float) -> void:
	animation_progress_changed.emit(progress)

#endregion

#PRIVATE section ,code here when inherit
#region private
func _on_finished() -> void:
	pass

func _on_interrupted() -> void:
	pass

func _on_reset() -> void:
	pass

func _update(_delta: float) -> void:
	pass

func _start() -> void:
	pass


#endregion
