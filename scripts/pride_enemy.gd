extends CharacterBody2D

signal phase_changed

enum Kind { GUARD, ELITE, MENDICANT, SOVEREIGN }
const MOBS = preload("res://scripts/campaign_mobs.gd")
const VFX = preload("res://scripts/mob_attack_vfx.gd")
const MOB_HEALTH_MULTIPLIER := 1.25

const STATS := {
	Kind.ELITE: {"title": "Quan Tòa Của Sự Hèn Mọn", "hp": 150, "speed": 90.0,
		"range": 160.0, "windup": 0.76, "recovery": 1.04, "damage": 18, "radius": 33.0, "height": 116.0},
	Kind.MENDICANT: {"title": "The Blind Mendicant", "hp": 140, "speed": 72.0,
		"range": 111.0, "windup": 0.92, "recovery": 1.12, "damage": 16, "radius": 35.0, "height": 119.0},
	Kind.SOVEREIGN: {"title": "The Radiant Sovereign", "hp": 220, "speed": 118.0,
		"range": 240.0, "windup": 0.70, "recovery": 0.88, "damage": 22, "radius": 42.0, "height": 158.0},
}
const ACCENTS := ["c3a56c", "dc893f", "72a8c8", "9b99b9", "b95c87", "a7ac69", "9b8868"]
const ROBES := ["64534f", "694b39", "45576c", "60576e", "744154", "60684c", "4c5963"]
const INK := Color("#201d25")
const PIXEL_CELL := Vector2i(32, 40)
const GRACE_AFTER_TRANSFORMATION := 1.15
const IMPACT_DURATION := 0.16
const DAMAGE_IMMUNITY := 0.40
const KNOCKBACK_DURATION := 0.15
const GUARD_KNOCKBACK := 46.0
const BOSS_KNOCKBACK := 15.0
const BEAM_HALF_WIDTH := 36.0
const NOVA_RADIUS := 126.0
const PLAYER_HIT_MARGIN := 13.0

var kind: Kind = Kind.GUARD
var theme_index := 0
var mob_variant := 0
var side_view := false
var display_names: Array[String] = []
static var _sheets: Dictionary = {}
var hp: int
var _max_hp: int
var _player: CharacterBody2D
var _stats: Dictionary
var _sprite: Sprite2D
var _body_shape: CollisionShape2D
var _blade_shape: CollisionShape2D
var _windup := 0.0
var _recovery := 0.0
var _impact := 0.0
var _flash_time := 0.0
var _immune_time := 0.0
var _knockback_time := 0.0
var _knockback := Vector2.ZERO
var _stun_time := 0.0
var _strike_direction := Vector2.DOWN
var _strike_length := 0.0
var _strike_width := 0.0
var _strike_radius := 0.0
var _nova_next := false
var _bob_phase := 0.0
var _facing := 2
var _walk_clock := 0.0
var _mob_skills: Array = []
var _mob_next := 0
var _mob_cast: Dictionary = {}
var _cast_origin := Vector2.ZERO
var _cast_point := Vector2.ZERO
var _shield_time := 0.0
var _haste_time := 0.0
var _counter_armed := false
var _pool_skill: Dictionary = {}
var _pool_center := Vector2.ZERO
var _pool_time := 0.0
var _pool_pulse := 0.0
var _avoid_direction := Vector2.ZERO


func _ready() -> void:
	add_to_group("enemy")
	collision_layer = 4
	collision_mask = 5
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	_player = get_tree().get_first_node_in_group("player") as CharacterBody2D
	_body_shape = CollisionShape2D.new()
	_body_shape.shape = CircleShape2D.new()
	add_child(_body_shape)
	if not side_view:
		# The movement circle is at the feet. Give the blade a taller target
		# without changing how enemies navigate or collide with one another.
		var hurtbox := Area2D.new()
		hurtbox.collision_layer = 32
		hurtbox.collision_mask = 0
		hurtbox.monitoring = false
		add_child(hurtbox)
		_blade_shape = CollisionShape2D.new()
		_blade_shape.shape = CapsuleShape2D.new()
		hurtbox.add_child(_blade_shape)
	_sprite = Sprite2D.new()
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.z_index = 1
	add_child(_sprite)
	_apply_kind(kind)


func _tick_status(delta: float) -> void:
	_impact = maxf(0.0, _impact - delta)
	_recovery = maxf(0.0, _recovery - delta)
	_flash_time = maxf(0.0, _flash_time - delta)
	_immune_time = maxf(0.0, _immune_time - delta)
	_stun_time = maxf(0.0, _stun_time - delta)
	_shield_time = maxf(0.0, _shield_time - delta)
	_haste_time = maxf(0.0, _haste_time - delta)
	_update_pool(delta)
	var walking := velocity.length_squared() > 100.0
	if walking:
		_walk_clock += delta
	_sprite.frame_coords = Vector2i(1 + floori(_walk_clock * 10.0) % 4 if walking else 0, _facing)
	_bob_phase += delta * (9.0 if velocity.length() > 10.0 else 3.0)
	var bob := sin(_bob_phase) * (4.0 if kind == Kind.SOVEREIGN else 1.6)
	_sprite.position.y = -float(_stats.height) * 0.22 + bob
	_update_hit_tint()
	queue_redraw()


func _physics_process(delta: float) -> void:
	if not is_alive() or not is_instance_valid(_player):
		return
	_tick_status(delta)
	if _knockback_time > 0.0:
		_advance_knockback(delta)
		return

	if _stun_time > 0.0 or not _player.is_physics_processing() or int(_player.get("current_hp")) <= 0:
		velocity = Vector2.ZERO
		return

	if _windup > 0.0:
		velocity = Vector2.ZERO
		_windup = maxf(0.0, _windup - delta)
		if _windup == 0.0:
			_resolve_attack()
		return

	var to_player := _player.global_position - global_position
	if side_view:
		to_player.y = 0.0
	if not to_player.is_zero_approx():
		_facing = posmod(roundi(to_player.angle() / (PI / 4.0)), 8)
	if _recovery > 0.0:
		velocity = Vector2.ZERO
		return
	var attack_range := float(_mob_skills[_mob_next].trigger) if kind == Kind.GUARD else float(_stats.range)
	if to_player.length() <= attack_range:
		velocity = Vector2.ZERO
		_begin_attack(to_player)
		return

	var haste := 1.30 if _haste_time > 0.0 else 1.0
	velocity = _pursuit_direction(to_player) * float(_stats.speed) * haste * (1.0 + float(theme_index % 3) * 0.1)
	move_and_slide()


func _draw() -> void:
	if _stats.is_empty() or not is_alive():
		return
	var radius := float(_stats.radius)
	draw_set_transform(Vector2(0.0, radius * 0.47), 0.0, Vector2(1.0, 0.46))
	draw_circle(Vector2.ZERO, radius * 1.15, Color(0.02, 0.016, 0.02, 0.58))
	draw_set_transform(Vector2.ZERO)

	if _pool_time > 0.0:
		VFX.pool(self, to_local(_pool_center), float(_pool_skill.reach), _pool_color(), _pool_time)
	if _windup > 0.0 or _impact > 0.0:
		_draw_attack()
	if _shield_time > 0.0:
		draw_arc(Vector2(0, -13), radius + 9.0, 0, TAU, 24, Color("#9fd9fb"), 2.0, true)
	if _haste_time > 0.0:
		draw_line(Vector2(-radius, 10), Vector2(radius, 10), Color("#e4c276"), 2.0)

	_draw_health_bar()


func _bar_top() -> float:
	return -float(_stats.height) * 0.67


func _draw_health_bar() -> void:
	var bar_width := float(_stats.radius) * 1.6
	var bar_position := Vector2(-bar_width / 2.0, _bar_top())
	draw_rect(Rect2(bar_position, Vector2(bar_width, 5.0)), Color(0.12, 0.07, 0.09))
	draw_rect(Rect2(bar_position, Vector2(bar_width * get_health_ratio(), 5.0)), Color("#d2a659"))


## Side-view combos keep their original timing. In top-down rooms the enemy
## owns the damage window, so changing weapons or casting cannot bypass it.
func is_damage_immune() -> bool:
	return not side_view and not is_zero_approx(_immune_time)


func _update_hit_tint() -> void:
	var tint := Color(2.0, 0.72, 0.52) if _flash_time > 0.0 else Color.WHITE
	if is_damage_immune():
		tint.a = 0.48 + 0.16 * cos(TAU * 3.0 * _immune_time / DAMAGE_IMMUNITY)
	_sprite.modulate = tint


func take_blade_hit(amount: int, direction: Vector2) -> bool:
	if not _apply_damage(amount):
		return false
	if not side_view and is_alive() and not direction.is_zero_approx():
		velocity = Vector2.ZERO
		_knockback = direction.normalized() * (GUARD_KNOCKBACK if kind == Kind.GUARD else BOSS_KNOCKBACK)
		_knockback_time = KNOCKBACK_DURATION
	return true


func _advance_knockback(delta: float) -> void:
	# Integrate a quadratic ease-out for a consistent travel distance at any tick rate.
	var before := _knockback_time / KNOCKBACK_DURATION
	_knockback_time = maxf(0.0, _knockback_time - delta)
	var after := _knockback_time / KNOCKBACK_DURATION
	var collision := move_and_collide(_knockback * (before * before - after * after))
	if collision or is_zero_approx(_knockback_time):
		_knockback_time = 0.0
	var recoil := sin(PI * _knockback_time / KNOCKBACK_DURATION)
	_sprite.rotation = _knockback.x * 0.0035 * recoil
	_sprite.position.y -= 4.0 * recoil


func take_damage(amount: int) -> void:
	_apply_damage(amount)


func _apply_damage(amount: int) -> bool:
	if amount <= 0 or not is_alive() or is_damage_immune():
		return false
	if _windup > 0.0 and _mob_cast.get("pattern", -1) == MOBS.Pattern.COUNTER:
		_counter_armed = true
		amount = maxi(1, ceili(amount * 0.45))
	elif _shield_time > 0.0:
		amount = maxi(1, ceili(amount * 0.5))
	hp = maxi(0, hp - amount)
	_flash_time = 0.12
	if not side_view:
		_immune_time = DAMAGE_IMMUNITY
		_update_hit_tint()
	if hp > 0:
		return true
	if kind == Kind.MENDICANT:
		# Keep the same enemy in the room so phase one cannot trigger victory.
		_apply_kind(Kind.SOVEREIGN)
		_flash_time = 0.0
		_recovery = GRACE_AFTER_TRANSFORMATION
		phase_changed.emit()
	else:
		queue_free()
	return true


## Used by room progression and the player's targeting code.
func is_alive() -> bool:
	return hp > 0


## Attacks deal damage through their telegraph checks, including at close range.
func get_contact_damage() -> int:
	return 0


## Interrupts the current telegraph when hit by the player's lightning skill.
func apply_stun(duration: float) -> void:
	_stun_time = maxf(_stun_time, duration)
	_windup = 0.0
	_impact = 0.0
	_shield_time = 0.0
	_counter_armed = false
	_recovery = maxf(_recovery, duration + 0.20)


## Fraction of the current phase's health pool that remains.
func get_health_ratio() -> float:
	return float(hp) / float(_max_hp)


## Encounter title for the current phase.
func get_title() -> String:
	if kind == Kind.GUARD:
		return String(_stats.title)
	return display_names[kind] if not display_names.is_empty() else String(_stats.title)


func _apply_kind(new_kind: Kind) -> void:
	kind = new_kind
	_stats = MOBS.profile(theme_index, mob_variant) if kind == Kind.GUARD else STATS[kind]
	_mob_skills = _stats.get("skills", [])
	_max_hp = int(_stats.hp) + theme_index * (2 if kind == Kind.GUARD else 6)
	if kind == Kind.GUARD:
		_max_hp = roundi(float(_max_hp) * MOB_HEALTH_MULTIPLIER)
	_configure_body(_direction_sheet(theme_index, kind, mob_variant), float(PIXEL_CELL.y - 6))


func _configure_body(sheet: Texture2D, art_height: float) -> void:
	hp = _max_hp
	_windup = 0.0
	_impact = 0.0
	_stun_time = 0.0
	_body_shape.shape.set_deferred("radius", float(_stats.radius))
	if _blade_shape:
		var height := float(_stats.height)
		_blade_shape.position.y = -height * 0.22
		_blade_shape.shape.set_deferred("height", height * 0.92)
		_blade_shape.shape.set_deferred("radius", float(_stats.radius))
	_sprite.texture = sheet
	_sprite.hframes = 5
	_sprite.vframes = 8
	_sprite.frame_coords = Vector2i(0, _facing)
	var height := float(_stats.height)
	_sprite.scale = Vector2.ONE * height / art_height
	_sprite.position.y = -height * 0.22


func _begin_attack(to_player: Vector2) -> void:
	var fallback_direction := Vector2.RIGHT if side_view else Vector2.DOWN
	_strike_direction = to_player.normalized() if not to_player.is_zero_approx() else fallback_direction
	if kind == Kind.GUARD:
		_begin_mob_attack()
		return
	# Keep a telegraphed strike in the same world position if the caster is pushed.
	_cast_origin = global_position
	_windup = float(_stats.windup)
	_strike_length = float(_stats.range) + PLAYER_HIT_MARGIN
	_strike_radius = 0.0
	match kind:
		Kind.ELITE:
			_strike_width = 25.0
			_strike_length += float(theme_index % 3) * 15.0
		Kind.MENDICANT:
			if theme_index % 2 == 0:
				_strike_radius = float(_stats.range) + 12.0
			else:
				_strike_width = 32.0
				_strike_length += 46.0
		Kind.SOVEREIGN:
			if _nova_next:
				_strike_radius = NOVA_RADIUS + float(theme_index) * 4.0
			else:
				_strike_width = BEAM_HALF_WIDTH + float(theme_index % 3) * 7.0
			_nova_next = not _nova_next


func _resolve_attack() -> void:
	_recovery = float(_stats.recovery)
	_impact = IMPACT_DURATION
	if kind == Kind.GUARD:
		_resolve_mob_attack()
		return
	var offset := _player.global_position - _cast_origin
	var hit: bool
	if _strike_radius > 0.0:
		hit = offset.length() <= _strike_radius + PLAYER_HIT_MARGIN
	else:
		var along := offset.dot(_strike_direction)
		var across := absf(offset.cross(_strike_direction))
		hit = (
			along >= -PLAYER_HIT_MARGIN
			and along <= _strike_length + PLAYER_HIT_MARGIN
			and across <= _strike_width + PLAYER_HIT_MARGIN
		)
	if hit:
		_player.call("take_damage", int(_stats.damage))


func _draw_attack() -> void:
	if kind == Kind.GUARD and not _mob_cast.is_empty():
		_draw_mob_attack()
		return
	var impact := clampf(_impact / IMPACT_DURATION, 0.0, 1.0)
	var progress := 1.0 - clampf(_windup / float(_stats.windup), 0.0, 1.0)
	var tint := Color("#ffc96f") if kind == Kind.SOVEREIGN else Color("#fb8e79")
	if _strike_radius > 0.0:
		VFX.burst(self, to_local(_cast_origin), _strike_radius, tint, progress, impact, false)
	else:
		VFX.lane(self, to_local(_cast_origin), _strike_direction, _strike_length, _strike_width, tint, progress, impact)
	if _windup > 0.0:
		var title := "Đòn quét" if kind == Kind.ELITE else ("Sóng xung kích" if _strike_radius > 0.0 else "Đòn thẳng")
		_draw_windup_title(title, tint)


func _pursuit_direction(to_player: Vector2) -> Vector2:
	var direction := to_player.normalized()
	if side_view or not test_move(global_transform, direction * 30.0):
		_avoid_direction = Vector2.ZERO
		return direction
	if _avoid_direction != Vector2.ZERO and not test_move(global_transform, _avoid_direction * 24.0):
		return _avoid_direction
	for angle: float in [0.7, -0.7, 1.25, -1.25, 1.8, -1.8]:
		var detour := direction.rotated(angle)
		if not test_move(global_transform, detour * 24.0):
			_avoid_direction = detour
			return detour
	return direction


func _begin_mob_attack() -> void:
	_mob_cast = _mob_skills[_mob_next]
	_mob_next = (_mob_next + 1) % _mob_skills.size()
	_windup = float(_mob_cast.windup)
	_counter_armed = false
	_cast_origin = global_position
	_cast_point = _player.global_position
	var reach := float(_mob_cast.reach)
	match int(_mob_cast.pattern):
		MOBS.Pattern.RETREAT:
			_cast_point = _cast_origin - _strike_direction * reach
		MOBS.Pattern.BLINK:
			_cast_point += (_strike_direction if side_view else _strike_direction.orthogonal()) * reach
		MOBS.Pattern.RING, MOBS.Pattern.SHIELD, MOBS.Pattern.HASTE:
			_cast_point = _cast_origin
	if side_view:
		_cast_point.y = _cast_origin.y
	_cast_point = _cast_point.clamp(
		Vector2(104.0, 220.0), Vector2(896.0, 705.0)
	)


func _resolve_mob_attack() -> void:
	var reach := float(_mob_cast.reach)
	match int(_mob_cast.pattern):
		MOBS.Pattern.LINE:
			_hit_line(reach)
		MOBS.Pattern.RING, MOBS.Pattern.MARK:
			_hit_circle(_mob_cast, _cast_point)
		MOBS.Pattern.RUSH:
			move_and_collide(_cast_origin + _strike_direction * reach - global_position)
			_hit_line(clampf((global_position - _cast_origin).dot(_strike_direction), 0.0, reach))
		MOBS.Pattern.POOL:
			_pool_center = _cast_point
			_pool_skill = _mob_cast
			_pool_time = 1.65
			_pool_pulse = 0.55
			_hit_circle(_mob_cast, _cast_point)
		MOBS.Pattern.SHIELD:
			_shield_time = 1.55
		MOBS.Pattern.HASTE:
			for ally in get_parent().get_children():
				if ally.has_method("_receive_haste") and _cast_origin.distance_to(ally.global_position) <= reach:
					ally.call("_receive_haste", 1.8)
		MOBS.Pattern.RETREAT:
			move_and_collide(_cast_point - global_position)
		MOBS.Pattern.BLINK:
			if not test_move(Transform2D(0.0, _cast_point), Vector2(0.01, 0.0), null, 0.08, true):
				global_position = _cast_point
		MOBS.Pattern.COUNTER:
			if _counter_armed:
				_hit_line(reach)


func _hit_line(reach: float) -> void:
	var offset := _player.global_position - _cast_origin
	var along := offset.dot(_strike_direction)
	var across := absf(offset.cross(_strike_direction))
	if along >= -PLAYER_HIT_MARGIN and along <= reach + PLAYER_HIT_MARGIN:
		if across <= float(_mob_cast.width) + PLAYER_HIT_MARGIN:
			_apply_mob_hit(_mob_cast)


func _hit_circle(skill: Dictionary, center: Vector2) -> void:
	if _player.global_position.distance_to(center) <= float(skill.reach) + PLAYER_HIT_MARGIN:
		_apply_mob_hit(skill)


func _apply_mob_hit(skill: Dictionary) -> void:
	var old_hp: int = _player.current_hp
	_player.take_damage(int(skill.damage))
	if _player.current_hp >= old_hp:
		return
	match int(skill.effect):
		MOBS.Effect.SLOW:
			_player.apply_mob_movement_effect(0.90, false)
		MOBS.Effect.ROOT:
			_player.apply_mob_movement_effect(0.48, true)


func _receive_haste(seconds: float) -> void:
	_haste_time = maxf(_haste_time, seconds)


func _update_pool(delta: float) -> void:
	if _pool_time <= 0.0:
		return
	_pool_time = maxf(_pool_time - delta, 0.0)
	_pool_pulse -= delta
	if _pool_time > 0.0 and _pool_pulse <= 0.0:
		_pool_pulse += 0.55
		_hit_circle(_pool_skill, _pool_center)


func _pool_color() -> Color:
	return Color("#a7c65e") if theme_index == 5 else Color("#ac98e2")


func _draw_mob_attack() -> void:
	var pattern := int(_mob_cast.pattern)
	var tint := MOBS.warning_color(pattern)
	var reach := float(_mob_cast.reach)
	var impact := clampf(_impact / IMPACT_DURATION, 0.0, 1.0)
	var progress := 1.0 - clampf(_windup / float(_mob_cast.windup), 0.0, 1.0)
	match pattern:
		MOBS.Pattern.LINE, MOBS.Pattern.COUNTER, MOBS.Pattern.RUSH:
			VFX.lane(self, to_local(_cast_origin), _strike_direction, reach,
				float(_mob_cast.width), tint, progress, impact)
		MOBS.Pattern.RETREAT, MOBS.Pattern.BLINK:
			VFX.travel(self, to_local(_cast_origin), to_local(_cast_point), tint, progress, impact)
		MOBS.Pattern.SHIELD:
			VFX.aura(self, Vector2.ZERO, reach, tint, progress)
		MOBS.Pattern.HASTE:
			VFX.aura(self, to_local(_cast_point), reach, tint, progress)
		_:
			var hits_target := pattern in [MOBS.Pattern.POOL, MOBS.Pattern.MARK]
			VFX.burst(self, to_local(_cast_point), reach, tint, progress, impact, hits_target)
	if _windup > 0.0:
		_draw_windup_title(String(_mob_cast.title), tint)


func _draw_windup_title(title: String, tint: Color) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var text_at := Vector2(-width * 0.5, _bar_top() - 9.0)
	draw_string_outline(font, text_at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, INK)
	draw_string(font, text_at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tint.lightened(0.18))


static func _direction_sheet(theme: int, role: Kind, variant: int) -> Texture2D:
	var key := Vector3i(theme, role, variant)
	if _sheets.has(key):
		return _sheets[key]
	var sheet := Image.create(PIXEL_CELL.x * 5, PIXEL_CELL.y * 8, false, Image.FORMAT_RGBA8)
	var accent := Color("#" + ACCENTS[theme])
	var robe := Color("#" + ROBES[theme])
	for direction in range(8):
		for frame in range(5):
			var cell := _draw_sprite_cell(theme, role, direction, frame, accent, robe, variant)
			sheet.blit_rect(cell, Rect2i(Vector2i.ZERO, PIXEL_CELL), Vector2i(frame, direction) * PIXEL_CELL)
	var texture := ImageTexture.create_from_image(sheet)
	_sheets[key] = texture
	return texture


static func _draw_sprite_cell(
	theme: int, role: Kind, direction: int, frame: int, accent: Color, robe: Color, variant: int
) -> Image:
	var cell := Image.create(PIXEL_CELL.x, PIXEL_CELL.y, false, Image.FORMAT_RGBA8)
	var front := direction in [1, 2, 3]
	var back := direction in [5, 6, 7]
	var mirror := direction in [3, 4, 5]
	var profile := direction in [0, 4]
	var diagonal := direction % 2 == 1
	var armored := role in [Kind.ELITE, Kind.SOVEREIGN] or (role == Kind.GUARD and variant != 2)
	var wide := 5 + role + (2 if role == Kind.GUARD and variant == 1 else 0)
	var head_shift := (3 if profile else 2) if profile or diagonal else 0
	var bob := 1 if frame in [2, 4] else 0
	var stride: int = [0, 2, 0, -2, 0][frame]
	var metal := accent.darkened(0.42) if armored else robe.lightened(0.26)
	var skin := Color("#d0bba9") if theme != 3 else Color("#b1b9c4")
	var head_y := 6 + bob

	cell.fill_rect(Rect2i(14 - wide, 19 + bob, wide * 2 + 4, 15 - bob), INK)
	cell.fill_rect(Rect2i(15 - wide, 20 + bob, wide * 2 + 2, 12), robe)
	cell.fill_rect(Rect2i(15 - wide, 26, wide * 2 + 2, 3), robe.darkened(0.26))
	cell.fill_rect(Rect2i(14 - wide, 20 + bob, 4, 8), metal)
	cell.fill_rect(Rect2i(16 + wide, 20 + bob, 3, 8), metal)

	if front or profile:
		cell.fill_rect(Rect2i(16 + head_shift, 21 + bob, 2, 8), accent)
	elif back:
		cell.fill_rect(Rect2i(13, 21 + bob, 6, 10), robe.lightened(0.23))
	cell.fill_rect(Rect2i(11 + stride, 31, 4, 5 - maxi(0, stride)), INK)
	cell.fill_rect(Rect2i(18 - stride, 31, 4, 5 + mini(0, stride)), INK)
	cell.fill_rect(Rect2i(11 + stride, 33, 3, 1), metal)
	cell.fill_rect(Rect2i(18 - stride, 33, 3, 1), metal)

	var head_width := 10 if profile else 13
	var head_left := 16 + head_shift - floori(head_width * 0.5)
	cell.fill_rect(Rect2i(head_left + 1, head_y + 1, head_width - 2, 14), INK)
	cell.fill_rect(Rect2i(head_left - 1, head_y + 3, head_width + 2, 10), INK)
	cell.fill_rect(Rect2i(head_left, head_y + 4, head_width, 8), metal)
	cell.fill_rect(Rect2i(head_left + 2, head_y + 2, head_width - 4, 3), metal.lightened(0.12))
	if front or profile:
		var eye_width := 5 if profile else 8
		var eye_x := 15 + head_shift - (1 if profile or diagonal else 3)
		cell.fill_rect(Rect2i(eye_x, head_y + 7, eye_width, 4), INK if armored else skin)
		if not armored or role == Kind.SOVEREIGN:
			cell.fill_rect(Rect2i(eye_x + 1, head_y + 8, 1, 1), accent if armored else INK)
			if not profile:
				cell.fill_rect(Rect2i(eye_x + eye_width - 2, head_y + 8, 1, 1), accent if armored else INK)

	if role == Kind.GUARD:
		_draw_mob_gear(cell, theme, variant, stride, accent, robe)
	elif role == Kind.ELITE:
		_draw_elite_gear(cell, theme, stride, accent)
	elif role == Kind.SOVEREIGN:
		_draw_true_form(cell, theme, head_y, accent, robe)
	elif role == Kind.MENDICANT:
		_draw_phase_emblem(cell, theme, metal)
	if mirror:
		cell.flip_x()
	return cell


static func _draw_mob_gear(cell: Image, theme: int, variant: int, stride: int, accent: Color, robe: Color) -> void:
	var y := 20 + stride
	if variant == 0:
		match theme:
			0, 2, 6:
				cell.fill_rect(Rect2i(26, y - 9, 2, 20), INK)
				cell.fill_rect(Rect2i(25, y - 10, 4, 6), accent)
			1:
				cell.fill_rect(Rect2i(24, y + 1, 7, 10), INK)
				cell.fill_rect(Rect2i(25, y + 3, 5, 7), accent.darkened(0.28))
			3:
				cell.fill_rect(Rect2i(21, 11, 4, 3), robe.lightened(0.55))
			4:
				for link in range(4):
					cell.fill_rect(Rect2i(25 + link % 2, y + link * 2, 3, 2), accent)
			5:
				cell.fill_rect(Rect2i(6, y + 2, 6, 3), accent)
				cell.fill_rect(Rect2i(23, y + 2, 6, 3), accent)
		return
	if variant == 1:
		match theme:
			0:
				cell.fill_rect(Rect2i(23, y - 2, 8, 12), INK)
				cell.fill_rect(Rect2i(24, y - 1, 6, 10), Color("#96c0cc"))
			1:
				cell.fill_rect(Rect2i(24, y - 2, 4, 13), accent)
				cell.fill_rect(Rect2i(21, y + 6, 8, 4), INK)
			2:
				cell.fill_rect(Rect2i(23, y + 1, 8, 7), Color("#cf5437"))
				cell.fill_rect(Rect2i(25, y, 4, 6), Color("#f4a95f"))
			3:
				cell.fill_rect(Rect2i(25, y - 8, 2, 18), Color("#ded2bd"))
				cell.fill_rect(Rect2i(24, y - 9, 4, 4), INK)
			4:
				for x in [5, 24, 29]:
					cell.fill_rect(Rect2i(x, y, 2, 9), accent)
			5:
				cell.fill_rect(Rect2i(24, y + 2, 7, 9), INK)
				cell.fill_rect(Rect2i(26, y + 3, 3, 6), Color("#a5cb70"))
			6:
				cell.fill_rect(Rect2i(23, y - 1, 7, 7), accent)
				cell.fill_rect(Rect2i(25, y, 3, 4), INK)
		return
	match theme:
		0, 6:
			cell.fill_rect(Rect2i(24, y + 1, 6, 6), accent)
			cell.fill_rect(Rect2i(23, y + 7, 8, 2), accent.lightened(0.2))
		1:
			cell.fill_rect(Rect2i(24, y + 4, 6, 5), INK)
			cell.fill_rect(Rect2i(25, y + 2, 3, 5), Color("#eb8a50"))
		2:
			cell.fill_rect(Rect2i(25, y - 8, 2, 16), Color("#c2ddea"))
			cell.fill_rect(Rect2i(23, y + 3, 6, 2), INK)
		3:
			cell.fill_rect(Rect2i(23, y - 3, 7, 13), INK)
			cell.fill_rect(Rect2i(24, y - 2, 5, 8), accent.darkened(0.45))
		4:
			cell.fill_rect(Rect2i(23, y + 3, 7, 8), INK)
			cell.fill_rect(Rect2i(25, y + 4, 3, 5), Color("#d7f1ef"))
		5:
			cell.fill_rect(Rect2i(25, y - 4, 3, 15), Color("#d6c79e"))
			cell.fill_rect(Rect2i(23, y - 6, 7, 4), Color("#d6c79e"))


static func _draw_elite_gear(cell: Image, theme: int, stride: int, accent: Color) -> void:
	var y := 21 + stride
	match theme:
		0:
			for link in range(4):
				cell.fill_rect(Rect2i(26 + (link % 2), y + link * 2, 2, 3), accent.darkened(0.24))
			cell.fill_rect(Rect2i(23, y + 8, 6, 3), INK)
		1:
			cell.fill_rect(Rect2i(26, y - 7, 2, 17), INK)
			cell.fill_rect(Rect2i(24, y - 8, 6, 5), accent)
			cell.fill_rect(Rect2i(26, y - 6, 2, 1), INK)
		2:
			cell.fill_rect(Rect2i(4, y - 1, 2, 7), accent)
			cell.fill_rect(Rect2i(26, y - 1, 2, 7), accent)
			cell.fill_rect(Rect2i(25, y + 5, 4, 2), INK)
		3:
			cell.fill_rect(Rect2i(26, y - 9, 2, 21), INK)
			cell.fill_rect(Rect2i(25, y - 9, 4, 4), Color("#d4c4aa"))
			cell.fill_rect(Rect2i(3, y + 1, 5, 5), accent)
		4:
			cell.fill_rect(Rect2i(26, y - 1, 3, 5), INK)
			cell.fill_rect(Rect2i(24, y + 3, 7, 8), INK)
			cell.fill_rect(Rect2i(26, y + 4, 3, 5), Color("#eed6d3"))
		5:
			cell.fill_rect(Rect2i(26, y - 6, 2, 19), accent)
			cell.fill_rect(Rect2i(24, y - 9, 6, 6), accent)
			cell.fill_rect(Rect2i(26, y - 8, 2, 2), accent.lightened(0.2))
		6:
			cell.fill_rect(Rect2i(25, y - 3, 2, 16), INK)
			cell.fill_rect(Rect2i(23, y - 2, 6, 5), accent)
			cell.fill_rect(Rect2i(22, y + 3, 8, 2), accent.lightened(0.25))


static func _draw_true_form(cell: Image, theme: int, head_y: int, accent: Color, robe: Color) -> void:
	match theme:
		0:
			for x in [11, 16, 21]:
				cell.fill_rect(Rect2i(x, head_y - (3 if x == 16 else 1), 2, 7), accent)
			cell.fill_rect(Rect2i(11, head_y + 4, 12, 2), accent)
		1: # Four arms and a gold safe.
			cell.fill_rect(Rect2i(8, 14, 17, 8), accent.darkened(0.37))
			cell.fill_rect(Rect2i(4, 22, 6, 4), accent)
			cell.fill_rect(Rect2i(23, 22, 6, 4), accent)
			cell.fill_rect(Rect2i(3, 28, 7, 4), accent.darkened(0.25))
			cell.fill_rect(Rect2i(23, 28, 7, 4), accent.darkened(0.25))
		2: # Furnace cracks and incandescent fists.
			for x in [4, 24]:
				cell.fill_rect(Rect2i(x, 24, 5, 6), Color("#d75430"))
				cell.fill_rect(Rect2i(x + 1, 25, 3, 3), Color("#ffc67c"))
			cell.fill_rect(Rect2i(15, 21, 2, 11), Color("#e48350"))
		3: # Tall shadow with the player's pale face.
			cell.fill_rect(Rect2i(9, 2, 3, 17), INK)
			cell.fill_rect(Rect2i(21, 4, 3, 16), INK)
			cell.fill_rect(Rect2i(13, 9, 7, 2), Color("#e8e4ef"))
		4: # Scarlet limbs reach beyond the robe.
			cell.fill_rect(Rect2i(2, 20, 7, 2), accent)
			cell.fill_rect(Rect2i(5, 16, 2, 9), accent)
			cell.fill_rect(Rect2i(24, 21, 6, 2), accent)
			cell.fill_rect(Rect2i(26, 18, 2, 11), accent)
		5: # Torso maw bordered by teeth.
			cell.fill_rect(Rect2i(8, 20, 16, 12), INK)
			cell.fill_rect(Rect2i(10, 22, 12, 8), Color("#694147"))
			for x in [10, 14, 18]:
				cell.fill_rect(Rect2i(x, 22, 2, 3), Color("#e6d8b4"))
				cell.fill_rect(Rect2i(x + 1, 28, 2, 2), Color("#e6d8b4"))
		6: # A low, suspended throne under the figure.
			cell.fill_rect(Rect2i(3, 30, 26, 6), INK)
			cell.fill_rect(Rect2i(6, 29, 20, 4), robe.lightened(0.18))
			cell.fill_rect(Rect2i(9, 35, 15, 3), accent.darkened(0.41))


static func _draw_phase_emblem(cell: Image, theme: int, color: Color) -> void:
	# Each theme has a small silhouette cue in addition to its palette.
	match theme:
		1, 6:
			cell.fill_rect(Rect2i(10, 23, 13, 2), color)
			cell.fill_rect(Rect2i(14, 20, 5, 8), color)
		2, 5:
			cell.fill_rect(Rect2i(13, 23, 8, 6), color)
			cell.fill_rect(Rect2i(15, 21, 4, 10), color)
		3, 4:
			cell.fill_rect(Rect2i(12, 22, 3, 8), color)
			cell.fill_rect(Rect2i(19, 22, 3, 8), color)
		0:
			cell.fill_rect(Rect2i(15, 20, 3, 10), color)
