class_name Battle
extends Node2D

# Battle: Main combat arena orchestrating grid, tab bases, AI, triangulation, and HUD.

signal open_atlas_requested()
signal battle_restarted()
signal settings_requested()

@onready var world_container: Node2D = $WorldContainer
@onready var grid_manager: GridManager = $WorldContainer/GridManager
@onready var triangulation_overlay: Node2D = $WorldContainer/TriangulationOverlay
@onready var rival_ai: Node = $WorldContainer/RivalAI
@onready var hud: CanvasLayer = $BattleHUD

# Damped trauma shake. All gameplay visuals live under WorldContainer so the
# HUD (a separate CanvasLayer) stays perfectly still while the board reacts.
var shake_trauma: float = 0.0
const SHAKE_DECAY_RATE: float = 2.2
const SHAKE_MAX_OFFSET: float = 6.0

var _player_tab_1: Node2D = null
var _player_tab_2: Node2D = null
var _tutorial_step: int = 0
var _tutorial_tab1_initial_pos: Vector2 = Vector2.ZERO
var _tutorial_tab2_initial_pos: Vector2 = Vector2.ZERO

const TabBaseScript = preload("res://scenes/battle/tab/tab_base.gd")
const TabBaseScene: PackedScene = preload("res://scenes/battle/tab/tab_base.tscn")
const CursorStrikeScene: PackedScene = preload("res://scenes/battle/cursor_strike/cursor_strike.tscn")

func _ready() -> void:
	if "grid_manager" in rival_ai:
		rival_ai.grid_manager = grid_manager
	grid_manager.triangulation_detected.connect(_on_triangulation_detected)

	hud.build_tower_requested.connect(_on_build_tower_requested)
	hud.player_strike_requested.connect(_on_player_strike_requested)
	hud.atlas_menu_requested.connect(func(): open_atlas_requested.emit())
	hud.restart_requested.connect(func(): battle_restarted.emit())

	_setup_match()

func _setup_match() -> void:
	BattleManager.start_match()

	# Load the selected browser layout: blocked cells, faction spawns and AI tempo.
	var stage_def: Dictionary = GameData.get_selected_stage_def()
	grid_manager.set_blocked_tiles(stage_def.get("blocked", []))
	rival_ai.base_strike_interval = float(stage_def.get("ai_strike_interval", 4.5))

	var player_positions: Array = stage_def.get("player", [Vector2i(1, 1), Vector2i(1, 3)])
	var rival_positions: Array = stage_def.get("rival", [Vector2i(4, 1), Vector2i(4, 3)])
	var neutral_positions: Array = stage_def.get("neutral", [
		Vector2i(2, 1), Vector2i(2, 2), Vector2i(3, 2), Vector2i(3, 3)
	])
	var rival_titles: Array[String] = ["Rival Tab 1", "Enemy Tab"]

	if player_positions.size() > 0:
		_player_tab_1 = _spawn_tab(player_positions[0], TabBaseScript.Faction.PLAYER, "My Tab", true)
	if player_positions.size() > 1:
		_player_tab_2 = _spawn_tab(player_positions[1], TabBaseScript.Faction.PLAYER, "Tab #2", true)

	for i in range(rival_positions.size()):
		var title: String = rival_titles[i] if i < rival_titles.size() else "Rival Tab %d" % (i + 1)
		_spawn_tab(rival_positions[i], TabBaseScript.Faction.RIVAL, title, true)

	for pos in neutral_positions:
		_spawn_tab(pos, TabBaseScript.Faction.NEUTRAL, "Blank Tab", false)

	var gd = get_node_or_null("/root/GameData")
	var is_tutorial: bool = gd != null and not gd.tutorial_done
	if is_tutorial:
		BattleManager.request_tab_focus(null)
		_start_tutorial()
	else:
		# Auto-focus the first player tab
		var player_tabs := get_tree().get_nodes_in_group("tabs").filter(func(t): return is_instance_valid(t) and t.has_method("is_player") and t.is_player())
		if not player_tabs.is_empty():
			BattleManager.request_tab_focus(player_tabs[0])

func _spawn_tab(pos: Vector2i, faction_id: int, title: String, with_tower: bool) -> Node:
	var tab: Node = TabBaseScene.instantiate()
	if tab.has_method("set_faction"):
		tab.set_faction(faction_id)
	tab.tab_title = title
	tab.grid_manager = grid_manager
	tab.position = grid_manager.grid_to_world_center(pos)
	world_container.add_child(tab)
	grid_manager.register_tab(tab, pos)
	
	if with_tower and tab.has_method("add_tower"):
		tab.add_tower(TabTower.Tier.TIER_1)
	
	return tab

func _process(delta: float) -> void:
	_process_shake(delta)
	if _tutorial_step == 0:
		return
	_update_tutorial_highlight()
	if _tutorial_step == 2:
		var moved_1: bool = _player_tab_1 != null and is_instance_valid(_player_tab_1) and _player_tab_1.global_position.distance_to(_tutorial_tab1_initial_pos) > 25.0
		var moved_2: bool = _player_tab_2 != null and is_instance_valid(_player_tab_2) and _player_tab_2.global_position.distance_to(_tutorial_tab2_initial_pos) > 25.0
		if (moved_1 or moved_2) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_advance_tutorial(3)

func _on_triangulation_detected(is_active: bool, l_tabs: Array) -> void:
	if triangulation_overlay.has_method("set_triangulation"):
		triangulation_overlay.set_triangulation(is_active, l_tabs)
	if _tutorial_step == 4 and is_active:
		_finish_tutorial()

func _on_build_tower_requested() -> void:
	# BattleManager.try_build_tower_on_focused_tab() has already validated the
	# player-owned focus and spawned/merged the tower before this signal fires.
	if _tutorial_step == 3:
		_advance_tutorial(4)

func _on_player_strike_requested() -> void:
	var rival_tabs := get_tree().get_nodes_in_group("tabs").filter(func(t): return is_instance_valid(t) and t.has_method("is_rival") and t.is_rival() and t.is_alive())
	if rival_tabs.is_empty():
		# Can strike neutral tabs to conquer them
		var neutrals := get_tree().get_nodes_in_group("tabs").filter(func(t): return is_instance_valid(t) and t.has_method("is_neutral") and t.is_neutral())
		if not neutrals.is_empty():
			_spawn_player_strike(neutrals[0])
		return

	# Target lowest HP rival tab
	var target: Node = rival_tabs[0]
	for r in rival_tabs:
		if r.current_hp < target.current_hp:
			target = r
	_spawn_player_strike(target)

func _spawn_player_strike(target: Node) -> void:
	var strike: CursorStrike = CursorStrikeScene.instantiate()
	strike.init_strike(target, BattleManager.PLAYER_STRIKE_DAMAGE, "player", false)
	world_container.add_child(strike)

# --- Damped screen shake -----------------------------------------------------

func add_shake_trauma(amount: float) -> void:
	shake_trauma = clampf(shake_trauma + maxf(0.0, amount), 0.0, 1.0)

func _process_shake(delta: float) -> void:
	var gd = get_node_or_null("/root/GameData")
	var enabled: bool = bool(gd.settings.get("screen_shake", true)) if gd else true
	if shake_trauma <= 0.0:
		if world_container != null and world_container.position != Vector2.ZERO:
			world_container.position = Vector2.ZERO
		return

	shake_trauma = maxf(0.0, shake_trauma - SHAKE_DECAY_RATE * delta)
	if not enabled or shake_trauma <= 0.0 or world_container == null:
		if world_container != null:
			world_container.position = Vector2.ZERO
		return

	var magnitude: float = shake_trauma * shake_trauma * SHAKE_MAX_OFFSET
	world_container.position = Vector2(
		randf_range(-1.0, 1.0),
		randf_range(-1.0, 1.0)
	) * magnitude

# --- Keyboard shortcuts ------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not BattleManager.is_match_active or get_tree().paused:
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return

	var key_event := event as InputEventKey
	match key_event.keycode:
		KEY_1, KEY_2, KEY_3, KEY_4:
			_focus_player_tab_by_index(key_event.keycode - KEY_1)
			_play_shortcut_click()
		KEY_B:
			if hud and is_instance_valid(hud):
				hud._on_buy_tower_pressed()
		KEY_SPACE:
			if hud and is_instance_valid(hud):
				hud._on_strike_pressed()
		KEY_R:
			if hud and is_instance_valid(hud):
				hud._on_refresh_pressed()
		KEY_X:
			_sacrifice_focused_tab()
			_play_shortcut_click()
		KEY_ESCAPE:
			_play_shortcut_click()
			settings_requested.emit()
		_:
			return
	get_viewport().set_input_as_handled()

func _play_shortcut_click() -> void:
	var synth = get_node_or_null("/root/AudioSynth")
	if synth and synth.has_method("play_click"):
		synth.play_click()

func _focus_player_tab_by_index(index: int) -> void:
	var player_tabs: Array = get_tree().get_nodes_in_group("tabs").filter(
		func(t): return is_instance_valid(t) and t.has_method("is_player") and t.is_player() and t.has_method("is_alive") and t.is_alive()
	)
	player_tabs.sort_custom(func(a, b):
		var pa: Vector2i = grid_manager.get_tab_grid_pos(a) if grid_manager else Vector2i(-1, -1)
		var pb: Vector2i = grid_manager.get_tab_grid_pos(b) if grid_manager else Vector2i(-1, -1)
		if pa.x != pb.x:
			return pa.x < pb.x
		return pa.y < pb.y
	)
	if index >= 0 and index < player_tabs.size():
		BattleManager.request_tab_focus(player_tabs[index])

func _sacrifice_focused_tab() -> void:
	var tab = BattleManager.active_focused_tab
	if tab != null and is_instance_valid(tab) and tab.has_method("_on_close_sacrifice_clicked"):
		tab._on_close_sacrifice_clicked()

func _start_tutorial() -> void:
	_tutorial_step = 1
	if hud.has_signal("tutorial_skipped") and not hud.tutorial_skipped.is_connected(_on_tutorial_skipped):
		hud.tutorial_skipped.connect(_on_tutorial_skipped)
	if not BattleManager.active_tab_focus_changed.is_connected(_on_tutorial_focus_changed):
		BattleManager.active_tab_focus_changed.connect(_on_tutorial_focus_changed)
	var cs: Vector2 = _get_screen_cell_size()
	var pos: Vector2 = Vector2.ZERO
	if _player_tab_1 and is_instance_valid(_player_tab_1):
		pos = _player_tab_1.get_global_transform_with_canvas().origin
	hud.show_tutorial_step("Click a tab to focus it (+50% boost)", Rect2(pos - cs * 0.5, cs).grow(4.0))

func _on_tutorial_focus_changed(tab: Node) -> void:
	if _tutorial_step == 1 and tab != null and is_instance_valid(tab):
		_advance_tutorial(2)

func _advance_tutorial(step: int) -> void:
	_tutorial_step = step
	var cs: Vector2 = _get_screen_cell_size()
	match step:
		2:
			if _player_tab_1 and is_instance_valid(_player_tab_1):
				_tutorial_tab1_initial_pos = _player_tab_1.global_position
			if _player_tab_2 and is_instance_valid(_player_tab_2):
				_tutorial_tab2_initial_pos = _player_tab_2.global_position
			var drop_world = grid_manager.grid_to_world_center(Vector2i(1, 2))
			var drop_screen = get_viewport().get_canvas_transform() * drop_world
			hud.show_tutorial_step("Drag a tab to move it", Rect2(drop_screen - cs * 0.5, cs).grow(4.0))
		3:
			if "coins" in BattleManager and BattleManager.coins < 20:
				if BattleManager.has_method("add_coins"):
					BattleManager.add_coins(20 - BattleManager.coins)
				else:
					BattleManager.coins = 20
			hud.show_tutorial_step("Buy towers with coins", hud.buy_tower_btn.get_global_rect().grow(4.0))
		4:
			var combined: Rect2 = Rect2()
			if _player_tab_1 and is_instance_valid(_player_tab_1) and _player_tab_2 and is_instance_valid(_player_tab_2):
				var p1 = _player_tab_1.get_global_transform_with_canvas().origin
				var p2 = _player_tab_2.get_global_transform_with_canvas().origin
				var r1 = Rect2(p1 - cs * 0.5, cs)
				var r2 = Rect2(p2 - cs * 0.5, cs)
				combined = r1.merge(r2).grow(8.0)
			hud.show_tutorial_step("Hold an L-shape for 30s to win", combined)

func _update_tutorial_highlight() -> void:
	var cs: Vector2 = _get_screen_cell_size()
	match _tutorial_step:
		1:
			if _player_tab_1 and is_instance_valid(_player_tab_1):
				var pos = _player_tab_1.get_global_transform_with_canvas().origin
				hud.update_tutorial_rect(Rect2(pos - cs * 0.5, cs).grow(4.0))
		2:
			var drop_world = grid_manager.grid_to_world_center(Vector2i(1, 2))
			var drop_screen = get_viewport().get_canvas_transform() * drop_world
			hud.update_tutorial_rect(Rect2(drop_screen - cs * 0.5, cs).grow(4.0))
		3:
			hud.update_tutorial_rect(hud.buy_tower_btn.get_global_rect().grow(4.0))
		4:
			if _player_tab_1 and is_instance_valid(_player_tab_1) and _player_tab_2 and is_instance_valid(_player_tab_2):
				var p1 = _player_tab_1.get_global_transform_with_canvas().origin
				var p2 = _player_tab_2.get_global_transform_with_canvas().origin
				var r1 = Rect2(p1 - cs * 0.5, cs)
				var r2 = Rect2(p2 - cs * 0.5, cs)
				hud.update_tutorial_rect(r1.merge(r2).grow(8.0))

func _on_tutorial_skipped() -> void:
	_finish_tutorial()

func _finish_tutorial() -> void:
	_tutorial_step = 0
	if hud and hud.has_method("hide_tutorial"):
		hud.hide_tutorial()
	var gd = get_node_or_null("/root/GameData")
	if gd:
		gd.tutorial_done = true
		gd.save_data()

func _get_screen_cell_size() -> Vector2:
	if grid_manager and grid_manager.has_method("grid_to_world_center"):
		var p0 = grid_manager.grid_to_world_center(Vector2i(0, 0))
		var p1 = grid_manager.grid_to_world_center(Vector2i(1, 0))
		var p2 = grid_manager.grid_to_world_center(Vector2i(0, 1))
		var dx = absf(p1.x - p0.x)
		var dy = absf(p2.y - p0.y)
		if dx > 10.0 and dy > 10.0:
			var scale_vec = get_viewport().get_canvas_transform().get_scale().abs()
			return Vector2(dx, dy) * scale_vec
	return Vector2(96.0, 96.0)
