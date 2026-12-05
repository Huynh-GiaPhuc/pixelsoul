class_name Enemy
extends CharacterBody2D

var exe_test: Follow_exe
var player: Node2D

var hitbox_direction_test = 0.0
var is_change: bool = false

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	player = get_tree().get_first_node_in_group("player")
	exe_test = Follow_exe.new(player,self,50,"Follow",-1.0,100)
	exe_test.start()
	
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _physics_process(delta: float) -> void:
	exe_test.update(delta)
	
	hitbox_direction_test += delta * 5
	if(not is_change):
		change_direction()
	
	
	

#----------------------------------------------#
#  HEADERS
#----------------------------------------------#

func on_hit(collided_area :Area2D) -> void:
	pass

func take_damage(ammount :int) -> void:
	pass

func change_direction() -> void:
	is_change = true
	await get_tree().create_timer(1.0).timeout
	$Circle_slice_hitbox.set_direction_degree(hitbox_direction_test)
	is_change = false
