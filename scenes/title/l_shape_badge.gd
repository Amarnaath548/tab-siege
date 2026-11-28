class_name TitleLShapeBadge
extends Control

# Animated L-tromino badge used on the title card. The corner cell pulses to
# suggest the live Triangulation Hold happening in the background skirmish.

var _elapsed: float = 0.0

func _process(delta: float) -> void:
	_elapsed += delta
	queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var cell: float = minf(size.x, size.y) * 0.24
	var corner := center + Vector2(-cell * 0.45, -cell * 0.45)
	var arm_x := corner + Vector2(cell * 1.15, 0.0)
	var arm_y := corner + Vector2(0.0, cell * 1.15)
	var pulse: float = (sin(_elapsed * 3.4) + 1.0) * 0.5

	VisualThemeLib.draw_glow(
		self, corner, cell * (1.25 + pulse * 0.35),
		VisualThemeLib.with_alpha(VisualThemeLib.GREEN, 0.30 + pulse * 0.28), 8, 1.0
	)

	var cells := [
		[corner, VisualThemeLib.GREEN],
		[arm_x, VisualThemeLib.CYAN],
		[arm_y, VisualThemeLib.BLUE]
	]
	for entry in cells:
		var p: Vector2 = entry[0]
		var color: Color = entry[1]
		var rect := Rect2(p - Vector2(cell, cell) * 0.5, Vector2(cell, cell))
		VisualThemeLib.draw_round_rect(
			self, rect.grow(2.0), 4.0,
			VisualThemeLib.with_alpha(color, 0.16)
		)
		VisualThemeLib.draw_round_rect(self, rect, 4.0, color)
		VisualThemeLib.draw_round_rect_outline(
			self, rect, 4.0,
			VisualThemeLib.with_alpha(VisualThemeLib.TEXT_PRIMARY, 0.72), 1.0
		)
