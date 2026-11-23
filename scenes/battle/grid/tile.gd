class_name GridTile
extends Control

# Visual slot for one coordinate cell in the 6x5 Tab Siege grid.

signal tile_clicked(grid_pos: Vector2i)
signal tile_hovered(grid_pos: Vector2i, entered: bool)

enum HighlightState {
	NORMAL,
	HOVER,
	VALID_DROP,
	INVALID_DROP
}

var grid_pos: Vector2i = Vector2i.ZERO
var highlight_state: HighlightState = HighlightState.NORMAL
var occupant_tab: Node = null # Reference to current TabBase if occupied
var is_blocked: bool = false # Stage-locked cell: no tabs, no drops

const COLOR_NORMAL_BG: Color = Color(0.078, 0.106, 0.180, 0.78)
const COLOR_NORMAL_BG_HI: Color = Color(0.118, 0.153, 0.243, 0.84)
const COLOR_NORMAL_BORDER: Color = Color(0.47, 0.60, 0.86, 0.20)

const COLOR_HOVER_BG: Color = Color(0.13, 0.19, 0.31, 0.88)
const COLOR_HOVER_BG_HI: Color = Color(0.18, 0.25, 0.40, 0.92)
const COLOR_HOVER_BORDER: Color = Color(0.55, 0.72, 1.0, 0.55)

const COLOR_VALID_DROP_BG: Color = Color(0.07, 0.20, 0.20, 0.86)
const COLOR_VALID_DROP_BG_HI: Color = Color(0.10, 0.30, 0.28, 0.90)
const COLOR_VALID_DROP_BORDER: Color = Color(0.298, 0.878, 0.702, 0.85)

const COLOR_INVALID_DROP_BG: Color = Color(0.24, 0.08, 0.13, 0.86)
const COLOR_INVALID_DROP_BG_HI: Color = Color(0.33, 0.11, 0.18, 0.90)
const COLOR_INVALID_DROP_BORDER: Color = Color(1.0, 0.361, 0.541, 0.85)

const COLOR_BLOCKED_BG: Color = Color(0.085, 0.055, 0.085, 0.94)
const COLOR_BLOCKED_BG_HI: Color = Color(0.16, 0.07, 0.11, 0.94)
const COLOR_BLOCKED_BORDER: Color = Color(0.72, 0.22, 0.32, 0.78)

func _ready() -> void:
	custom_minimum_size = Vector2(104, 88)
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)

func set_grid_pos(pos: Vector2i) -> void:
	grid_pos = pos
	_update_tooltip()
	queue_redraw()

func set_blocked(blocked: bool) -> void:
	if is_blocked == blocked:
		return
	is_blocked = blocked
	if blocked:
		highlight_state = HighlightState.NORMAL
	_update_tooltip()
	queue_redraw()

func _update_tooltip() -> void:
	tooltip_text = "Grid [%d, %d] // %s" % [
		grid_pos.x, grid_pos.y,
		"LOCKED - unavailable in this stage" if is_blocked else "open"
	]

func set_highlight(state: HighlightState) -> void:
	if highlight_state != state:
		highlight_state = state
		queue_redraw()

func is_empty() -> bool:
	return occupant_tab == null or not is_instance_valid(occupant_tab)

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size).grow(-1.0)
	var bg_top := COLOR_NORMAL_BG_HI
	var bg_bottom := COLOR_NORMAL_BG
	var border_col := COLOR_NORMAL_BORDER
	var border_width: float = 1.0

	match highlight_state:
		HighlightState.HOVER:
			bg_top = COLOR_HOVER_BG_HI
			bg_bottom = COLOR_HOVER_BG
			border_col = COLOR_HOVER_BORDER
			border_width = 1.6
			VisualThemeLib.draw_glow(
				self, rect.get_center(), 30.0,
				VisualThemeLib.with_alpha(VisualThemeLib.BLUE, 0.14), 8, 1.0
			)
		HighlightState.VALID_DROP:
			bg_top = COLOR_VALID_DROP_BG_HI
			bg_bottom = COLOR_VALID_DROP_BG
			border_col = COLOR_VALID_DROP_BORDER
			border_width = 1.8
			VisualThemeLib.draw_glow(
				self, rect.get_center(), 34.0,
				VisualThemeLib.with_alpha(VisualThemeLib.GREEN, 0.18), 9, 1.0
			)
		HighlightState.INVALID_DROP:
			bg_top = COLOR_INVALID_DROP_BG_HI
			bg_bottom = COLOR_INVALID_DROP_BG
			border_col = COLOR_INVALID_DROP_BORDER
			border_width = 1.8

	if is_blocked:
		bg_top = COLOR_BLOCKED_BG_HI
		bg_bottom = COLOR_BLOCKED_BG
		border_col = COLOR_BLOCKED_BORDER
		border_width = 1.6

	VisualThemeLib.draw_round_rect_gradient(self, rect, 10.0, bg_top, bg_bottom)
	draw_line(
		rect.position + Vector2(8.0, 2.0),
		rect.end - Vector2(8.0, 2.0),
		VisualThemeLib.HIGHLIGHT,
		1.0,
		true
	)
	VisualThemeLib.draw_round_rect_outline(self, rect, 10.0, border_col, border_width)

	if is_blocked:
		_draw_locked_overlay(rect)

	# Subtle bracket marks and coordinate label.
	var mark_col := VisualThemeLib.with_alpha(border_col, 0.85)
	draw_line(rect.position + Vector2(8.0, 5.0), rect.position + Vector2(18.0, 5.0), mark_col, 1.0, true)
	draw_line(rect.position + Vector2(5.0, 8.0), rect.position + Vector2(5.0, 18.0), mark_col, 1.0, true)

	var coord_str := "%d,%d" % [grid_pos.x, grid_pos.y]
	draw_string(
		VisualThemeLib.mono_text_font(),
		Vector2(8.0, 15.0),
		coord_str,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		9,
		VisualThemeLib.TEXT_MUTED
	)

	if is_empty() and not is_blocked:
		draw_circle(rect.get_center(), 2.0, VisualThemeLib.with_alpha(border_col, 0.55))

# Dark crimson/slate hatching plus a small padlock makes locked cells read as
# unavailable without relying on color alone.
func _draw_locked_overlay(rect: Rect2) -> void:
	var hatch_col := VisualThemeLib.with_alpha(VisualThemeLib.PINK, 0.24)
	var step: float = 14.0
	var offset: float = -rect.size.y
	while offset < rect.size.x:
		var base_x: float = rect.position.x + offset
		var start_x: float = clampf(base_x, rect.position.x, rect.end.x)
		var end_x: float = clampf(base_x + rect.size.y, rect.position.x, rect.end.x)
		if end_x > start_x:
			var start_y: float = rect.end.y - (start_x - base_x)
			var end_y: float = rect.end.y - (end_x - base_x)
			draw_line(
				Vector2(start_x, start_y), Vector2(end_x, end_y),
				hatch_col, 1.0, true
			)
		offset += step

	var center := rect.get_center()
	var body := Rect2(center + Vector2(-8.0, -2.0), Vector2(16.0, 13.0))
	VisualThemeLib.draw_round_rect(self, body, 3.0, VisualThemeLib.with_alpha(VisualThemeLib.BG_DEEP, 0.92))
	VisualThemeLib.draw_round_rect_outline(self, body, 3.0, VisualThemeLib.with_alpha(VisualThemeLib.PINK, 0.85), 1.2)
	draw_arc(center + Vector2(0.0, -2.0), 5.0, PI, TAU, 14, VisualThemeLib.with_alpha(VisualThemeLib.PINK, 0.85), 1.6, true)
	draw_circle(center + Vector2(0.0, 4.0), 1.6, VisualThemeLib.with_alpha(VisualThemeLib.PINK, 0.95))

func _on_mouse_entered() -> void:
	if not is_blocked and highlight_state == HighlightState.NORMAL:
		set_highlight(HighlightState.HOVER)
	tile_hovered.emit(grid_pos, true)

func _on_mouse_exited() -> void:
	if highlight_state == HighlightState.HOVER:
		set_highlight(HighlightState.NORMAL)
	tile_hovered.emit(grid_pos, false)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		tile_clicked.emit(grid_pos)
