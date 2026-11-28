class_name TitleScreen
extends CanvasLayer

# Frosted-glass title card over a live AI-vs-AI attract skirmish. The Battle
# instance is owned here and torn down when the player launches a session.

signal session_requested()
signal settings_requested()
signal quit_requested()

@onready var battle_host: Node = $BattleHost
@onready var card: PanelContainer = $Overlay/Card
@onready var header: Label = $Overlay/Card/VBox/Header
@onready var subtitle: Label = $Overlay/Card/VBox/Subtitle
@onready var badge_label: Label = $Overlay/Card/VBox/BadgeRow/BadgeLabel
@onready var launch_btn: Button = $Overlay/Card/VBox/Actions/LaunchBtn
@onready var settings_btn: Button = $Overlay/Card/VBox/Actions/SecondaryRow/SettingsBtn
@onready var quit_btn: Button = $Overlay/Card/VBox/Actions/SecondaryRow/QuitBtn
@onready var version_label: Label = $Overlay/Card/VBox/Footer/VersionLabel
@onready var pins_label: Label = $Overlay/Card/VBox/Footer/PinsLabel
@onready var hint_label: Label = $Overlay/Card/VBox/Footer/HintLabel

const BattleScene: PackedScene = preload("res://scenes/battle/battle.tscn")
const VERSION_TAG: String = "v1.0.0"

var _battle: Node = null

func _ready() -> void:
	layer = 0
	_apply_theme()
	_wire_controls()
	_update_pins_label()
	_start_attract_battle()

func _apply_theme() -> void:
	var panel_style := VisualThemeLib.glass_stylebox(
		VisualThemeLib.with_alpha(VisualThemeLib.GLASS_FILL_HI, 0.94),
		VisualThemeLib.with_alpha(VisualThemeLib.BORDER_STRONG, 0.48),
		18, 1
	)
	panel_style.content_margin_left = 30.0
	panel_style.content_margin_right = 30.0
	panel_style.content_margin_top = 24.0
	panel_style.content_margin_bottom = 22.0
	panel_style.shadow_color = VisualThemeLib.with_alpha(VisualThemeLib.CYAN, 0.20)
	panel_style.shadow_size = 28
	card.add_theme_stylebox_override("panel", panel_style)

	header.add_theme_font_override("font", VisualThemeLib.mono_text_font())
	header.add_theme_font_size_override("font_size", 34)
	header.add_theme_color_override("font_color", VisualThemeLib.TEXT_PRIMARY)

	subtitle.add_theme_font_override("font", VisualThemeLib.ui_text_font())
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", VisualThemeLib.TEXT_MUTED)

	badge_label.add_theme_font_override("font", VisualThemeLib.mono_text_font())
	badge_label.add_theme_font_size_override("font_size", 12)
	badge_label.add_theme_color_override("font_color", VisualThemeLib.GREEN)

	var tab_colors := [VisualThemeLib.PINK, VisualThemeLib.AMBER, VisualThemeLib.CYAN]
	var tab_names := ["TabA", "TabB", "TabC"]
	for i in range(tab_names.size()):
		var tab := get_node_or_null("Overlay/Card/VBox/TabStrip/" + tab_names[i]) as PanelContainer
		if tab == null:
			continue
		var accent: Color = tab_colors[i]
		var sb := VisualThemeLib.glass_stylebox(
			VisualThemeLib.with_alpha(accent, 0.18),
			VisualThemeLib.with_alpha(accent, 0.55),
			8, 1
		)
		sb.content_margin_left = 14.0
		sb.content_margin_right = 14.0
		sb.content_margin_top = 5.0
		sb.content_margin_bottom = 5.0
		tab.add_theme_stylebox_override("panel", sb)
		var label := tab.get_child(0) as Label
		if label:
			label.add_theme_font_override("font", VisualThemeLib.ui_text_font())
			label.add_theme_font_size_override("font_size", 11)
			label.add_theme_color_override("font_color", VisualThemeLib.TEXT_SECONDARY)

	_style_button(launch_btn, VisualThemeLib.GREEN)
	_style_button(settings_btn, VisualThemeLib.BLUE)
	_style_button(quit_btn, VisualThemeLib.PINK)
	quit_btn.visible = not OS.has_feature("web")

	for label in [version_label, pins_label, hint_label]:
		label.add_theme_font_override("font", VisualThemeLib.ui_text_font())
		label.add_theme_font_size_override("font_size", 11)
		label.add_theme_color_override("font_color", VisualThemeLib.TEXT_MUTED)
	pins_label.add_theme_color_override("font_color", VisualThemeLib.CYAN)

func _style_button(btn: Button, accent: Color) -> void:
	var normal := VisualThemeLib.glass_stylebox(
		VisualThemeLib.with_alpha(accent, 0.22),
		VisualThemeLib.with_alpha(accent, 0.82),
		10, 1
	)
	normal.content_margin_left = 18.0
	normal.content_margin_right = 18.0
	normal.content_margin_top = 8.0
	normal.content_margin_bottom = 8.0
	normal.shadow_color = VisualThemeLib.with_alpha(accent, 0.22)
	normal.shadow_size = 14

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = VisualThemeLib.with_alpha(accent, 0.38)

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = VisualThemeLib.with_alpha(accent, 0.52)
	pressed.shadow_offset = Vector2(0.0, 2.0)
	pressed.shadow_size = 5

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_font_override("font", VisualThemeLib.mono_text_font())
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", VisualThemeLib.TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)

func _wire_controls() -> void:
	launch_btn.pressed.connect(func():
		AudioSynth.play_click()
		_cleanup_attract()
		session_requested.emit()
	)
	settings_btn.pressed.connect(func():
		AudioSynth.play_click()
		settings_requested.emit()
	)
	quit_btn.pressed.connect(func():
		AudioSynth.play_click()
		quit_requested.emit()
	)
	if GameData.has_signal("pins_updated") and not GameData.pins_updated.is_connected(_on_pins_updated):
		GameData.pins_updated.connect(_on_pins_updated)

func _on_pins_updated(_new_amount: int) -> void:
	_update_pins_label()

func _update_pins_label() -> void:
	pins_label.text = "PINS: %d" % int(GameData.pins)
	version_label.text = VERSION_TAG
	hint_label.text = "B build  /  SPACE strike  /  ESC settings"

func _start_attract_battle() -> void:
	_battle = BattleScene.instantiate()
	_battle.set("start_in_attract_mode", true)
	battle_host.add_child(_battle)

func _cleanup_attract() -> void:
	if GameData.has_signal("pins_updated") and GameData.pins_updated.is_connected(_on_pins_updated):
		GameData.pins_updated.disconnect(_on_pins_updated)
	if _battle != null and is_instance_valid(_battle):
		if _battle.has_method("stop_attract_mode"):
			_battle.stop_attract_mode()
		_battle.queue_free()
		_battle = null
