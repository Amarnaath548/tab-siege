class_name Projectile
extends Node2D

# Accent-tinted projectile with a soft glow trail and a bright core.
# The accent is supplied by the firing tower so each tower type reads clearly.

var target_node: Node = null
var target_pos: Vector2 = Vector2.ZERO
var speed: float = 650.0
var damage: float = 10.0
var faction: String = "player" # "player" or "rival"
var accent_color: Color = VisualThemeLib.CYAN

func _ready() -> void:
	queue_redraw()
	var synth = get_node_or_null("/root/AudioSynth")
	if synth and synth.has_method("play_shoot"):
		synth.play_shoot()

func init_projectile(
	from_pos: Vector2,
	target: Node,
	dmg: float,
	p_faction: String,
	p_accent: Color = VisualThemeLib.CYAN
) -> void:
	position = from_pos
	target_node = target
	damage = dmg
	faction = p_faction
	accent_color = p_accent
	if is_instance_valid(target):
		target_pos = target.global_position

func _process(delta: float) -> void:
	if is_instance_valid(target_node):
		target_pos = target_node.global_position

	var dir := (target_pos - position).normalized()
	var dist := position.distance_to(target_pos)
	var step := speed * delta

	if dist <= step or dist < 8.0:
		_hit_target()
	else:
		position += dir * step
		rotation = dir.angle()

func _target_owner_faction(target: Variant) -> String:
	if not is_instance_valid(target):
		return ""
	if target.has_method("owner_faction"):
		var owned := String(target.owner_faction())
		if owned == "player" or owned == "rival" or owned == "neutral":
			return owned
	return ""

func _hit_target() -> void:
	# The target can die mid-flight; a freed object must never reach a typed
	# parameter or take_damage, so fizzle out cleanly.
	if not is_instance_valid(target_node):
		queue_free()
		return

	var source_faction := faction
	var target_faction := _target_owner_faction(target_node)

	# Hard guard: never apply damage to the firing faction or to neutral tabs.
	if target_faction == source_faction or target_faction == "neutral":
		queue_free()
		return

	if is_instance_valid(target_node) and target_node.has_method("take_damage"):
		target_node.take_damage(damage, source_faction)
	var synth = get_node_or_null("/root/AudioSynth")
	if synth and synth.has_method("play_hit"):
		synth.play_hit()
	queue_free()

func _draw() -> void:
	var col := accent_color if faction == "player" else VisualThemeLib.PINK

	# Layered trail: wide faint glow, mid glow, then a crisp bright core.
	draw_line(Vector2(-22.0, 0.0), Vector2(2.0, 0.0), VisualThemeLib.with_alpha(col, 0.10), 12.0, true)
	draw_line(Vector2(-16.0, 0.0), Vector2(2.0, 0.0), VisualThemeLib.with_alpha(col, 0.28), 6.0, true)
	draw_line(Vector2(-9.0, 0.0), Vector2(3.0, 0.0), VisualThemeLib.with_alpha(col, 0.92), 2.4, true)

	VisualThemeLib.draw_glow(self, Vector2.ZERO, 11.0, VisualThemeLib.with_alpha(col, 0.55), 7, 1.0)
	draw_circle(Vector2.ZERO, 3.4, col)
	draw_circle(Vector2.ZERO, 1.4, VisualThemeLib.TEXT_PRIMARY)