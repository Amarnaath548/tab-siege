class_name TitleVignette
extends Control

# Lightweight vignette for the attract-mode title screen. Layered translucent
# rounded outlines darken the edges without a shader, so WebGL exports stay
# compatible with the GL Compatibility renderer.

func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return

	var layers: int = 7
	for i in range(layers):
		var t: float = float(i) / float(maxi(layers - 1, 1))
		var inset := Vector2(size.x * 0.085 * t, size.y * 0.085 * t)
		var rect := Rect2(inset, size - inset * 2.0)
		var alpha: float = lerpf(0.085, 0.0, t)
		var width: float = lerpf(38.0, 10.0, t)
		VisualThemeLib.draw_round_rect_outline(
			self, rect, lerpf(44.0, 18.0, t),
			Color(0.0, 0.0, 0.0, alpha), width
		)
