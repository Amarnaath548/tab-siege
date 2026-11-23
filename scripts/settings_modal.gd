class_name SettingsModal
extends CanvasLayer

# Pause-safe settings overlay. Owned by MainController so a single instance
# serves both the battle and the Bookmark Atlas. When opened during a match the
# scene tree is paused and this layer keeps PROCESS_MODE_ALWAYS so the sliders,
# toggles and Resume/Quit buttons remain interactive.

signal resume_requested()
signal quit_requested()

@onready var panel: PanelContainer = $Panel
@onready var title_label: Label = $Panel/VBox/Title
@onready var subtitle_label: Label = $Panel/VBox/Subtitle
@onready var master_slider: HSlider = $Panel/VBox/MasterRow/MasterSlider
@onready var master_value: Label = $Panel/VBox/MasterRow/MasterValue
@onready var sfx_slider: HSlider = $Panel/VBox/SfxRow/SfxSlider
@onready var sfx_value: Label = $Panel/VBox/SfxRow/SfxValue
@onready var shake_check: CheckButton = $Panel/VBox/ShakeCheck
@onready var fullscreen_check: CheckButton = $Panel/VBox/FullscreenCheck
@onready var colorblind_check: CheckButton = $Panel/VBox/ColorblindCheck
@onready var resume_btn: Button = $Panel/VBox/BtnHBox/ResumeBtn
@onready var quit_btn: Button = $Panel/VBox/BtnHBox/QuitBtn

var _from_battle: bool = false
var _syncing: bool = false

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_apply_theme()
	_wire_controls()
	_sync_from_settings()

func _apply_theme() -> void:
	var panel_style := VisualThemeLib.glass_stylebox(
		VisualThemeLib.with_alpha(VisualThemeLib.GLASS_FILL_HI, 0.98),
		VisualThemeLib.with_alpha(VisualThemeLib.BORDER_STRONG, 0.52),
		14, 1
	)
	panel_style.content_margin_left = 22.0
	panel_style.content_margin_top = 18.0
	panel_style.content_margin_right = 22.0
	panel_style.content_margin_bottom = 18.0
	panel_style.shadow_color = VisualThemeLib.with_alpha(VisualThemeLib.CYAN, 0.22)
	panel_style.shadow_size = 22
	panel.add_theme_stylebox_override("panel", panel_style)

	title_label.add_theme_font_override("font", VisualThemeLib.mono_text_font())
	title_label.add_theme_font_size_override("font_size", 22)
	title_label.add_theme_color_override("font_color", VisualThemeLib.TEXT_PRIMARY)

	subtitle_label.add_theme_font_override("font", VisualThemeLib.ui_text_font())
	subtitle_label.add_theme_font_size_override("font_size", 12)
	subtitle_label.add_theme_color_override("font_color", VisualThemeLib.TEXT_MUTED)

	for path in [
		"MasterRow/MasterLabel",
		"SfxRow/SfxLabel"
	]:
		var label := get_node_or_null("Panel/VBox/" + path) as Label
		if label:
			label.add_theme_font_override("font", VisualThemeLib.ui_text_font())
			label.add_theme_font_size_override("font_size", 14)
			label.add_theme_color_override("font_color", VisualThemeLib.TEXT_SECONDARY)

	for value_label in [master_value, sfx_value]:
		value_label.add_theme_font_override("font", VisualThemeLib.mono_text_font())
		value_label.add_theme_font_size_override("font_size", 13)
		value_label.add_theme_color_override("font_color", VisualThemeLib.CYAN)

	for check in [shake_check, fullscreen_check, colorblind_check]:
		check.add_theme_font_override("font", VisualThemeLib.ui_text_font())
		check.add_theme_font_size_override("font_size", 14)
		check.add_theme_color_override("font_color", VisualThemeLib.TEXT_PRIMARY)

	_style_button(resume_btn, VisualThemeLib.GREEN)
	_style_button(quit_btn, VisualThemeLib.PINK)

func _style_button(btn: Button, accent: Color) -> void:
	var normal := VisualThemeLib.glass_stylebox(
		VisualThemeLib.with_alpha(accent, 0.22),
		VisualThemeLib.with_alpha(accent, 0.80),
		10, 1
	)
	normal.content_margin_left = 14.0
	normal.content_margin_right = 14.0
	normal.content_margin_top = 6.0
	normal.content_margin_bottom = 6.0
	normal.shadow_color = VisualThemeLib.with_alpha(accent, 0.24)
	normal.shadow_size = 10

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = VisualThemeLib.with_alpha(accent, 0.38)
	hover.shadow_size = 14

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = VisualThemeLib.with_alpha(accent, 0.50)
	pressed.shadow_offset = Vector2(0.0, 2.0)
	pressed.shadow_size = 4

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_font_override("font", VisualThemeLib.ui_text_font())
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", VisualThemeLib.TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)

func _wire_controls() -> void:
	master_slider.min_value = 0.0
	master_slider.max_value = 100.0
	master_slider.step = 1.0
	sfx_slider.min_value = 0.0
	sfx_slider.max_value = 100.0
	sfx_slider.step = 1.0

	master_slider.value_changed.connect(_on_master_changed)
	sfx_slider.value_changed.connect(_on_sfx_changed)
	shake_check.toggled.connect(_on_check_toggled.bind("screen_shake"))
	fullscreen_check.toggled.connect(_on_check_toggled.bind("fullscreen"))
	colorblind_check.toggled.connect(_on_check_toggled.bind("colorblind_shapes"))
	resume_btn.pressed.connect(_on_resume_pressed)
	quit_btn.pressed.connect(_on_quit_pressed)

func _sync_from_settings() -> void:
	_syncing = true
	master_slider.value = float(GameData.settings.get("master_volume", 1.0)) * 100.0
	sfx_slider.value = float(GameData.settings.get("sfx_volume", 1.0)) * 100.0
	shake_check.set_pressed(bool(GameData.settings.get("screen_shake", true)))
	fullscreen_check.set_pressed(bool(GameData.settings.get("fullscreen", false)))
	colorblind_check.set_pressed(bool(GameData.settings.get("colorblind_shapes", false)))
	_syncing = false
	_sync_value_labels()

func _sync_value_labels() -> void:
	master_value.text = "%d%%" % int(round(master_slider.value))
	sfx_value.text = "%d%%" % int(round(sfx_slider.value))

func open(from_battle: bool = true) -> void:
	_from_battle = from_battle
	_sync_from_settings()
	visible = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	quit_btn.visible = from_battle
	resume_btn.text = "RESUME" if from_battle else "CLOSE"
	# Pause the live match first; this layer keeps processing via ALWAYS mode.
	if from_battle and get_tree() != null and not get_tree().paused:
		get_tree().paused = true
	if get_viewport() != null:
		resume_btn.grab_focus()

func close() -> void:
	visible = false
	if _from_battle and get_tree() != null and get_tree().paused:
		get_tree().paused = false
	process_mode = Node.PROCESS_MODE_INHERIT

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_on_resume_pressed()

func _on_master_changed(value: float) -> void:
	if _syncing:
		return
	GameData.set_setting("master_volume", value / 100.0)
	_sync_value_labels()

func _on_sfx_changed(value: float) -> void:
	if _syncing:
		return
	GameData.set_setting("sfx_volume", value / 100.0)
	_sync_value_labels()

func _on_check_toggled(key: String, pressed: bool) -> void:
	if _syncing:
		return
	GameData.set_setting(key, pressed)
	AudioSynth.play_click()

func _on_resume_pressed() -> void:
	AudioSynth.play_click()
	close()
	resume_requested.emit()

func _on_quit_pressed() -> void:
	AudioSynth.play_click()
	close()
	quit_requested.emit()
