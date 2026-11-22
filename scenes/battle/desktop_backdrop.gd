class_name DesktopBackdrop
extends Control

# DesktopBackdrop: calm dark ambient wallpaper. Only soft animated glow blobs
# and subtle circuit traces are drawn behind the tactical grid.

var _time: float = 0.0

func _ready() -> void:
	custom_minimum_size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	_time += delta
	queue_redraw()

func _draw() -> void:
	var vp := size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1280, 720)

	VisualThemeLib.draw_round_rect_gradient(
		self,
		Rect2(Vector2.ZERO, vp),
		0.0,
		VisualThemeLib.BG_MID,
		VisualThemeLib.BG_DEEP
	)

	_draw_ambient_blobs(vp)
	_draw_circuit_traces(vp)

func _draw_ambient_blobs(vp: Vector2) -> void:
	var t := _time
	var blobs: Array[Dictionary] = [
		{
			"center": Vector2(vp.x * 0.12 + sin(t * 0.17) * 22.0, vp.y * 0.24 + cos(t * 0.13) * 18.0),
			"radius": 210.0,
			"color": VisualThemeLib.with_alpha(VisualThemeLib.BLUE, 0.13)
		},
		{
			"center": Vector2(vp.x * 0.84 + cos(t * 0.11) * 26.0, vp.y * 0.20 + sin(t * 0.15) * 16.0),
			"radius": 240.0,
			"color": VisualThemeLib.with_alpha(VisualThemeLib.PURPLE, 0.12)
		},
		{
			"center": Vector2(vp.x * 0.52 + sin(t * 0.09) * 30.0, vp.y * 0.92 + cos(t * 0.12) * 14.0),
			"radius": 270.0,
			"color": VisualThemeLib.with_alpha(VisualThemeLib.CYAN, 0.09)
		},
		{
			"center": Vector2(vp.x * 0.93 + cos(t * 0.15) * 18.0, vp.y * 0.78 + sin(t * 0.10) * 20.0),
			"radius": 190.0,
			"color": VisualThemeLib.with_alpha(VisualThemeLib.PINK, 0.09)
		}
	]

	for blob in blobs:
		var center: Vector2 = blob["center"]
		var radius: float = blob["radius"]
		var color: Color = blob["color"]
		VisualThemeLib.draw_glow(self, center, radius, color, 12, 1.0)

func _draw_circuit_traces(vp: Vector2) -> void:
	var traces: Array[Dictionary] = [
		{
			"points": PackedVector2Array([
				Vector2(0.0, vp.y * 0.14),
				Vector2(vp.x * 0.16, vp.y * 0.14),
				Vector2(vp.x * 0.16, vp.y * 0.28),
				Vector2(vp.x * 0.30, vp.y * 0.28)
			]),
			"color": VisualThemeLib.CYAN,
			"phase": 0.0
		},
		{
			"points": PackedVector2Array([
				Vector2(0.0, vp.y * 0.58),
				Vector2(vp.x * 0.10, vp.y * 0.58),
				Vector2(vp.x * 0.10, vp.y * 0.78),
				Vector2(vp.x * 0.22, vp.y * 0.78)
			]),
			"color": VisualThemeLib.BLUE,
			"phase": 0.22
		},
		{
			"points": PackedVector2Array([
				Vector2(vp.x * 0.05, vp.y),
				Vector2(vp.x * 0.05, vp.y * 0.90),
				Vector2(vp.x * 0.24, vp.y * 0.90),
				Vector2(vp.x * 0.24, vp.y * 0.98)
			]),
			"color": VisualThemeLib.PURPLE,
			"phase": 0.44
		},
		{
			"points": PackedVector2Array([
				Vector2(vp.x, vp.y * 0.12),
				Vector2(vp.x * 0.86, vp.y * 0.12),
				Vector2(vp.x * 0.86, vp.y * 0.26),
				Vector2(vp.x * 0.72, vp.y * 0.26)
			]),
			"color": VisualThemeLib.CYAN,
			"phase": 0.61
		},
		{
			"points": PackedVector2Array([
				Vector2(vp.x, vp.y * 0.55),
				Vector2(vp.x * 0.91, vp.y * 0.55),
				Vector2(vp.x * 0.91, vp.y * 0.76),
				Vector2(vp.x * 0.78, vp.y * 0.76)
			]),
			"color": VisualThemeLib.PINK,
			"phase": 0.78
		},
		{
			"points": PackedVector2Array([
				Vector2(vp.x * 0.95, vp.y),
				Vector2(vp.x * 0.95, vp.y * 0.90),
				Vector2(vp.x * 0.74, vp.y * 0.90),
				Vector2(vp.x * 0.74, vp.y * 0.97)
			]),
			"color": VisualThemeLib.BLUE,
			"phase": 0.90
		}
	]

	for trace in traces:
		var points: PackedVector2Array = trace["points"]
		var accent: Color = trace["color"]
		var phase: float = trace["phase"]
		_draw_trace(points, accent, phase)

func _draw_trace(points: PackedVector2Array, accent: Color, phase: float) -> void:
	if points.size() < 2:
		return

	draw_polyline(points, VisualThemeLib.with_alpha(accent, 0.09), 1.2, true)
	for p in points:
		draw_circle(p, 1.8, VisualThemeLib.with_alpha(accent, 0.20))

	var progress := fmod(_time * 0.09 + phase, 1.0)
	var head := _point_on_polyline(points, progress)
	var tail := _point_on_polyline(points, maxf(0.0, progress - 0.09))
	draw_line(tail, head, VisualThemeLib.with_alpha(accent, 0.42), 2.0, true)
	draw_circle(head, 2.4, VisualThemeLib.with_alpha(accent, 0.55))

func _point_on_polyline(points: PackedVector2Array, t: float) -> Vector2:
	if points.is_empty():
		return Vector2.ZERO
	if points.size() == 1:
		return points[0]

	var total := 0.0
	for i in range(points.size() - 1):
		total += points[i].distance_to(points[i + 1])
	if total <= 0.0:
		return points[0]

	var target := clampf(t, 0.0, 1.0) * total
	for i in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		var segment := a.distance_to(b)
		if segment <= 0.0:
			continue
		if target <= segment:
			return a.lerp(b, target / segment)
		target -= segment

	return points[points.size() - 1]
