extends Node2D

var pack_size: int = 0
var dead_small_wolves: int = 0
var _members: Array[Node2D] = []
var _leader: Node2D

func _ready() -> void:
	var wolf_scene := load("res://scene/wolf.tscn") as PackedScene
	if wolf_scene == null:
		push_error("Could not load res://scene/wolf.tscn")
		return

	pack_size = 3 if randi_range(0, 1) == 0 else 5
	var player_direction := Vector2.RIGHT
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty() and players[0] is Node2D:
		player_direction = (players[0].global_position - global_position).normalized()
		if player_direction == Vector2.ZERO:
			player_direction = Vector2.RIGHT

	var small_wolf_count := pack_size - 1
	for index in range(pack_size):
		var wolf := wolf_scene.instantiate() as CharacterBody2D
		if wolf == null:
			push_error("The wolf scene root must be a CharacterBody2D")
			return
		wolf.set("pack", self)
		wolf.set("is_leader", index == 0)
		if index == 0:
			wolf.position = -player_direction * 65.0
			_leader = wolf
		else:
			var angle := player_direction.angle() + TAU * float(index - 1) / float(small_wolf_count)
			wolf.set("flank_angle", angle)
			wolf.position = Vector2.from_angle(angle) * 90.0
		add_child(wolf)
		_members.append(wolf)

func on_wolf_died(wolf: Node2D) -> void:
	if bool(wolf.get("is_leader")):
		_leader = null
	else:
		dead_small_wolves += 1

	if _leader != null and is_instance_valid(_leader) and _alive_small_wolf_count() == 0:
		_leader.call("evolve_to_blood_wolf", dead_small_wolves)
	if _alive_wolf_count() == 0:
		queue_free()

func get_dead_small_wolves() -> int:
	return dead_small_wolves

func _alive_small_wolf_count() -> int:
	var count := 0
	for wolf in _members:
		if (
			is_instance_valid(wolf)
			and not bool(wolf.get("is_leader"))
			and bool(wolf.call("is_alive"))
		):
			count += 1
	return count

func _alive_wolf_count() -> int:
	var count := 0
	for wolf in _members:
		if is_instance_valid(wolf) and bool(wolf.call("is_alive")):
			count += 1
	return count
