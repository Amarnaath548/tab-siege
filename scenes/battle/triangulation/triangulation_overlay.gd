class_name TriangulationOverlay
extends Node2D

# Visualizer for Tab Bar Triangulation:
# wide soft-glow cyan lasers + bright cores between the 3 L-formation tabs,
# with a sleek circular hold-timer ring at the centroid.

var is_active: bool = false
var l_tabs: Array = [] # [Corner, Arm1, Arm2]
var hold_time: float = 0.0
var target_time: float = 30.0

var pulse_time: float = 0.0

func _ready() -> void:
	z_index = 10
	var bm = get_node_or_null("/root/BattleManager")
	if bm:
		bm.triangulation_hold_updated.connect(_on_hold_updated)

func _on_hold_updated(current: float, target: float) -> void:
	hold_time = current
	target_time = target
	queue_redraw()

func set_triangulation(active: bool, tabs: Array) -> void:
	is_active = active
	l_tabs = tabs
	queue_redraw()

func _process(delta: float) -> void:
	if is_active:
		pulse_time += delta * 6.0
		queue_redraw()

func _draw() -> void:
	if not is_active or l_tabs.size() < 3:
		return

	for t in l_tabs:
		if not is_instance_valid(t):
			return

	var p1: Vector2 = (l_tabs[0] as Node2D).global_position
	var p2: Vector2 = (l_tabs[1] as Node2D).global_position
	var p3: Vector2 = (l_tabs[2] as Node2D).global_position

	var pulse: float = (sin(pulse_time) + 1.0) * 0.5
	var core_col := VisualThemeLib.with_alpha(VisualThemeLib.CYAN, 0.88 + pulse * 0.12)
	var glow_col := VisualThemeLib.with_alpha(VisualThemeLib.BLUE, 0.16 + pulse * 0.10)
	var core_width := 2.0 + pulse * 1.0

	# Wide soft glow, then medium bloom, then a crisp cyan core.
	for pair in [[p1, p2], [p1, p3], [p2, p3]]:
		var a: Vector2 = pair[0]
		var b: Vector2 = pair[1]
		draw_line(a, b, VisualThemeLib.with_alpha(glow_col, 0.55), 18.0, true)
		draw_line(a, b, VisualThemeLib.with_alpha(glow_col, 1.0), 9.0, true)
		draw_line(a, b, core_col, core_width, true)

	# Soft nodes where the beams meet each tab.
	for p in [p1, p2, p3]:
		VisualThemeLib.draw_glow(
			self, p, 20.0,
			VisualThemeLib.with_alpha(VisualThemeLib.CYAN, 0.34 + pulse * 0.12),
			8, 1.0
		)
		draw_circle(p, 3.5, core_col)

	# Sleek circular hold-timer ring at the centroid.
	var center := (p1 + p2 + p3) / 3.0
	var ring_radius := 30.0
	VisualThemeLib.draw_glow(
		self, center, ring_radius + 12.0,
		VisualThemeLib.with_alpha(VisualThemeLib.CYAN, 0.22), 8, 1.0
	)
	draw_circle(center, ring_radius + 3.0, Color(0.03, 0.06, 0.12, 0.82))
	draw_arc(
		center, ring_radius, 0.0, TAU, 64,
		VisualThemeLib.with_alpha(VisualThemeLib.CYAN, 0.42), 4.0, true
	)
	draw_arc(
		center, ring_radius - 5.0, 0.0, TAU, 64,
		VisualThemeLib.with_alpha(VisualThemeLib.BORDER_STRONG, 0.55), 1.2, true
	)

	var progress := clampf(hold_time / maxf(target_time, 0.001), 0.0, 1.0)
	if progress > 0.0:
		var start_angle := -PI * 0.5
		draw_arc(
			center, ring_radius, start_angle, start_angle + TAU * progress, 64,
			VisualThemeLib.with_alpha(VisualThemeLib.GREEN, 0.95), 5.0, true
		)

	var remaining: float = maxf(0.0, target_time - hold_time)
	var font := VisualThemeLib.mono_text_font()
	draw_string(
		font, center + Vector2(-16.0, 5.0),
		"%.1fs" % remaining,
		HORIZONTAL_ALIGNMENT_CENTER, -1, 12,
		VisualThemeLib.TEXT_PRIMARY
	)
	draw_string(
		font, center + Vector2(-16.0, -9.0),
		"HOLD",
		HORIZONTAL_ALIGNMENT_CENTER, -1, 9,
		VisualThemeLib.with_alpha(VisualThemeLib.CYAN, 0.92)
	)