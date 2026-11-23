class_name BookmarkAtlas
extends Control

# Bookmark Atlas Progression Menu:
# Dark navy glass cards for the 4 upgrade branches and an emerald-glowing
# ENTER BATTLE launch button.

signal start_battle_requested()
signal settings_requested()

@onready var pins_label: Label = $VBox/TopBar/PinsLabel
@onready var settings_btn: Button = $VBox/TopBar/SettingsBtn
@onready var stages_container: HBoxContainer = $VBox/StageSelector
@onready var cards_container: HBoxContainer = $VBox/CardsContainer
@onready var launch_btn: Button = $VBox/BottomBar/LaunchBtn
@onready var stats_label: Label = $VBox/BottomBar/StatsLabel

var card_ui_map: Dictionary = {}

func _ready() -> void:
	_apply_scene_theme()
	launch_btn.pressed.connect(func(): start_battle_requested.emit())
	settings_btn.pressed.connect(func(): settings_requested.emit())
	settings_btn.tooltip_text = "Audio, display and accessibility settings [ESC in battle]"
	_style_upgrade_button(settings_btn, true, VisualThemeLib.BLUE)
	_render_atlas()

func _apply_scene_theme() -> void:
	var title := get_node_or_null("VBox/TopBar/Title") as Label
	if title != null:
		title.add_theme_font_override("font", VisualThemeLib.ui_text_font())
		title.add_theme_color_override("font_color", VisualThemeLib.TEXT_PRIMARY)
	pins_label.add_theme_font_override("font", VisualThemeLib.mono_text_font())
	pins_label.add_theme_color_override("font_color", VisualThemeLib.AMBER)
	stats_label.add_theme_font_override("font", VisualThemeLib.ui_text_font())
	stats_label.add_theme_color_override("font_color", VisualThemeLib.TEXT_SECONDARY)
	_style_launch_button()

func _style_launch_button() -> void:
	var normal := VisualThemeLib.glass_stylebox(
		VisualThemeLib.with_alpha(VisualThemeLib.GREEN, 0.26),
		VisualThemeLib.GREEN, 10, 1
	)
	normal.content_margin_left = 18.0
	normal.content_margin_right = 18.0
	normal.content_margin_top = 8.0
	normal.content_margin_bottom = 8.0
	normal.shadow_color = VisualThemeLib.with_alpha(VisualThemeLib.GREEN, 0.42)
	normal.shadow_offset = Vector2(0.0, 5.0)
	normal.shadow_size = 14

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = VisualThemeLib.with_alpha(VisualThemeLib.GREEN, 0.42)
	hover.border_color = VisualThemeLib.with_alpha(Color.WHITE, 0.92)
	hover.shadow_color = VisualThemeLib.with_alpha(VisualThemeLib.GREEN, 0.65)
	hover.shadow_size = 20

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = VisualThemeLib.with_alpha(VisualThemeLib.GREEN, 0.52)
	pressed.shadow_offset = Vector2(0.0, 2.0)
	pressed.shadow_size = 8

	launch_btn.add_theme_stylebox_override("normal", normal)
	launch_btn.add_theme_stylebox_override("hover", hover)
	launch_btn.add_theme_stylebox_override("pressed", pressed)
	launch_btn.add_theme_font_override("font", VisualThemeLib.ui_text_font())
	launch_btn.add_theme_font_size_override("font_size", 17)
	launch_btn.add_theme_color_override("font_color", Color.WHITE)
	launch_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	launch_btn.pivot_offset = launch_btn.size * 0.5
	launch_btn.mouse_entered.connect(func(): _tween_launch_hover(true))
	launch_btn.mouse_exited.connect(func(): _tween_launch_hover(false))

func _tween_launch_hover(hovering: bool) -> void:
	launch_btn.pivot_offset = launch_btn.size * 0.5
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(
		launch_btn, "scale",
		Vector2(1.02, 1.02) if hovering else Vector2.ONE,
		0.12
	)

func _render_atlas() -> void:
	pins_label.text = "PINS: %d" % GameData.pins
	stats_label.text = "Battles Won: %d / %d" % [GameData.battles_won, GameData.battles_played]
	_render_stage_selector()

	for child in cards_container.get_children():
		child.queue_free()
	card_ui_map.clear()

	for up_id in GameData.UPGRADE_DEFS.keys():
		var def: Dictionary = GameData.UPGRADE_DEFS[up_id]
		var cur_lvl: int = GameData.upgrades.get(up_id, 0)
		var max_lvl: int = def["max_level"]

		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(260, 380)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		# Dark navy glass card with subtle cyan-tinted edge and soft shadow.
		var card_style := VisualThemeLib.glass_stylebox(
			VisualThemeLib.with_alpha(VisualThemeLib.GLASS_FILL, 0.92),
			VisualThemeLib.with_alpha(VisualThemeLib.BORDER_SOFT, 0.42), 10, 1
		)
		card_style.content_margin_left = 16.0
		card_style.content_margin_top = 16.0
		card_style.content_margin_right = 16.0
		card_style.content_margin_bottom = 16.0
		card_style.shadow_color = VisualThemeLib.with_alpha(VisualThemeLib.CYAN, 0.12)
		card_style.shadow_offset = Vector2(0.0, 6.0)
		card_style.shadow_size = 12
		card.add_theme_stylebox_override("panel", card_style)
		cards_container.add_child(card)

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 12)
		card.add_child(vbox)

		# Header
		var title := Label.new()
		title.text = def["name"]
		title.add_theme_font_override("font", VisualThemeLib.ui_text_font())
		title.add_theme_font_size_override("font_size", 16)
		title.add_theme_color_override("font_color", VisualThemeLib.TEXT_PRIMARY)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(title)

		# Tier indicator
		var tier_label := Label.new()
		tier_label.text = "Level: %d / %d" % [cur_lvl, max_lvl]
		tier_label.add_theme_font_override("font", VisualThemeLib.mono_text_font())
		tier_label.add_theme_color_override("font_color", VisualThemeLib.CYAN)
		tier_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(tier_label)

		# Description
		var desc := Label.new()
		var desc_text := ""
		for i in range(def["descriptions"].size()):
			var prefix := "★ " if i == cur_lvl else "   "
			desc_text += "%s%s\n" % [prefix, def["descriptions"][i]]
		desc.text = desc_text
		desc.add_theme_font_override("font", VisualThemeLib.ui_text_font())
		desc.add_theme_font_size_override("font_size", 11)
		desc.add_theme_color_override("font_color", VisualThemeLib.TEXT_SECONDARY)
		desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vbox.add_child(desc)

		# Upgrade Button
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 42)
		btn.add_theme_font_override("font", VisualThemeLib.ui_text_font())
		btn.add_theme_color_override("font_color", VisualThemeLib.TEXT_PRIMARY)
		if cur_lvl >= max_lvl:
			btn.text = "MAX LEVEL"
			btn.disabled = true
			_style_upgrade_button(btn, false, VisualThemeLib.TEXT_MUTED)
		else:
			var cost: int = def["costs"][cur_lvl]
			btn.text = "UPGRADE (%d PINS)" % cost
			btn.disabled = (GameData.pins < cost)
			_style_upgrade_button(btn, not btn.disabled, VisualThemeLib.GREEN)
			btn.pressed.connect(_on_upgrade_pressed.bind(up_id))
		vbox.add_child(btn)

# Four browser stages with lock badges. Only unlocked stages can be selected.
func _render_stage_selector() -> void:
	for child in stages_container.get_children():
		child.queue_free()

	for i in range(GameData.STAGE_DEFS.size()):
		var def: Dictionary = GameData.STAGE_DEFS[i]
		var locked: bool = i > GameData.unlocked_stage
		var selected: bool = i == GameData.selected_stage
		var badge: String = "🔒 LOCKED" if locked else ("▶ ACTIVE" if selected else "OPEN")
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 46)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = "%s  %s" % [String(def.get("name", "Stage %d" % (i + 1))), badge]
		btn.tooltip_text = "AI strike interval: %.1fs" % float(def.get("ai_strike_interval", 4.5))
		btn.disabled = locked
		var accent: Color = VisualThemeLib.TEXT_MUTED if locked else (
			VisualThemeLib.GREEN if selected else VisualThemeLib.CYAN
		)
		_style_upgrade_button(btn, not locked, accent)
		if not locked:
			btn.pressed.connect(_on_stage_pressed.bind(i))
		stages_container.add_child(btn)

	var selected_def: Dictionary = GameData.get_selected_stage_def()
	launch_btn.tooltip_text = "Launch: %s" % String(selected_def.get("name", "Localhost Sandbox"))

func _on_stage_pressed(stage_index: int) -> void:
	if not GameData.select_stage(stage_index):
		return
	AudioSynth.play_click()
	_render_atlas()

func _style_upgrade_button(btn: Button, enabled: bool, accent: Color) -> void:
	var normal := VisualThemeLib.glass_stylebox(
		VisualThemeLib.with_alpha(accent, 0.22 if enabled else 0.10),
		VisualThemeLib.with_alpha(accent, 0.78 if enabled else 0.28),
		10, 1
	)
	normal.content_margin_left = 10.0
	normal.content_margin_right = 10.0
	normal.content_margin_top = 5.0
	normal.content_margin_bottom = 5.0
	normal.shadow_color = VisualThemeLib.with_alpha(accent, 0.22 if enabled else 0.0)
	normal.shadow_size = 8 if enabled else 0

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = VisualThemeLib.with_alpha(accent, 0.36 if enabled else 0.10)
	hover.shadow_size = 12 if enabled else 0

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = VisualThemeLib.with_alpha(accent, 0.48 if enabled else 0.10)
	pressed.shadow_offset = Vector2(0.0, 2.0)
	pressed.shadow_size = 4 if enabled else 0

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_font_override("font", VisualThemeLib.ui_text_font())
	btn.add_theme_color_override("font_color", VisualThemeLib.TEXT_PRIMARY)
	btn.add_theme_color_override("font_disabled_color", VisualThemeLib.TEXT_MUTED)

func _on_upgrade_pressed(upgrade_id: String) -> void:
	if GameData.purchase_upgrade(upgrade_id):
		AudioSynth.play_merge()
		_render_atlas()