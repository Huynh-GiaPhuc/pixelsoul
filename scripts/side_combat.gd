extends Node2D

const COMBO_DAMAGE := [26, 32, 48]
const SWING_REACH := 125.0
const VERTICAL_REACH := 67.0
const SWING_DELAY := 0.26
const COMBO_RESET := 0.78

var player: CharacterBody2D
var _step := 0
var _cooldown := 0.0
var _chain_time := 0.0
var _flash := 0.0
var _direction := 1.0


func _physics_process(delta: float) -> void:
	if not player.side_view:
		if _flash > 0.0:
			queue_redraw()
		_flash = 0.0
		_cooldown = 0.0
		_chain_time = 0.0
		_step = 0
		return
	_cooldown = maxf(_cooldown - delta, 0.0)
	_chain_time = maxf(_chain_time - delta, 0.0)
	_flash = maxf(_flash - delta, 0.0)
	global_position = player.global_position + Vector2(0.0, -18.0)
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not player.side_view or player.is_stunned() or _cooldown > 0.0:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		get_viewport().set_input_as_handled()
		_swing()


func _draw() -> void:
	if _flash <= 0.0 or not player.side_view:
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(_direction, 0.67))
	draw_arc(Vector2(11.0, 0.0), SWING_REACH - 15.0, -0.86, 0.77, 24,
		Color(1.0, 0.79, 0.46, _flash / 0.14), 5.0, true)
	draw_arc(Vector2(11.0, 0.0), SWING_REACH - 21.0, -0.79, 0.66, 16,
		Color(1.0, 0.93, 0.75, _flash / 0.14), 2.0, true)


func _swing() -> void:
	if _chain_time == 0.0:
		_step = 0
	_direction = player.get_side_facing()
	_cooldown = SWING_DELAY
	_chain_time = COMBO_RESET
	_flash = 0.14
	for enemy in get_tree().get_nodes_in_group("enemy"):
		var offset: Vector2 = enemy.global_position - player.global_position
		var forward := offset.x * _direction
		if forward >= -12.0 and forward <= SWING_REACH and absf(offset.y) <= VERTICAL_REACH:
			enemy.take_damage(COMBO_DAMAGE[_step])
	_step = (_step + 1) % COMBO_DAMAGE.size()
