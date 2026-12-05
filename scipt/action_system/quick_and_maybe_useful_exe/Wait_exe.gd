class_name Wait_exe
extends TimedExecutable

func _init(
p_name: String = "Ưait", 
p_duration: float = 1.0
) -> void:
	super(p_name)
	if(p_duration < 0.0):
		p_duration = 0.0
	duration = p_duration
