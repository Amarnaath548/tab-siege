class_name VisualThemeLib
extends Node

# Central dark glassmorphic theme for Tab-Fold Tactics.
# Colors and helpers are shared by the backdrop, grid, tiles, and tabs so the
# whole battle screen stays visually consistent.

# --- Palette -----------------------------------------------------------------

const BG_DEEP: Color = Color(0.027, 0.039, 0.078, 1.0)        # #070A14
const BG_MID: Color = Color(0.043, 0.063, 0.118, 1.0)         # #0B101E
const BG_PANEL: Color = Color(0.071, 0.098, 0.165, 0.92)      # #12192A
const BG_PANEL_LIGHT: Color = Color(0.094, 0.125, 0.204, 0.88) # #18203A

const GLASS_FILL: Color = Color(0.078, 0.106, 0.180, 0.74)    # #141B2E
const GLASS_FILL_HI: Color = Color(0.118, 0.153, 0.243, 0.84) # #1E273E
const BORDER_SOFT: Color = Color(0.47, 0.60, 0.86, 0.20)
const BORDER_STRONG: Color = Color(0.55, 0.72, 1.0, 0.42)
const HIGHLIGHT: Color = Color(1.0, 1.0, 1.0, 0.10)
const SHADOW: Color = Color(0.0, 0.0, 0.0, 0.42)

const TEXT_PRIMARY: Color = Color(0.918, 0.949, 1.0, 1.0)
const TEXT_SECONDARY: Color = Color(0.65, 0.72, 0.86, 1.0)
const TEXT_MUTED: Color = Color(0.43, 0.50, 0.65, 1.0)

const CYAN: Color = Color(0.239, 0.851, 0.941, 1.0)   # #3DD9F0
const BLUE: Color = Color(0.298, 0.498, 1.0, 1.0)     # #4C7FFF
const PURPLE: Color = Color(0.608, 0.412, 1.0, 1.0)   # #9B6CFF
const PINK: Color = Color(1.0, 0.361, 0.541, 1.0)     # #FF5C8A
const GREEN: Color = Color(0.298, 0.878, 0.702, 1.0)  # #4CE0B3
const AMBER: Color = Color(1.0, 0.776, 0.361, 1.0)    # #FFC65C
const GOLD: Color = AMBER                              # Focus accent alias
const CRIMSON: Color = PINK                            # Rival accent alias
const EMERALD: Color = GREEN                           # L-shape regeneration alias

# --- Fonts -------------------------------------------------------------------

static var ui_font: SystemFont = null
static var mono_font: SystemFont = null

func _ready() -> void:
	setup_fallback_font()

static func setup_fallback_font() -> void:
	if ui_font == null:
		ui_font = SystemFont.new()
		ui_font.font_names = PackedStringArray([
			"Segoe UI",
			"Segoe UI Variable",
			"Arial",
			"sans-serif"
		])
		ui_font.font_weight = 400

	if mono_font == null:
		mono_font = SystemFont.new()
		mono_font.font_names = PackedStringArray([
			"Consolas",
			"Cascadia Mono",
			"Courier New",
			"monospace"
		])
		mono_font.font_weight = 400

	ThemeDB.fallback_font = ui_font
	ThemeDB.fallback_font_size = 14

static func ui_text_font() -> Font:
	if ui_font == null:
		setup_fallback_font()
	return ui_font if ui_font != null else ThemeDB.fallback_font

static func mono_text_font() -> Font:
	if mono_font == null:
		setup_fallback_font()
	return mono_font if mono_font != null else ThemeDB.fallback_font

# --- Color helpers -----------------------------------------------------------

static func with_alpha(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, clampf(alpha, 0.0, 1.0))

# --- Control / panel helpers -------------------------------------------------

static func glass_stylebox(
	bg: Color = GLASS_FILL,
	border: Color = BORDER_SOFT,
	radius: int = 12,
	border_width: int = 1
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.border_width_left = border_width
	sb.border_width_top = border_width
	sb.border_width_right = border_width
	sb.border_width_bottom = border_width
	sb.content_margin_left = 12.0
	sb.content_margin_top = 8.0
	sb.content_margin_right = 12.0
	sb.content_margin_bottom = 8.0
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 0.75
	sb.shadow_color = SHADOW
	sb.shadow_offset = Vector2(0.0, 4.0)
	sb.shadow_size = 10
	return sb

# --- Canvas drawing helpers --------------------------------------------------

static func rounded_rect_points(rect: Rect2, radius: float, steps: int = 5) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var w := maxf(rect.size.x, 0.0)
	var h := maxf(rect.size.y, 0.0)
	var r := clampf(radius, 0.0, minf(w, h) * 0.5)
	var segments := maxi(steps, 1)

	if r <= 0.001:
		pts.append(rect.position)
		pts.append(rect.position + Vector2(w, 0.0))
		pts.append(rect.position + Vector2(w, h))
		pts.append(rect.position + Vector2(0.0, h))
		return pts

	var tl := rect.position + Vector2(r, r)
	var tab_rect := rect.position + Vector2(w - r, r)
	var br := rect.position + Vector2(w - r, h - r)
	var bl := rect.position + Vector2(r, h - r)

	# Screen coordinates have Y pointing down, so these arcs run clockwise.
	var corners := [
		[tl, PI, PI * 1.5],
		[tab_rect, PI * 1.5, PI * 2.0],
		[br, 0.0, PI * 0.5],
		[bl, PI * 0.5, PI]
	]

	for corner in corners:
		var center: Vector2 = corner[0]
		var from_angle: float = corner[1]
		var to_angle: float = corner[2]
		for i in range(segments + 1):
			var angle := lerpf(from_angle, to_angle, float(i) / float(segments))
			pts.append(center + Vector2(cos(angle), sin(angle)) * r)

	return pts

static func draw_round_rect(canvas: CanvasItem, rect: Rect2, radius: float, color: Color) -> void:
	canvas.draw_colored_polygon(rounded_rect_points(rect, radius), color)

static func draw_round_rect_gradient(
	canvas: CanvasItem,
	rect: Rect2,
	radius: float,
	top_color: Color,
	bottom_color: Color
) -> void:
	var pts := rounded_rect_points(rect, radius)
	var colors := PackedColorArray()
	var h := maxf(rect.size.y, 0.001)
	for p in pts:
		var t := clampf((p.y - rect.position.y) / h, 0.0, 1.0)
		colors.append(top_color.lerp(bottom_color, t))
	canvas.draw_polygon(pts, colors)

static func draw_round_rect_outline(
	canvas: CanvasItem,
	rect: Rect2,
	radius: float,
	color: Color,
	width: float = 1.0
) -> void:
	var pts := rounded_rect_points(rect, radius)
	for i in range(pts.size()):
		canvas.draw_line(pts[i], pts[(i + 1) % pts.size()], color, width, true)

static func draw_soft_shadow(
	canvas: CanvasItem,
	rect: Rect2,
	radius: float,
	color: Color = SHADOW,
	spread: float = 10.0,
	layers: int = 5
) -> void:
	var count := maxi(layers, 1)
	for i in range(count):
		var t := float(i) / float(maxi(count - 1, 1))
		var grow := spread * (1.0 - t)
		var alpha := color.a * lerpf(0.35, 0.9, t) / float(count)
		var shadow_rect := Rect2(
			rect.position + Vector2(0.0, 3.0) - Vector2(grow, grow),
			rect.size + Vector2(grow * 2.0, grow * 2.0)
		)
		draw_round_rect(canvas, shadow_rect, radius + grow, with_alpha(color, alpha))

static func draw_glow(
	canvas: CanvasItem,
	center: Vector2,
	radius: float,
	color: Color,
	layers: int = 10,
	strength: float = 1.0
) -> void:
	var count := maxi(layers, 1)
	# Draw the widest, faintest ring first so the bright core stays soft.
	for i in range(count - 1, -1, -1):
		var t := float(i) / float(maxi(count - 1, 1)) # 0 = core, 1 = edge
		var r := radius * lerpf(0.18, 1.0, t)
		var alpha := color.a * strength * lerpf(0.45, 0.02, t)
		canvas.draw_circle(center, r, with_alpha(color, alpha))
