class_name CursorStrike
extends Node2D

# Giant crisp sliced OS mouse cursor sprite that swoops down and strikes
# targets, followed by a sharp cyan/white impact burst with a soft accent bloom.

signal strike_impacted(target: Node)

var target_node: Node = null
var target_pos: Vector2 = Vector2.ZERO
var damage: float = 15.0
var faction: String = "player" # "player" or "rival"
var is_mini: bool = false
var is_active_focus: bool = false

var elapsed: float = 0.0
var strike_duration: float = 0.32
var impacted: bool = false
var impact_anim_time: float = 0.0
var impact_duration: float = 0.40

const COLOR_PLAYER := Color(0.239, 0.851, 0.941)
const COLOR_RIVAL := Color(1.0, 0.361, 0.541)
const COLOR_FOCUS := Color(1.0, 0.776, 0.361)

const SPRITE_PATH := "res://assets/sprites/cursor_pointer.tres"
const SPRITE_HEIGHT := 48.0
const MINI_SPRITE_HEIGHT := 30.0

var _sprite: Sprite2D = null

func _ready() -> void:
	z_index = 25
	_setup_sprite()
	queue_redraw()

func _add_shake_trauma(amount: float) -> void:
	if get_tree() == null:
		return
	var battle := get_tree().root.find_child("Battle", true, false)
	if battle and battle.has_method("add_shake_trauma"):
		battle.add_shake_trauma(amount)

func _setup_sprite() -> void:
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.name = "CursorSprite"
		_sprite.z_index = 1
		add_child(_sprite)

	_sprite.modulate = Color.WHITE
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_sprite.centered = false
	_sprite.visible = not impacted

	if not ResourceLoader.exists(SPRITE_PATH):
		return
	var tex := load(SPRITE_PATH) as Texture2D
	if tex == null:
		return
	_sprite.texture = tex

	var h := MINI_SPRITE_HEIGHT if is_mini else SPRITE_HEIGHT
	var s := h / float(maxi(1, tex.get_height()))
	_sprite.scale = Vector2(s, s)
	# The atlas tip sits at the top-left of its region; align it with local origin.
	_sprite.position = Vector2(-4.0 * s, -2.0 * s)

func init_strike(target: Node, dmg: float, p_faction: String, p_is_mini: bool = false, p_is_active_focus: bool = false) -> void:
	target_node = target
	damage = dmg
	faction = p_faction
	is_mini = p_is_mini
	is_active_focus = p_is_active_focus
	if is_instance_valid(target):
		target_pos = target.global_position
	_setup_sprite()
	# Start above and slightly left
	var offset := Vector2(-50.0, -75.0) if not is_mini else Vector2(randf_range(-30, 30), -50.0)
	position = target_pos + offset
	queue_redraw()

func _process(delta: float) -> void:
	if not impacted:
		elapsed += delta
		var t := clampf(elapsed / strike_duration, 0.0, 1.0)
		var start_pos := target_pos + (Vector2(-50.0, -75.0) if not is_mini else Vector2(-25.0, -50.0))
		position = start_pos.lerp(target_pos, t * t)
		queue_redraw()

		if t >= 1.0:
			_trigger_impact()
	else:
		impact_anim_time += delta
		queue_redraw()
		if impact_anim_time >= impact_duration:
			queue_free()

func _trigger_impact() -> void:
	impacted = true
	position = target_pos
	if _sprite != null:
		_sprite.visible = false

	var synth := get_node_or_null("/root/AudioSynth")
	if synth:
		synth.play_strike()
	_add_shake_trauma(0.40)

	if is_instance_valid(target_node) and target_node.has_method("take_damage"):
		target_node.take_damage(damage, faction, "strike")

	strike_impacted.emit(target_node)
	queue_redraw()

func _accent_color() -> Color:
	if is_active_focus:
		return COLOR_FOCUS
	return COLOR_PLAYER if faction == "player" else COLOR_RIVAL

func _draw() -> void:
	var border_col := VisualThemeLib.with_alpha(VisualThemeLib.BG_DEEP, 0.96)
	var shadow_offset := Vector2(3.0, 4.0)
	var accent := _accent_color()

	if not impacted:
		# Sliced cursor art stays un-tinted above a soft faction/focus bloom.
		var s := MINI_SPRITE_HEIGHT if is_mini else SPRITE_HEIGHT
		VisualThemeLib.draw_glow(
			self, Vector2(12.0, 16.0), s * 0.62,
			VisualThemeLib.with_alpha(accent, 0.26), 8, 1.0
		)
		return

	# Sharp layered impact burst with a soft accent bloom behind it.
	var t := clampf(impact_anim_time / impact_duration, 0.0, 1.0)
	var scale_burst := 1.0 + sin(t * PI) * 0.8
	var alpha := 1.0 - t
	var num_points := 14
	var outer_r := (34.0 if not is_mini else 22.0) * scale_burst
	var inner_r := outer_r * 0.44

	VisualThemeLib.draw_glow(
		self, Vector2.ZERO, outer_r * 1.45,
		VisualThemeLib.with_alpha(accent, 0.32 * alpha), 8, 1.0
	)

	var star_pts := PackedVector2Array()
	var shadow_star := PackedVector2Array()
	for i in range(num_points * 2):
		var angle := i * (TAU / float(num_points * 2))
		var r := outer_r if (i % 2 == 0) else inner_r
		if i % 4 == 0:
			r *= 1.15
		var pt := Vector2(cos(angle), sin(angle)) * r
		star_pts.append(pt)
		shadow_star.append(pt + shadow_offset)

	draw_colored_polygon(shadow_star, VisualThemeLib.with_alpha(border_col, 0.52 * alpha))

	var core_col := Color(1.0, 1.0, 1.0, alpha)
	var mid_col := VisualThemeLib.with_alpha(VisualThemeLib.CYAN, 0.96 * alpha)
	draw_colored_polygon(star_pts, mid_col)

	var inner_star := PackedVector2Array()
	for pt in star_pts:
		inner_star.append(pt * 0.62)
	draw_colored_polygon(inner_star, core_col)

	# Radial spark lines keep the burst crisp even as the bloom fades.
	for i in range(8):
		var angle := i * (TAU / 8.0) + 0.12
		var dir := Vector2(cos(angle), sin(angle))
		draw_line(
			dir * (inner_r * 0.70), dir * (outer_r * 0.92),
			VisualThemeLib.with_alpha(Color.WHITE, 0.82 * alpha), 1.6, true
		)

	for i in range(star_pts.size()):
		draw_line(
			star_pts[i], star_pts[(i + 1) % star_pts.size()],
			VisualThemeLib.with_alpha(border_col, alpha), 2.2, true
		)

	draw_arc(
		Vector2.ZERO, outer_r * 0.90, 0.0, TAU, 32,
		VisualThemeLib.with_alpha(Color.WHITE, 0.72 * alpha), 2.2, true
	)
	draw_circle(Vector2.ZERO, 4.0 * scale_burst, VisualThemeLib.with_alpha(Color.WHITE, alpha))