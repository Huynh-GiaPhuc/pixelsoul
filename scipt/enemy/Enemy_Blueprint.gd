class_name Enemy
extends CharacterBody2D


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass

#----------------------------------------------#
#  HEADERS
#----------------------------------------------#

func on_hit(collided_area :Area2D) -> void:
	pass

func take_damage(ammount :int) -> void:
	pass
