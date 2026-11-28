class_name BattleHUD
extends CanvasLayer

# BattleHUD: dark glassmorphic browser chrome.
# Top: cyan player pill, crimson rival pills, rounded URL bar, monospace
# countdown with a pulsing colon, and pill-shaped tug-of-war / L-hold bars.
# Bottom: glass control dock with accent-glow action buttons and offset coin popups.

signal build_tower_requested()
signal player_strike_requested()
signal refresh_rush_requested()
signal focus_cycle_requested()
signal atlas_menu_requested()
signal restart_requested()
signal tutorial_skipped()

var tutorial_highlight: Panel
var tutorial_label: Label
var tutorial_skip_btn: Button
var tutorial_container: PanelContainer

# Top chrome HUD references
@onready var timer_label: Label = $TopChrome/URLBar/CenterHBox/TimerLabel
@onready var coin_badge: PanelContainer = $BottomDock/HBox/CoinBadge
@onready var coins_label: Label = $BottomDock/HBox/CoinBadge/CoinsLabel
@onready var refresh_label: Label = $BottomDock/HBox/RefreshRushBtn/BtnLabel
@onready var focus_label: Label = $TopChrome/TabStrip/ActiveTabPill/HBox/TabNameLabel
@onready var hold_container: Control = $TopChrome/URLBar/CenterHBox/HoldContainer
@onready var hold_bar: ProgressBar = $TopChrome/URLBar/CenterHBox/HoldContainer/HoldBar
@onready var hold_label: Label = $TopChrome/URLBar/CenterHBox/HoldContainer/HoldLabel
@onready var endless_score_label: Label = $TopChrome/URLBar/CenterHBox/EndlessScoreLabel
@onready var endless_stats_label: Label = $EndModal/Panel/VBox/EndlessStatsLabel
@onready var new_record_label: Label = $EndModal/Panel/VBox/NewRecordLabel

# Panels
@onready var top_chrome: Panel = $TopChrome
@onready var bottom_dock: Panel = $BottomDock
@onready var address_pill: PanelContainer = $TopChrome/URLBar/CenterHBox/AddressPill
@onready var end_panel: Panel = $EndModal/Panel

# Active & Rival tab pill references
@onready var active_tab_pill: PanelContainer = $TopChrome/TabStrip/ActiveTabPill
@onready var active_tab_hp_bar: ProgressBar = $TopChrome/TabStrip/ActiveTabPill/HBox/TabHPBar
@onready var active_tab_close_btn: Button = $TopChrome/TabStrip/ActiveTabPill/HBox/CloseBtn
@onready var rival_pill_1: PanelContainer = $TopChrome/TabStrip/RivalPill1
@onready var rival_pill_2: PanelContainer = $TopChrome/TabStrip/RivalPill2

# Tug-of-War / Progress bar
@onready var tug_bar: ProgressBar = $TopChrome/URLBar/CenterHBox/TugOfWarBar

# Bottom Dock Ability Buttons
@onready var buy_tower_btn: Button = $BottomDock/HBox/BuyTowerBtn
@onready var strike_btn: Button = $BottomDock/HBox/StrikeBtn
@onready var focus_btn: Button = $BottomDock/HBox/FocusBtn
@onready var refresh_btn: Button = $BottomDock/HBox/RefreshRushBtn
@onready var atlas_dock_btn: Button = $BottomDock/HBox/AtlasBtn
@onready var tower_preview: PanelContainer = $BottomDock/HBox/TowerPreview
@onready var tower_preview_icons: Array[TextureRect] = [
	$BottomDock/HBox/TowerPreview/Icons/AdBlockerIcon,
	$BottomDock/HBox/TowerPreview/Icons/FirewallIcon,
	$BottomDock/HBox/TowerPreview/Icons/CacheIcon
]
@onready var pips_container: HBoxContainer = $BottomDock/HBox/PipsContainer

# End Match Modal
@onready var end_modal: Control = $EndModal
@onready var result_title: Label = $EndModal/Panel/VBox/ResultTitle
@onready var result_desc: Label = $EndModal/Panel/VBox/ResultDesc
@onready var pins_earned_label: Label = $EndModal/Panel/VBox/PinsEarnedLabel
@onready var atlas_btn: Button = $EndModal/Panel/VBox/BtnHBox/AtlasBtn
@onready var retry_btn: Button = $EndModal/Panel/VBox/BtnHBox/RetryBtn

var _prev_coins: int = -1
var _timer_seconds: float = 180.0
var _timer_pulse_time: float = 0.0
var _timer_colon_visible: bool = true
var _tower_preview_refresh: float = 0.0

func _ready() -> void:
	end_modal.visible = false
	hold_container.visible = false
	setup_tutorial_ui()
	_apply_glass_chrome()
	_apply_tactile_styles()
	_apply_fonts()
	_setup_tower_preview()

	var bm = get_node_or_null("/root/BattleManager")
	if bm:
		bm.match_time_updated.connect(_on_time_updated)
		bm.coins_changed.connect(_on_coins_changed)
		bm.refresh_charges_changed.connect(_on_refresh_charges_changed)
		bm.active_tab_focus_changed.connect(_on_focus_changed)
		bm.triangulation_hold_updated.connect(_on_triangulation_updated)
		bm.match_ended.connect(_on_match_ended)
		if bm.has_signal("endless_stats_updated"):
			bm.endless_stats_updated.connect(_on_endless_stats_updated)
		if bm.has_signal("triangulation_purge_triggered"):
			bm.triangulation_purge_triggered.connect(_on_triangulation_purge_triggered)

	var gd = get_node_or_null("/root/GameData")
	if gd and gd.has_signal("achievement_unlocked") and not gd.achievement_unlocked.is_connected(_on_achievement_unlocked):
		gd.achievement_unlocked.connect(_on_achievement_unlocked)

	buy_tower_btn.pressed.connect(_on_buy_tower_pressed)
	strike_btn.pressed.connect(_on_strike_pressed)
	focus_btn.pressed.connect(_on_focus_pressed)
	refresh_btn.pressed.connect(_on_refresh_pressed)
	active_tab_close_btn.pressed.connect(_on_active_tab_close_pressed)
	atlas_dock_btn.pressed.connect(func(): atlas_menu_requested.emit())
	atlas_btn.pressed.connect(func(): atlas_menu_requested.emit())
	retry_btn.pressed.connect(func(): restart_requested.emit())

	_update_pips()
	_refresh_timer_text()
	_update_build_button_state()
	_update_tower_preview()
	_setup_button_tooltips()
	var _bm0 = get_node_or_null("/root/BattleManager")
	if _bm0 == null or not _bm0.is_endless_mode:
		if endless_score_label:
			endless_score_label.visible = false
		if endless_stats_label:
			endless_stats_label.visible = false
		if new_record_label:
			new_record_label.visible = false

func _exit_tree() -> void:
	var gd = get_node_or_null("/root/GameData")
	if gd and gd.has_signal("achievement_unlocked") and gd.achievement_unlocked.is_connected(_on_achievement_unlocked):
		gd.achievement_unlocked.disconnect(_on_achievement_unlocked)

func _process(delta: float) -> void:
	_tower_preview_refresh -= delta
	if _tower_preview_refresh <= 0.0:
		_tower_preview_refresh = 0.2
		_update_tower_preview()

	_timer_pulse_time += delta
	var show_colon := fmod(_timer_pulse_time, 1.0) < 0.58
	if show_colon != _timer_colon_visible:
		_timer_colon_visible = show_colon
		_refresh_timer_text()

func _apply_glass_chrome() -> void:
	top_chrome.add_theme_stylebox_override(
		"panel",
		VisualThemeLib.glass_stylebox(
			VisualThemeLib.with_alpha(VisualThemeLib.BG_PANEL, 0.96),
			VisualThemeLib.with_alpha(VisualThemeLib.CYAN, 0.24), 10, 1
		)
	)
	bottom_dock.add_theme_stylebox_override(
		"panel",
		VisualThemeLib.glass_stylebox(
			VisualThemeLib.with_alpha(VisualThemeLib.BG_PANEL, 0.96),
			VisualThemeLib.with_alpha(VisualThemeLib.BORDER_STRONG, 0.28), 10, 1
		)
	)
	end_panel.add_theme_stylebox_override(
		"panel",
		VisualThemeLib.glass_stylebox(
			VisualThemeLib.with_alpha(VisualThemeLib.GLASS_FILL_HI, 0.98),
			VisualThemeLib.with_alpha(VisualThemeLib.BORDER_STRONG, 0.45), 12, 1
		)
	)

	active_tab_pill.add_theme_stylebox_override("panel", _pill_style(VisualThemeLib.CYAN))
	rival_pill_1.add_theme_stylebox_override("panel", _pill_style(VisualThemeLib.PINK))
	rival_pill_2.add_theme_stylebox_override("panel", _pill_style(VisualThemeLib.PINK))

	var url_style := VisualThemeLib.glass_stylebox(
		VisualThemeLib.with_alpha(VisualThemeLib.GLASS_FILL, 0.90),
		VisualThemeLib.with_alpha(VisualThemeLib.BORDER_SOFT, 0.40), 10, 1
	)
	url_style.content_margin_left = 14.0
	url_style.content_margin_top = 4.0
	url_style.content_margin_right = 14.0
	url_style.content_margin_bottom = 4.0
	address_pill.add_theme_stylebox_override("panel", url_style)

	coin_badge_style()

	_style_progress_bar(active_tab_hp_bar, VisualThemeLib.CYAN, VisualThemeLib.GLASS_FILL)
	_style_progress_bar(tug_bar, VisualThemeLib.CYAN, VisualThemeLib.PINK)
	_style_progress_bar(hold_bar, VisualThemeLib.AMBER, VisualThemeLib.BG_DEEP)

func coin_badge_style() -> void:
	var badge := get_node_or_null("BottomDock/HBox/CoinBadge") as PanelContainer
	if badge == null:
		return
	var sb := VisualThemeLib.glass_stylebox(
		VisualThemeLib.with_alpha(VisualThemeLib.AMBER, 0.18),
		VisualThemeLib.with_alpha(VisualThemeLib.AMBER, 0.68), 10, 1
	)
	sb.shadow_color = VisualThemeLib.with_alpha(VisualThemeLib.AMBER, 0.22)
	badge.add_theme_stylebox_override("panel", sb)

func _pill_style(accent: Color) -> StyleBoxFlat:
	var sb := VisualThemeLib.glass_stylebox(
		VisualThemeLib.with_alpha(accent, 0.24),
		VisualThemeLib.with_alpha(accent, 0.82), 10, 1
	)
	sb.content_margin_left = 10.0
	sb.content_margin_top = 4.0
	sb.content_margin_right = 10.0
	sb.content_margin_bottom = 4.0
	sb.shadow_color = VisualThemeLib.with_alpha(accent, 0.22)
	sb.shadow_offset = Vector2(0.0, 4.0)
	sb.shadow_size = 8
	return sb

func _style_progress_bar(bar: ProgressBar, fill_col: Color, bg_col: Color) -> void:
	if bar == null:
		return
	var bg := VisualThemeLib.glass_stylebox(
		VisualThemeLib.with_alpha(bg_col, 0.70),
		VisualThemeLib.with_alpha(fill_col, 0.28), 10, 1
	)
	bg.content_margin_left = 0.0
	bg.content_margin_top = 0.0
	bg.content_margin_right = 0.0
	bg.content_margin_bottom = 0.0
	bg.shadow_size = 0

	var fill := VisualThemeLib.glass_stylebox(
		VisualThemeLib.with_alpha(fill_col, 0.90),
		VisualThemeLib.with_alpha(fill_col, 0.98), 10, 0
	)
	fill.content_margin_left = 0.0
	fill.content_margin_top = 0.0
	fill.content_margin_right = 0.0
	fill.content_margin_bottom = 0.0
	fill.shadow_size = 0

	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)

func _apply_tactile_styles() -> void:
	_style_button(buy_tower_btn, VisualThemeLib.GREEN)
	_style_button(focus_btn, VisualThemeLib.CYAN)
	_style_button(strike_btn, VisualThemeLib.PINK)
	_style_button(refresh_btn, VisualThemeLib.BLUE)
	_style_button(atlas_dock_btn, VisualThemeLib.GREEN)
	_style_button(atlas_btn, VisualThemeLib.GREEN)
	_style_button(retry_btn, VisualThemeLib.CYAN)
	_style_button(active_tab_close_btn, VisualThemeLib.PINK)

	for path in [
		"TopChrome/URLBar/CenterHBox/NavIcons/BackBtn",
		"TopChrome/URLBar/CenterHBox/NavIcons/ForwardBtn",
		"TopChrome/URLBar/CenterHBox/NavIcons/ReloadBtn"
	]:
		var btn := get_node_or_null(path) as Button
		if btn != null:
			_style_button(btn, VisualThemeLib.BLUE)

	if tutorial_skip_btn != null:
		_style_button(tutorial_skip_btn, VisualThemeLib.TEXT_SECONDARY)

func _style_button(btn: Button, accent: Color) -> void:
	if btn == null:
		return

	var normal := VisualThemeLib.glass_stylebox(
		VisualThemeLib.with_alpha(accent, 0.18),
		VisualThemeLib.with_alpha(accent, 0.66), 10, 1
	)
	normal.content_margin_left = 12.0
	normal.content_margin_right = 12.0
	normal.content_margin_top = 6.0
	normal.content_margin_bottom = 6.0
	normal.shadow_color = VisualThemeLib.with_alpha(accent, 0.20)
	normal.shadow_offset = Vector2(0.0, 5.0)
	normal.shadow_size = 8

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = VisualThemeLib.with_alpha(accent, 0.32)
	hover.border_color = VisualThemeLib.with_alpha(accent, 0.98)
	hover.shadow_color = VisualThemeLib.with_alpha(accent, 0.38)
	hover.shadow_offset = Vector2(0.0, 7.0)
	hover.shadow_size = 12

	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = VisualThemeLib.with_alpha(accent, 0.44)
	pressed.shadow_offset = Vector2(0.0, 2.0)
	pressed.shadow_size = 4

	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.10, 0.13, 0.20, 0.72)
	disabled.border_color = VisualThemeLib.with_alpha(VisualThemeLib.TEXT_MUTED, 0.30)
	disabled.shadow_size = 0

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_font_override("font", VisualThemeLib.ui_text_font())
	btn.add_theme_color_override("font_color", VisualThemeLib.TEXT_PRIMARY)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", VisualThemeLib.TEXT_MUTED)

	btn.mouse_entered.connect(func(): _on_button_hover(btn, accent, true))
	btn.mouse_exited.connect(func(): _on_button_hover(btn, accent, false))

func _on_button_hover(btn: Button, _accent: Color, hovering: bool) -> void:
	if not is_instance_valid(btn) or btn.disabled:
		return
	btn.pivot_offset = btn.size * 0.5
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(btn, "scale", Vector2(1.025, 1.025) if hovering else Vector2.ONE, 0.12)
	tw.tween_property(
		btn, "modulate",
		Color.WHITE if hovering else Color(0.94, 0.97, 1.0, 1.0),
		0.12
	)

func _apply_fonts() -> void:
	timer_label.add_theme_font_override("font", VisualThemeLib.mono_text_font())
	timer_label.add_theme_font_size_override("font_size", 22)
	for label in [focus_label, coins_label, hold_label, refresh_label]:
		if label != null:
			label.add_theme_font_override("font", VisualThemeLib.ui_text_font())

# Bottom dock preview: all three tower type icons stay visible, with the
# tier-appropriate one highlighted for the focused tab's current loadout.
func _setup_tower_preview() -> void:
	if tower_preview == null:
		return
	tower_preview.add_theme_stylebox_override(
		"panel",
		VisualThemeLib.glass_stylebox(
			VisualThemeLib.with_alpha(VisualThemeLib.GLASS_FILL, 0.86),
			VisualThemeLib.with_alpha(VisualThemeLib.BORDER_SOFT, 0.36), 10, 1
		)
	)

	var paths := [
		TabTower.type_icon_path(TabTower.TowerType.AD_BLOCKER),
		TabTower.type_icon_path(TabTower.TowerType.FIREWALL),
		TabTower.type_icon_path(TabTower.TowerType.CACHE_CANNON)
	]
	for i in range(tower_preview_icons.size()):
		var rect := tower_preview_icons[i]
		if rect == null or i >= paths.size():
			continue
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var path: String = paths[i]
		if path != "" and ResourceLoader.exists(path):
			rect.texture = load(path) as Texture2D

func _update_tower_preview() -> void:
	if tower_preview_icons.is_empty():
		return

	var active_type: int = TabTower.TowerType.AD_BLOCKER
	var bm = get_node_or_null("/root/BattleManager")
	# Never assign a possibly-freed focus reference into a typed Node variable.
	var focused_tab = null
	if bm != null and is_instance_valid(bm.active_focused_tab):
		focused_tab = bm.active_focused_tab
	if focused_tab != null and "towers" in focused_tab:
		var best_tier := -1
		for t in focused_tab.towers:
			if is_instance_valid(t) and int(t.tier) > best_tier:
				best_tier = int(t.tier)
				active_type = int(t.tower_type)

	for i in range(tower_preview_icons.size()):
		var rect := tower_preview_icons[i]
		if rect == null:
			continue
		rect.modulate = Color.WHITE if i == active_type else Color(0.42, 0.50, 0.62, 0.55)

func _refresh_timer_text() -> void:
	var bm = get_node_or_null("/root/BattleManager")
	if bm != null and bm.is_endless_mode:
		var mins := int(_timer_seconds / 60.0)
		var secs := int(_timer_seconds) % 60
		timer_label.text = "SURVIVED %02d:%02d · WAVE %d" % [mins, secs, bm.endless_wave]
		return
	var mins := int(_timer_seconds / 60.0)
	var secs := int(_timer_seconds) % 60
	var separator := ":" if _timer_colon_visible else "·"
	timer_label.text = "%02d%s%02d" % [mins, separator, secs]

func _update_pips() -> void:
	if pips_container == null:
		return
	var gd = get_node_or_null("/root/GameData")
	var wins: int = int(gd.battles_won) if gd != null else 0
	var children := pips_container.get_children()
	for i in range(children.size()):
		var pip = children[i] as Label
		if pip:
			if i < (wins % 3) or wins > 0:
				pip.text = "★"
				pip.add_theme_color_override("font_color", VisualThemeLib.AMBER)
			else:
				pip.text = "☆"
				pip.add_theme_color_override("font_color", VisualThemeLib.TEXT_MUTED)

func _on_time_updated(seconds_left: float) -> void:
	var bm = get_node_or_null("/root/BattleManager")
	if bm != null and bm.is_endless_mode:
		_update_tug_of_war()
		return
	_timer_seconds = seconds_left
	if seconds_left < 30.0:
		timer_label.add_theme_color_override("font_color", VisualThemeLib.PINK)
	else:
		timer_label.add_theme_color_override("font_color", VisualThemeLib.TEXT_PRIMARY)
	_refresh_timer_text()
	_update_tug_of_war()

func _update_tug_of_war() -> void:
	var player_count := 0
	var rival_count := 0
	var tabs: Array[Node] = get_tree().get_nodes_in_group("tabs")
	for t in tabs:
		if is_instance_valid(t) and t.has_method("is_alive") and t.is_alive():
			if t.has_method("is_player") and t.is_player():
				player_count += 1
			elif t.has_method("is_rival") and t.is_rival():
				rival_count += 1
	var total: int = maxi(1, player_count + rival_count)
	if tug_bar:
		tug_bar.max_value = float(total)
		tug_bar.value = float(player_count)

func _on_coins_changed(new_amount: int) -> void:
	if _prev_coins >= 0 and new_amount > _prev_coins:
		_show_floating_coins(new_amount - _prev_coins)
	_prev_coins = new_amount
	coins_label.text = "$%d" % new_amount
	_update_build_button_state()
	strike_btn.disabled = new_amount < 15

func _show_floating_coins(amount: int) -> void:
	var label := Label.new()
	label.text = "+$%d" % amount
	label.add_theme_font_override("font", VisualThemeLib.ui_text_font())
	label.add_theme_color_override("font_color", VisualThemeLib.AMBER)
	label.add_theme_font_size_override("font_size", 16)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Float up from above the coin pill so it never masks the control dock.
	label.position = coin_badge.global_position + Vector2(32.0, -22.0)
	label.z_index = 100
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 24.0, 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(label.queue_free)

func _on_refresh_charges_changed(remaining: int, max_c: int) -> void:
	refresh_label.text = "REFRESH [R] (%d/%d)" % [remaining, max_c]
	refresh_btn.disabled = remaining <= 0

func _on_focus_changed(focused_tab: Node) -> void:
	_update_build_button_state()
	_update_tower_preview()
	if focused_tab != null and is_instance_valid(focused_tab):
		var title: String = focused_tab.tab_title if "tab_title" in focused_tab else "My Tab"
		var aid: String = String(focused_tab.get("archetype_id")) if focused_tab.get("archetype_id") != null else "standard"
		var gd = get_node_or_null("/root/GameData")
		var aname: String = aid
		if gd and gd.has_method("get_archetype_def"):
			aname = String(gd.get_archetype_def(aid).get("name", aid))
		focus_label.text = "%s (%s)" % [title, aname] if aid != "standard" else title
		var hp_pct: float = focused_tab.current_hp / focused_tab.max_hp if "current_hp" in focused_tab else 1.0
		active_tab_hp_bar.value = hp_pct * 100.0
	else:
		focus_label.text = "My Tab"
		active_tab_hp_bar.value = 100.0

func _on_triangulation_updated(current: float, target: float) -> void:
	if current > 0.0:
		hold_container.visible = true
		hold_bar.max_value = target
		hold_bar.value = current
		var bm = get_node_or_null("/root/BattleManager")
		if bm and bm.is_endless_mode:
			hold_label.text = "DEFRAG PURGE"
		else:
			hold_label.text = "L-HOLD: %.1fs / %.1fs" % [current, target]
	else:
		hold_container.visible = false

func _on_endless_stats_updated(survival_time: float, wave: int, score: int) -> void:
	var bm = get_node_or_null("/root/BattleManager")
	if bm == null or not bm.is_endless_mode:
		return
	_timer_seconds = survival_time
	_refresh_timer_text()
	if endless_score_label:
		endless_score_label.visible = true
		endless_score_label.text = "SCORE: %d" % score

func _on_triangulation_purge_triggered(_purge_count: int) -> void:
	pass

func _on_achievement_unlocked(_id: String, title: String, pin_reward: int) -> void:
	var toast := PanelContainer.new()
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := VisualThemeLib.glass_stylebox(
		VisualThemeLib.with_alpha(VisualThemeLib.GLASS_FILL_HI, 0.96),
		VisualThemeLib.GOLD, 12, 2
	)
	sb.content_margin_left = 14.0
	sb.content_margin_top = 8.0
	sb.content_margin_right = 14.0
	sb.content_margin_bottom = 8.0
	sb.shadow_color = VisualThemeLib.with_alpha(VisualThemeLib.GOLD, 0.30)
	sb.shadow_size = 16
	toast.add_theme_stylebox_override("panel", sb)
	var lbl := Label.new()
	lbl.text = "TROPHY UNLOCKED: %s (+%d PIN)" % [title, pin_reward]
	lbl.add_theme_font_override("font", VisualThemeLib.mono_text_font())
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", VisualThemeLib.GOLD)
	toast.add_child(lbl)
	add_child(toast)
	toast.reset_size()
	var vp := get_viewport().get_visible_rect().size
	toast.position = Vector2(vp.x - toast.size.x - 20.0, 20.0)
	toast.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(toast, "modulate:a", 1.0, 0.25)
	tw.tween_interval(3.0)
	tw.tween_property(toast, "position:x", vp.x + 20.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(toast, "modulate:a", 0.0, 0.5)
	tw.tween_callback(toast.queue_free)

func _on_match_ended(victory: bool, reason: String) -> void:
	hide_tutorial()
	end_modal.visible = true
	_update_build_button_state()
	var synth = get_node_or_null("/root/AudioSynth")
	var bm = get_node_or_null("/root/BattleManager")
	var pins_earned := 1
	var is_endless: bool = bm != null and bm.is_endless_mode
	if endless_stats_label:
		endless_stats_label.visible = is_endless
	if new_record_label:
		new_record_label.visible = is_endless and (bm != null and bm.endless_new_record)

	if is_endless:
		if synth and synth.has_method("play_defeat"):
			synth.play_defeat()
		result_title.text = "STRESS-TEST OVER"
		result_title.add_theme_color_override("font_color", VisualThemeLib.PINK)
		result_desc.text = reason
		pins_earned_label.text = "0 PINS EARNED" if (bm and bm.survival_time < 60.0) else "+%d PINS EARNED!" % clampi(int(bm.survival_time / 60.0), 1, 5)
		if endless_stats_label and bm:
			var gd = get_node_or_null("/root/GameData")
			var time_str: String = gd.format_survival_time(bm.survival_time) if gd and gd.has_method("format_survival_time") else "%02d:%02d" % [int(bm.survival_time)/60, int(bm.survival_time)%60]
			endless_stats_label.text = "SCORE: %d\nTIME SURVIVED: %s\nWAVE REACHED: %d\nDEFRAG PURGES: %d" % [bm.endless_score, time_str, bm.endless_wave, bm.triangulation_purges]
		if new_record_label and bm and bm.endless_new_record:
			new_record_label.add_theme_color_override("font_color", VisualThemeLib.GOLD)
		_update_pips()
		return

	if victory:
		if synth and synth.has_method("play_victory"):
			synth.play_victory()
		result_title.text = "VICTORY! TAB BAR TRIANGULATED"
		result_title.add_theme_color_override("font_color", VisualThemeLib.GREEN)
		result_desc.text = reason

		# Pin rewards: 1 base + 1 for zero tabs lost + 1 for winning under 2:00
		if bm and bm.tabs_lost_this_match == 0:
			pins_earned += 1
		if bm and bm.match_time_remaining >= 60.0:
			pins_earned += 1
		pins_earned = clampi(pins_earned, 1, 3)
		pins_earned_label.text = "+%d PINS EARNED!" % pins_earned
	else:
		if synth and synth.has_method("play_defeat"):
			synth.play_defeat()
		result_title.text = "DEFEAT"
		result_title.add_theme_color_override("font_color", VisualThemeLib.PINK)
		result_desc.text = reason
		pins_earned_label.text = "0 PINS EARNED"

	_update_pips()

func _update_build_button_state() -> void:
	var bm = get_node_or_null("/root/BattleManager")
	if bm == null:
		buy_tower_btn.disabled = true
		return
	buy_tower_btn.disabled = not bm.can_build_tower_on(bm.active_focused_tab)

func _on_buy_tower_pressed() -> void:
	var bm = get_node_or_null("/root/BattleManager")
	if bm == null or not bm.try_build_tower_on_focused_tab():
		return
	_update_tower_preview()
	build_tower_requested.emit()

func _on_strike_pressed() -> void:
	var bm = get_node_or_null("/root/BattleManager")
	if bm and bm.spend_coins(BattleManager.PLAYER_STRIKE_COST):
		player_strike_requested.emit()

func _on_focus_pressed() -> void:
	focus_cycle_requested.emit()
	var bm = get_node_or_null("/root/BattleManager")
	var player_tabs: Array = get_tree().get_nodes_in_group("tabs").filter(
		func(t): return is_instance_valid(t) and t.has_method("is_player") and t.is_player() and t.is_alive()
	)
	if player_tabs.is_empty():
		return
	if bm == null:
		return
	var cur_idx: int = player_tabs.find(bm.active_focused_tab)
	var next_idx: int = (cur_idx + 1) % player_tabs.size()
	bm.request_tab_focus(player_tabs[next_idx])

func _on_refresh_pressed() -> void:
	refresh_rush_requested.emit()
	var bm = get_node_or_null("/root/BattleManager")
	if bm and bm.active_focused_tab != null and is_instance_valid(bm.active_focused_tab):
		if bm.active_focused_tab.has_method("execute_refresh_rush"):
			bm.active_focused_tab.execute_refresh_rush()

# Dynamically populate button tooltips with active upgraded stats.
func _setup_button_tooltips() -> void:
	var gd = get_node_or_null("/root/GameData")
	if gd == null:
		return

	var drag_range: int = gd.get_drag_max_range()
	var drag_cd: float = gd.get_drag_cooldown()
	var shield_dur: float = gd.get_shield_duration()
	var focus_mult: float = gd.get_focus_boost_multiplier()
	var switch_delay: float = gd.get_focus_switch_delay()
	var refresh_charges: int = gd.get_max_refresh_charges()
	var refresh_strikes: int = gd.get_refresh_cursor_count()

	buy_tower_btn.tooltip_text = "Buy T1 turret on focused tab (%d coins) [B]" % [BattleManager.TOWER_COST]
	strike_btn.tooltip_text = "Cursor strike on target (%d coins, %.0f dmg) [SPACE]" % [BattleManager.PLAYER_STRIKE_COST, BattleManager.PLAYER_STRIKE_DAMAGE]
	refresh_btn.tooltip_text = "Refresh Rush [R]: %d charges, %d strikes, %.0fs cd, %.0fs shield" % [refresh_charges, refresh_strikes, 30.0, shield_dur]

	_focus_btn_tooltip(drag_range, drag_cd, focus_mult, shield_dur, switch_delay)

func _focus_btn_tooltip(drag_range: int, drag_cd: float, focus_mult: float, shield_dur: float, switch_delay: float) -> void:
	var pct := int((focus_mult - 1.0) * 100)
	focus_btn.tooltip_text = "Focus [1-4]: +%d%% fire/income, %.1fs switch | Drag: %d tiles, %.0fs cd | Shield [X]: %.0fs" % [
		pct, switch_delay, drag_range, drag_cd, shield_dur
	]

func _on_active_tab_close_pressed() -> void:
	var bm = get_node_or_null("/root/BattleManager")
	if bm and bm.active_focused_tab != null and is_instance_valid(bm.active_focused_tab):
		if bm.active_focused_tab.has_method("_on_close_sacrifice_clicked"):
			bm.active_focused_tab._on_close_sacrifice_clicked()

func setup_tutorial_ui() -> void:
	if tutorial_highlight != null:
		return

	tutorial_highlight = Panel.new()
	tutorial_highlight.name = "TutorialHighlight"
	tutorial_highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h_style := VisualThemeLib.glass_stylebox(
		Color(0, 0, 0, 0), VisualThemeLib.AMBER, 10, 2
	)
	h_style.draw_center = false
	h_style.shadow_size = 0
	tutorial_highlight.add_theme_stylebox_override("panel", h_style)
	tutorial_highlight.visible = false
	add_child(tutorial_highlight)

	tutorial_container = PanelContainer.new()
	tutorial_container.name = "TutorialContainer"
	var c_style := VisualThemeLib.glass_stylebox(
		VisualThemeLib.with_alpha(VisualThemeLib.GLASS_FILL_HI, 0.98),
		VisualThemeLib.with_alpha(VisualThemeLib.AMBER, 0.70), 10, 1
	)
	c_style.content_margin_left = 14.0
	c_style.content_margin_right = 14.0
	c_style.content_margin_top = 6.0
	c_style.content_margin_bottom = 6.0
	tutorial_container.add_theme_stylebox_override("panel", c_style)
	tutorial_container.visible = false
	add_child(tutorial_container)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 16)
	tutorial_container.add_child(hbox)

	tutorial_label = Label.new()
	tutorial_label.name = "TutorialLabel"
	tutorial_label.add_theme_font_override("font", VisualThemeLib.ui_text_font())
	tutorial_label.add_theme_font_size_override("font_size", 14)
	tutorial_label.add_theme_color_override("font_color", VisualThemeLib.TEXT_PRIMARY)
	hbox.add_child(tutorial_label)

	tutorial_skip_btn = Button.new()
	tutorial_skip_btn.name = "TutorialSkipBtn"
	tutorial_skip_btn.text = "Skip"
	tutorial_skip_btn.focus_mode = Control.FOCUS_NONE
	tutorial_skip_btn.pressed.connect(func(): tutorial_skipped.emit())
	hbox.add_child(tutorial_skip_btn)

func show_tutorial_step(text: String, rect: Rect2) -> void:
	if tutorial_highlight == null:
		setup_tutorial_ui()
	tutorial_container.visible = true
	tutorial_highlight.visible = true
	tutorial_label.text = text
	update_tutorial_rect(rect)
	_update_banner_position()

func update_tutorial_rect(rect: Rect2) -> void:
	if tutorial_highlight != null and tutorial_highlight.visible:
		tutorial_highlight.position = rect.position
		tutorial_highlight.size = rect.size

func _update_banner_position() -> void:
	if tutorial_container == null:
		return
	tutorial_container.reset_size()
	var vp_size := get_viewport().get_visible_rect().size
	tutorial_container.position = Vector2(
		maxf(20.0, (vp_size.x - tutorial_container.size.x) * 0.5),
		102.0
	)

func hide_tutorial() -> void:
	if tutorial_container != null:
		tutorial_container.visible = false
	if tutorial_highlight != null:
		tutorial_highlight.visible = false