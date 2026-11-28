class_name BookmarkAtlas
extends Control

# Bookmark Atlas Progression Menu:
# Dark navy glass cards for the 4 upgrade branches and an emerald-glowing
# ENTER BATTLE launch button.

signal start_battle_requested()
signal start_endless_requested()
signal settings_requested()

@onready var pins_label: Label = $VBox/TopBar/PinsLabel
@onready var settings_btn: Button = $VBox/TopBar/SettingsBtn
@onready var stages_container: HBoxContainer = $VBox/StageSelector
@onready var cards_container: HBoxContainer = $VBox/CardsContainer
@onready var launch_btn: Button = $VBox/BottomBar/LaunchBtn
@onready var stats_label: Label = $VBox/BottomBar/StatsLabel

var card_ui_map: Dictionary = {}

var endless_btn: Button = null
var leaderboard_container: VBoxContainer = null

func _ready() -> void:
	_apply_scene_theme()
	launch_btn.pressed.connect(func(): start_battle_requested.emit())
	settings_btn.pressed.connect(func(): settings_requested.emit())
	settings_btn.tooltip_text = "Audio, display and accessibility settings [ESC in battle]"
	_style_upgrade_button(settings_btn, true, VisualThemeLib.BLUE)
	_create_trophy_button()
	_create_endless_button()
	_create_leaderboard_panel()
	_create_archetype_section()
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

func _create_endless_button() -> void:
	endless_btn = Button.new()
	endless_btn.custom_minimum_size = Vector2(200, 46)
	endless_btn.text = "ENDLESS STRESS-TEST"
	endless_btn.tooltip_text = "Survive escalating waves in an endless stress-test"
	var normal := VisualThemeLib.glass_stylebox(
		VisualThemeLib.with_alpha(VisualThemeLib.AMBER, 0.24),
		VisualThemeLib.CRIMSON, 10, 1
	)
	normal.content_margin_left = 16.0
	normal.content_margin_right = 16.0
	normal.content_margin_top = 8.0
	normal.content_margin_bottom = 8.0
	normal.shadow_color = VisualThemeLib.with_alpha(VisualThemeLib.AMBER, 0.32)
	normal.shadow_offset = Vector2(0.0, 5.0)
	normal.shadow_size = 12
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = VisualThemeLib.with_alpha(VisualThemeLib.AMBER, 0.40)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = VisualThemeLib.with_alpha(VisualThemeLib.AMBER, 0.52)
	pressed.shadow_offset = Vector2(0.0, 2.0)
	pressed.shadow_size = 6
	endless_btn.add_theme_stylebox_override("normal", normal)
	endless_btn.add_theme_stylebox_override("hover", hover)
	endless_btn.add_theme_stylebox_override("pressed", pressed)
	endless_btn.add_theme_font_override("font", VisualThemeLib.ui_text_font())
	endless_btn.add_theme_font_size_override("font_size", 15)
	endless_btn.add_theme_color_override("font_color", Color.WHITE)
	endless_btn.pressed.connect(func(): start_endless_requested.emit())
	# Place it in the BottomBar before the spacer.
	var bottom_bar := get_node_or_null("VBox/BottomBar")
	if bottom_bar:
		bottom_bar.add_child(endless_btn)
		# Move before spacer: reorder by removing and re-inserting before spacer.
		var spacer := bottom_bar.get_node_or_null("Spacer")
		if spacer:
			bottom_bar.move_child(endless_btn, spacer.get_index())

func _create_leaderboard_panel() -> void:
	leaderboard_container = VBoxContainer.new()
	leaderboard_container.custom_minimum_size = Vector2(0, 96)
	leaderboard_container.add_theme_constant_override("separation", 4)
	# Glass panel styling via a wrapping panel.
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 96)
	var sb := VisualThemeLib.glass_stylebox(
		VisualThemeLib.with_alpha(VisualThemeLib.GLASS_FILL, 0.88),
		VisualThemeLib.with_alpha(VisualThemeLib.AMBER, 0.42), 10, 1
	)
	sb.content_margin_left = 12.0
	sb.content_margin_top = 8.0
	sb.content_margin_right = 12.0
	sb.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override("panel", sb)
	var title := Label.new()
	title.text = "TOP 5 ENDLESS STRESS-TEST"
	title.add_theme_font_override("font", VisualThemeLib.mono_text_font())
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", VisualThemeLib.AMBER)
	panel.add_child(title)
	panel.add_child(leaderboard_container)
	# Insert before BottomBar.
	var vbox := get_node_or_null("VBox")
	var bottom_bar := get_node_or_null("VBox/BottomBar")
	if vbox and bottom_bar:
		vbox.add_child(panel)
		vbox.move_child(panel, bottom_bar.get_index())

func _render_leaderboard() -> void:
	if leaderboard_container == null:
		return
	for c in leaderboard_container.get_children():
		c.queue_free()
	var gd = GameData
	var scores: Array = gd.endless_high_scores if gd != null else []
	if scores.is_empty():
		var empty := Label.new()
		empty.text = "No stress-test runs recorded yet"
		empty.add_theme_font_override("font", VisualThemeLib.ui_text_font())
		empty.add_theme_font_size_override("font_size", 11)
		empty.add_theme_color_override("font_color", VisualThemeLib.TEXT_MUTED)
		leaderboard_container.add_child(empty)
		return
	for i in range(scores.size()):
		var e: Dictionary = scores[i]
		var row := Label.new()
		row.text = "#%d  Score %d  ·  %s  ·  Wave %d  ·  Purges %d" % [
			i + 1,
			int(e.get("score", 0)),
			gd.format_survival_time(float(e.get("survival_time", 0.0))) if gd and gd.has_method("format_survival_time") else "%02d:%02d" % [int(float(e.get("survival_time", 0.0)))/60, int(float(e.get("survival_time", 0.0)))%60],
			int(e.get("wave", 1)),
			int(e.get("purges", 0))
		]
		row.add_theme_font_override("font", VisualThemeLib.ui_text_font())
		row.add_theme_font_size_override("font_size", 11)
		row.add_theme_color_override("font_color", VisualThemeLib.TEXT_SECONDARY)
		leaderboard_container.add_child(row)

var _slot_buttons: Array = []
var _archetype_cards: Array = []

func _create_archetype_section() -> void:
	var vbox := get_node_or_null("VBox")
	var bottom_bar := get_node_or_null("VBox/BottomBar")
	if vbox == null or bottom_bar == null:
		return
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 110)
	var sb := VisualThemeLib.glass_stylebox(
		VisualThemeLib.with_alpha(VisualThemeLib.GLASS_FILL, 0.88),
		VisualThemeLib.with_alpha(VisualThemeLib.BLUE, 0.42), 10, 1
	)
	sb.content_margin_left = 12.0
	sb.content_margin_top = 8.0
	sb.content_margin_right = 12.0
	sb.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override("panel", sb)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	panel.add_child(hbox)

	# Slot selectors.
	var slots_box := VBoxContainer.new()
	slots_box.add_theme_constant_override("separation", 4)
	var slots_title := Label.new()
	slots_title.text = "LOADOUT"
	slots_title.add_theme_font_override("font", VisualThemeLib.mono_text_font())
	slots_title.add_theme_font_size_override("font_size", 12)
	slots_title.add_theme_color_override("font_color", VisualThemeLib.BLUE)
	slots_box.add_child(slots_title)
	for i in range(2):
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(180, 30)
		btn.text = "Slot %d: Standard" % (i + 1)
		btn.pressed.connect(_on_slot_pressed.bind(i))
		_style_upgrade_button(btn, true, VisualThemeLib.BLUE)
		slots_box.add_child(btn)
		_slot_buttons.append(btn)
	hbox.add_child(slots_box)

	# Archetype cards.
	for aid in ["media", "pinned", "devtools"]:
		var def: Dictionary = GameData.get_archetype_def(aid)
		var card := VBoxContainer.new()
		card.custom_minimum_size = Vector2(200, 0)
		card.add_theme_constant_override("separation", 2)
		var name_lbl := Label.new()
		name_lbl.text = "%s (%d Pins)" % [def.get("name", aid), int(def.get("cost", 0))]
		name_lbl.add_theme_font_override("font", VisualThemeLib.ui_text_font())
		name_lbl.add_theme_font_size_override("font_size", 12)
		name_lbl.add_theme_color_override("font_color", VisualThemeLib.TEXT_PRIMARY)
		card.add_child(name_lbl)
		var desc := Label.new()
		desc.text = String(def.get("desc", ""))
		desc.add_theme_font_override("font", VisualThemeLib.ui_text_font())
		desc.add_theme_font_size_override("font_size", 9)
		desc.add_theme_color_override("font_color", VisualThemeLib.TEXT_MUTED)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size = Vector2(190, 40)
		card.add_child(desc)
		var unlock_btn := Button.new()
		unlock_btn.custom_minimum_size = Vector2(0, 26)
		unlock_btn.text = "UNLOCK"
		unlock_btn.pressed.connect(_on_unlock_archetype.bind(aid))
		_style_upgrade_button(unlock_btn, true, VisualThemeLib.GREEN)
		card.add_child(unlock_btn)
		hbox.add_child(card)
		_archetype_cards.append({"id": aid, "button": unlock_btn})

	vbox.add_child(panel)
	vbox.move_child(panel, bottom_bar.get_index())
	_refresh_archetype_ui()

func _on_slot_pressed(slot_idx: int) -> void:
	if GameData == null:
		return
	var unlocked: Array = GameData.unlocked_archetypes
	if unlocked.is_empty():
		return
	var cur: String = "standard"
	if slot_idx < GameData.equipped_loadout.size():
		cur = String(GameData.equipped_loadout[slot_idx])
	var idx: int = unlocked.find(cur)
	idx = (idx + 1) % unlocked.size()
	GameData.equip_archetype_slot(slot_idx, String(unlocked[idx]))
	_refresh_archetype_ui()

func _on_unlock_archetype(aid: String) -> void:
	if GameData == null:
		return
	if GameData.unlock_archetype(aid):
		AudioSynth.play_merge()
	_refresh_archetype_ui()
	_render_atlas()

func _refresh_archetype_ui() -> void:
	if GameData == null:
		return
	for i in range(_slot_buttons.size()):
		var btn: Button = _slot_buttons[i]
		var aid: String = "standard"
		if i < GameData.equipped_loadout.size():
			aid = String(GameData.equipped_loadout[i])
		var def: Dictionary = GameData.get_archetype_def(aid)
		btn.text = "Slot %d: %s" % [i + 1, def.get("name", aid)]
	for c in _archetype_cards:
		var aid: String = String(c["id"])
		var btn: Button = c["button"]
		var unlocked: bool = GameData.unlocked_archetypes.has(aid)
		btn.disabled = unlocked or GameData.pins < int(GameData.get_archetype_def(aid).get("cost", 0))
		btn.text = "UNLOCKED" if unlocked else "UNLOCK"

var _trophy_drawer: Control = null
var _trophy_grid: GridContainer = null

func _create_trophy_button() -> void:
	var top_bar := get_node_or_null("VBox/TopBar")
	if top_bar == null:
		return
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(130, 42)
	btn.text = "TROPHIES (0/8)"
	btn.name = "TrophiesBtn"
	var normal := VisualThemeLib.glass_stylebox(
		VisualThemeLib.with_alpha(VisualThemeLib.GOLD, 0.22),
		VisualThemeLib.GOLD, 10, 1
	)
	normal.content_margin_left = 10.0
	normal.content_margin_right = 10.0
	normal.content_margin_top = 6.0
	normal.content_margin_bottom = 6.0
	normal.shadow_color = VisualThemeLib.with_alpha(VisualThemeLib.GOLD, 0.22)
	normal.shadow_size = 8
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = VisualThemeLib.with_alpha(VisualThemeLib.GOLD, 0.36)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = VisualThemeLib.with_alpha(VisualThemeLib.GOLD, 0.48)
	pressed.shadow_offset = Vector2(0.0, 2.0)
	pressed.shadow_size = 4
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_font_override("font", VisualThemeLib.ui_text_font())
	btn.add_theme_color_override("font_color", VisualThemeLib.TEXT_PRIMARY)
	btn.pressed.connect(_toggle_trophy_drawer)
	top_bar.add_child(btn)
	# Insert before PinsLabel
	var pins := top_bar.get_node_or_null("PinsLabel")
	if pins:
		top_bar.move_child(btn, pins.get_index())
	_refresh_trophy_button()

func _refresh_trophy_button() -> void:
	var btn := get_node_or_null("VBox/TopBar/TrophiesBtn") as Button
	if btn == null:
		return
	var gd = GameData
	var prog: Vector2i = gd.get_achievement_progress() if gd and gd.has_method("get_achievement_progress") else Vector2i(0, 8)
	btn.text = "TROPHIES (%d/%d)" % [prog.x, prog.y]

func _toggle_trophy_drawer() -> void:
	if _trophy_drawer != null and is_instance_valid(_trophy_drawer):
		_close_trophy_drawer()
	else:
		_open_trophy_drawer()

func _open_trophy_drawer() -> void:
	if _trophy_drawer != null and is_instance_valid(_trophy_drawer):
		return
	_trophy_drawer = Control.new()
	_trophy_drawer.name = "TrophyDrawer"
	_trophy_drawer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_trophy_drawer.mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.03, 0.06, 0.78)
	_trophy_drawer.add_child(dim)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760, 420)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -380.0
	panel.offset_top = -210.0
	panel.offset_right = 380.0
	panel.offset_bottom = 210.0
	var sb := VisualThemeLib.glass_stylebox(
		VisualThemeLib.with_alpha(VisualThemeLib.GLASS_FILL_HI, 0.98),
		VisualThemeLib.GOLD, 12, 1
	)
	sb.content_margin_left = 16.0
	sb.content_margin_top = 12.0
	sb.content_margin_right = 16.0
	sb.content_margin_bottom = 12.0
	panel.add_theme_stylebox_override("panel", sb)
	_trophy_drawer.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "MILESTONE TROPHIES"
	title.add_theme_font_override("font", VisualThemeLib.mono_text_font())
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", VisualThemeLib.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	_trophy_grid = GridContainer.new()
	_trophy_grid.columns = 2
	_trophy_grid.add_theme_constant_override("h_separation", 10)
	_trophy_grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(_trophy_grid)

	_render_trophy_cards()

	var close_btn := Button.new()
	close_btn.custom_minimum_size = Vector2(120, 34)
	close_btn.text = "CLOSE"
	close_btn.pressed.connect(_close_trophy_drawer)
	_style_upgrade_button(close_btn, true, VisualThemeLib.GOLD)
	vbox.add_child(close_btn)

	add_child(_trophy_drawer)
	_trophy_drawer.move_to_front()

func _close_trophy_drawer() -> void:
	if _trophy_drawer != null and is_instance_valid(_trophy_drawer):
		_trophy_drawer.queue_free()
	_trophy_drawer = null
	_trophy_grid = null

func _render_trophy_cards() -> void:
	if _trophy_grid == null:
		return
	for c in _trophy_grid.get_children():
		c.queue_free()
	var gd = GameData
	for def in gd.ACHIEVEMENT_DEFS:
		var aid: String = String(def.get("id", ""))
		var unlocked: bool = gd.is_achievement_unlocked(aid) if gd and gd.has_method("is_achievement_unlocked") else false
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(360, 96)
		var border: Color = VisualThemeLib.GOLD if unlocked else VisualThemeLib.TEXT_MUTED
		var sb := VisualThemeLib.glass_stylebox(
			VisualThemeLib.with_alpha(VisualThemeLib.GLASS_FILL, 0.90),
			VisualThemeLib.with_alpha(border, 0.70), 10, 1
		)
		sb.content_margin_left = 10.0
		sb.content_margin_top = 8.0
		sb.content_margin_right = 10.0
		sb.content_margin_bottom = 8.0
		card.add_theme_stylebox_override("panel", sb)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 2)
		card.add_child(cv)
		var title_lbl := Label.new()
		title_lbl.text = String(def.get("title", aid))
		title_lbl.add_theme_font_override("font", VisualThemeLib.ui_text_font())
		title_lbl.add_theme_font_size_override("font_size", 13)
		title_lbl.add_theme_color_override("font_color", VisualThemeLib.TEXT_PRIMARY if unlocked else VisualThemeLib.TEXT_MUTED)
		cv.add_child(title_lbl)
		var desc_lbl := Label.new()
		desc_lbl.text = String(def.get("desc", ""))
		desc_lbl.add_theme_font_override("font", VisualThemeLib.ui_text_font())
		desc_lbl.add_theme_font_size_override("font_size", 10)
		desc_lbl.add_theme_color_override("font_color", VisualThemeLib.TEXT_SECONDARY if unlocked else VisualThemeLib.TEXT_MUTED)
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(desc_lbl)
		var badge := Label.new()
		var reward: int = int(def.get("pin_reward", 0))
		if unlocked:
			var date_str: String = String(gd.unlocked_achievements.get(aid, ""))
			badge.text = "UNLOCKED · %s  (+%d PIN)" % [date_str, reward]
			badge.add_theme_color_override("font_color", VisualThemeLib.GOLD)
		else:
			badge.text = "LOCKED · +%d PIN" % reward
			badge.add_theme_color_override("font_color", VisualThemeLib.TEXT_MUTED)
		badge.add_theme_font_override("font", VisualThemeLib.mono_text_font())
		badge.add_theme_font_size_override("font_size", 10)
		cv.add_child(badge)
		_trophy_grid.add_child(card)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_ESCAPE and _trophy_drawer != null and is_instance_valid(_trophy_drawer):
			_close_trophy_drawer()
			get_viewport().set_input_as_handled()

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
	_render_leaderboard()
	_refresh_archetype_ui()
	_refresh_trophy_button()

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