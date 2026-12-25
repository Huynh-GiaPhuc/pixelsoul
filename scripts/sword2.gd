extends "res://scripts/sword.gd"

@export var projectile_scene: PackedScene
var has_stored_projectile := false


func on_critical_swing() -> void:
	has_stored_projectile = true


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not has_stored_projectile or not projectile_scene:
		return
	if not event.is_action_pressed("sword_skill", false):
		return
	var wielder := get_parent().get_parent()
	if wielder.has_method("is_stunned") and wielder.is_stunned():
		return
	var projectile := projectile_scene.instantiate()
	get_tree().current_scene.add_child(projectile)
	projectile.global_position = global_position
	projectile.setup(Vector2.UP.rotated(global_rotation), global_rotation)
	has_stored_projectile = false
	get_viewport().set_input_as_handled()
