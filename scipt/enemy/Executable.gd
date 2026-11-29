class_name Executable
extends RefCounted

signal execute_started(execute_name: String)
signal execute_finished(execute_name: String)
signal execute_interrupted(execute_name: String)

enum State {
	IDLE,
	RUNNING,
	FINISHED,
	INTERRUPTED
}

var execute_name: String
var state := State.IDLE


func _init(p_name: String = "Executable") -> void:
	execute_name = p_name


func start() -> void:
	if state != State.IDLE:
		return

	state = State.RUNNING
	execute_started.emit(execute_name)


func update(_delta: float) -> void:
	pass


func finish() -> void:
	if state != State.RUNNING:
		return

	state = State.FINISHED
	_on_finished()
	execute_finished.emit(execute_name)


func interrupt() -> void:
	if state != State.RUNNING:
		return

	state = State.INTERRUPTED
	_on_interrupted()
	execute_interrupted.emit(execute_name)


func _on_finished() -> void:
	pass


func _on_interrupted() -> void:
	pass
