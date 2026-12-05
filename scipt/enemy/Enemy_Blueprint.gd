class_name Enemy
extends CharacterBody2D

@export var stats: CharacterStats = CharacterStats.new()

var action_test: Action = Action.new()
var player: Node2D

var hitbox_direction_test = 0.0
var is_change: bool = false

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	player = get_tree().get_first_node_in_group("player")
	
	var exe:Follow_exe = Follow_exe.new(player,self,500,"Follow1",-1.0,200,true)
	var pack:PackedScene = load("uid://bnyh3siqnw50x")
	var exe2:Attack_exe = Attack_exe.new(
	pack,
	self,player,2.0,10)
	var exe3:Wait_exe = Wait_exe.new("Wait",3.0)
	
	action_test.execute_finished.connect(
		func(args:String):
			print("FINISHED SIGNAL RECEIVED")
			action_test.reset()
			action_test.start()
			print("RESTARTED: ", action_test.state)
			)
	
	action_test.add_executable(exe)
	action_test.add_executable(exe2)
	action_test.add_executable(exe3)
	action_test.start()
	
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _physics_process(delta: float) -> void:
	action_test.update(delta)
	


#----------------------------------------------#
#  HEADERS
#----------------------------------------------#


func on_hit(collided_area :Area2D) -> void:
	pass

func take_damage(ammount :int) -> void:
	pass
