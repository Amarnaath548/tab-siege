class_name TabBase
extends Node2D

# TabBase: The core interactive browser tab base on the grid.
# Supports Drag Relocation (Manhattan range <= 4, 15s pin cooldown, 3s inert),
# Refresh Rush (double click, 5 cursor strikes, 2s enemy capture pause, 4s coin penalty, 30s cd),
# Active Tab Focus (single click, +50% fire & coin boost, bold ring, 1s transition),
# and Close Tab Sacrifice Shield ('X' button, 50% refund, 4s neighbor shield).

signal tab_clicked(tab: TabBase)
signal tab_double_clicked(tab: TabBase)
signal tab_sacrificed(tab: TabBase)
signal tab_captured(tab: TabBase, new_faction: String)

enum Faction {
	PLAYER,
	RIVAL,
	NEUTRAL
}

@export var faction: Faction = Faction.PLAYER
@export var tab_title: String = "Tab #1"
@export var max_hp: float = 100.0

var archetype_id: String = "standard"
var income_multiplier: float = 1.0
var is_draggable: bool = true
var max_tower_slots: int = 4

var current_hp: float = 100.0
var is_active_focused: bool = false
var is_mouse_hover: bool = false
var is_l_shape_linked: bool = false # true while part of a valid L-shape formation
var is_l_shape_corner: bool = false # true when this tab is the L-tromino vertex (corner)

# Drag state with 10-pixel deadzone
var is_dragging: bool = false
var drag_start_mouse_pos: Vector2 = Vector2.ZERO
var drag_offset: Vector2 = Vector2.ZERO
var original_grid_pos: Vector2i = Vector2i.ZERO
const DRAG_DEADZONE: float = 10.0

# Timers
var inert_timer: float = 0.0 # 3s inert after relocation
var drag_cooldown_timer: float = 0.0 # 15s cooldown per tab (flat pin icon)
var refresh_cooldown_timer: float = 0.0 # 30s cooldown per tab
var refresh_coin_penalty_timer: float = 0.0 # 4s no coin generation after refresh
var shield_timer: float = 0.0 # 4s sacrifice shield invulnerability
var enemy_capture_pause_timer: float = 0.0 # 2s pause when refreshed under attack

# Double click tracking (must be < 250ms)
var last_click_time: float = -10.0
const DOUBLE_CLICK_WINDOW: float = 0.25

# Attached towers
var towers: Array[TabTower] = []
const MAX_TOWERS: int = 4

# Refresh Rush strike burst queue
var pending_refresh_strikes: int = 0
var refresh_strike_interval: float = 0.4
var refresh_strike_timer: float = 0.0
var _hit_flash_tween: Tween = null

# Node references
var grid_manager: GridManager = null
const CursorStrikeScene: PackedScene = preload("res://scenes/battle/cursor_strike/cursor_strike.tscn")
const TowerScene: PackedScene = preload("res://scenes/battle/tower/tower.tscn")

var _pin_sprite: Sprite2D = null
var _pin_base_scale: Vector2 = Vector2.ONE
var pin_sprite: Sprite2D:
	get:
		if _pin_sprite == null:
			_setup_sprites()
		return _pin_sprite

var _shield_sprite: Sprite2D = null
var _shield_base_scale: Vector2 = Vector2.ONE
var shield_sprite: Sprite2D:
	get:
		if _shield_sprite == null:
			_setup_sprites()
		return _shield_sprite

const COLOR_PLAYER := Color(0.239, 0.851, 0.941) # Cyan
const COLOR_RIVAL := Color(1.0, 0.361, 0.541)   # Rose
const COLOR_FOCUS := Color(1.0, 0.776, 0.361)   # Amber

static func _load_atlas(filename: String) -> Texture2D:
	var paths := [
		"res://assets/sprites/" + filename,
		"res://sprites/" + filename
	]
	for p in paths:
		if ResourceLoader.exists(p):
			return load(p) as Texture2D
	return null

# Spawn transient effects inside the shaken gameplay container when a battle is
# present. Standalone test tabs fall back to their current parent.
func _get_world_parent() -> Node:
	if get_tree() == null:
		return get_parent()
	var battle := get_tree().root.find_child("Battle", true, false)
	if battle:
		var world_container := battle.get_node_or_null("WorldContainer")
		if world_container:
			return world_container
	if get_tree().current_scene:
		return get_tree().current_scene
	return get_parent()

func _add_shake_trauma(amount: float) -> void:
	if get_tree() == null:
		return
	var battle := get_tree().root.find_child("Battle", true, false)
	if battle and battle.has_method("add_shake_trauma"):
		battle.add_shake_trauma(amount)

func _colorblind_shapes_enabled() -> bool:
	var gd = get_node_or_null("/root/GameData") if is_inside_tree() else null
	return gd != null and bool(gd.settings.get("colorblind_shapes", false))

func _draw_triangle(center: Vector2, radius: float, color: Color) -> void:
	var pts := PackedVector2Array()
	pts.append(center + Vector2(0.0, -radius))
	pts.append(center + Vector2(radius, radius * 0.8))
	pts.append(center + Vector2(-radius, radius * 0.8))
	draw_colored_polygon(pts, color)

func _draw_square(center: Vector2, half_size: float, color: Color) -> void:
	var pts := PackedVector2Array()
	pts.append(center + Vector2(-half_size, -half_size))
	pts.append(center + Vector2(half_size, -half_size))
	pts.append(center + Vector2(half_size, half_size))
	pts.append(center + Vector2(-half_size, half_size))
	draw_colored_polygon(pts, color)

func _draw_diamond(center: Vector2, radius: float, color: Color) -> void:
	var pts := PackedVector2Array()
	pts.append(center + Vector2(0.0, -radius))
	pts.append(center + Vector2(radius, 0.0))
	pts.append(center + Vector2(0.0, radius))
	pts.append(center + Vector2(-radius, 0.0))
	draw_colored_polygon(pts, color)

func _setup_sprites() -> void:
	if _pin_sprite == null:
		_pin_sprite = get_node_or_null("PinSprite") as Sprite2D
		if _pin_sprite == null:
			_pin_sprite = Sprite2D.new()
			_pin_sprite.name = "PinSprite"
			add_child(_pin_sprite)
		_pin_sprite.modulate = Color.WHITE
		_pin_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var pin_tex := _load_atlas("pin_icon.tres")
		if pin_tex != null:
			_pin_sprite.texture = pin_tex
			var max_dim := maxf(pin_tex.get_width(), pin_tex.get_height())
			if max_dim > 0.0:
				var s := 22.0 / max_dim
				_pin_base_scale = Vector2(s, s)
				_pin_sprite.scale = _pin_base_scale
		_pin_sprite.position = Vector2(-48.0 + 14.0, 40.0 - 22.0)
		_pin_sprite.visible = false
		_pin_sprite.z_index = 5

	if _shield_sprite == null:
		_shield_sprite = get_node_or_null("ShieldSprite") as Sprite2D
		if _shield_sprite == null:
			_shield_sprite = Sprite2D.new()
			_shield_sprite.name = "ShieldSprite"
			add_child(_shield_sprite)
		_shield_sprite.modulate = Color.WHITE
		_shield_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var shield_tex := _load_atlas("shield_icon.tres")
		if shield_tex != null:
			_shield_sprite.texture = shield_tex
			var max_dim := maxf(shield_tex.get_width(), shield_tex.get_height())
			if max_dim > 0.0:
				var s := 56.0 / max_dim
				_shield_base_scale = Vector2(s, s)
				_shield_sprite.scale = _shield_base_scale
		_shield_sprite.position = Vector2(0, 0)
		_shield_sprite.visible = false
		_shield_sprite.z_index = 6

func _update_visual_nodes() -> void:
	if _pin_sprite == null or _shield_sprite == null:
		_setup_sprites()

	# Sliced badge sprites stay full-color and un-tinted; visibility/scale carry state.
	if _pin_sprite:
		_pin_sprite.visible = (drag_cooldown_timer > 0.0)
		_pin_sprite.modulate = Color.WHITE

	if _shield_sprite:
		if is_shielded():
			# Colorblind mode swaps the round shield sprite for a drawn square.
			_shield_sprite.visible = not _colorblind_shapes_enabled()
			var pulse: float = (sin(Time.get_ticks_msec() * 0.008) + 1.0) * 0.5
			_shield_sprite.modulate = Color.WHITE
			_shield_sprite.scale = _shield_base_scale * (1.0 + pulse * 0.055)
		else:
			_shield_sprite.visible = false

func _enter_tree() -> void:
	_setup_sprites()
	_update_visual_nodes()

func _ready() -> void:
	add_to_group("tabs")
	current_hp = max_hp
	_setup_sprites()
	_update_visual_nodes()
	queue_redraw()

func apply_archetype(id: String) -> void:
	var gd = get_node_or_null("/root/GameData") if is_inside_tree() else null
	var def: Dictionary = {}
	if gd and gd.has_method("get_archetype_def"):
		def = gd.get_archetype_def(id)
	else:
		# Fallback definitions mirror GameData.TAB_ARCHETYPES.
		var defs := {
			"standard": {"max_hp": 100.0, "income_mult": 1.0, "can_drag": true, "max_towers": 4},
			"media": {"max_hp": 80.0, "income_mult": 1.35, "can_drag": true, "max_towers": 4},
			"pinned": {"max_hp": 135.0, "income_mult": 1.0, "can_drag": false, "max_towers": 4},
			"devtools": {"max_hp": 100.0, "income_mult": 1.0, "can_drag": true, "max_towers": 3}
		}
		def = defs.get(id, defs["standard"])
	if def.is_empty():
		id = "standard"
		def = {"max_hp": 100.0, "income_mult": 1.0, "can_drag": true, "max_towers": 4}
	archetype_id = id
	max_hp = float(def.get("max_hp", 100.0))
	current_hp = max_hp
	income_multiplier = float(def.get("income_mult", 1.0))
	is_draggable = bool(def.get("can_drag", true))
	max_tower_slots = int(def.get("max_towers", 4))
	queue_redraw()

func set_faction(new_faction: Faction) -> void:
	faction = new_faction
	# Archetype passives are player-only; reset on capture/recapture.
	if new_faction != Faction.PLAYER:
		apply_archetype("standard")

	# A captured tab can never remain the player's focused tab.
	if not is_player():
		is_active_focused = false
		var bm = get_node_or_null("/root/BattleManager") if is_inside_tree() else null
		if bm and bm.active_focused_tab == self:
			bm.clear_focused_tab()

	for t in towers:
		if is_instance_valid(t):
			if t.has_method("sync_faction_from_owner"):
				t.sync_faction_from_owner()
			else:
				t.faction = faction_string()
			if t.has_method("set_active_focus"):
				t.set_active_focus(is_active_focused and is_player())
			elif t.has_method("_update_visuals"):
				t._update_visuals()
			t.queue_redraw()
	_update_visual_nodes()
	queue_redraw()

func is_player() -> bool: return faction == Faction.PLAYER

func _adjacent_to_devtools(grid_pos: Vector2i) -> bool:
	if grid_manager == null:
		return false
	for npos in [grid_pos + Vector2i(1,0), grid_pos + Vector2i(-1,0), grid_pos + Vector2i(0,1), grid_pos + Vector2i(0,-1)]:
		var t = grid_manager.get_tab_at(npos)
		if is_instance_valid(t) and t != self and t.has_method("is_player") and t.is_player() and not (t.has_method("is_inert") and t.is_inert()) and String(t.get("archetype_id")) == "devtools":
			return true
	return false
func is_rival() -> bool: return faction == Faction.RIVAL
func is_neutral() -> bool: return faction == Faction.NEUTRAL

func faction_string() -> String:
	match faction:
		Faction.PLAYER: return "player"
		Faction.RIVAL: return "rival"
		Faction.NEUTRAL: return "neutral"
	return "neutral"

# Explicit ownership helper used by cross-node faction guards. Node.owner is a
# reserved engine property, so gameplay ownership is exposed under this name.
func owner_faction() -> String:
	return faction_string()

func is_owned_by(player_faction: String) -> bool:
	return faction_string() == player_faction
func is_inert() -> bool: return inert_timer > 0.0
func is_shielded() -> bool: return shield_timer > 0.0
func is_alive() -> bool: return current_hp > 0.0

func can_generate_coins() -> bool:
	return is_player() and is_active_focused and not is_inert() and refresh_coin_penalty_timer <= 0.0

# L-shape regeneration is a cooperative buff; only linked player tabs shimmer.
func set_l_shape_linked(linked: bool) -> void:
	if is_l_shape_linked == linked:
		return
	is_l_shape_linked = linked
	queue_redraw()

# Mark this tab as the L-tromino vertex (corner) or clear the flag.
func set_l_shape_corner(corner: bool) -> void:
	if is_l_shape_corner == corner:
		return
	is_l_shape_corner = corner
	queue_redraw()

# Set/cancel the Rival AI lock-on reticle on this tab (0.6s telegraph before strike).
var ai_lock_on: bool = false
func set_ai_lock_on(active: bool) -> void:
	if ai_lock_on == active:
		return
	ai_lock_on = active
	queue_redraw()

func heal(amount: float) -> void:
	if amount <= 0.0 or not is_alive():
		return
	if current_hp >= max_hp:
		return
	current_hp = minf(max_hp, current_hp + amount)
	queue_redraw()

func set_focused(focused: bool) -> void:
	# Only player-owned tabs can carry Active Tab Focus, even if a caller tries
	# to force it directly.
	if focused and not is_player():
		return
	is_active_focused = focused
	for t in towers:
		if is_instance_valid(t) and t.has_method("set_active_focus"):
			t.set_active_focus(focused and is_player())
	_update_visual_nodes()
	queue_redraw()

func _process(delta: float) -> void:
	_update_visual_nodes()

	# Drive the emerald border shimmer while this tab is part of an L-shape.
	if is_l_shape_linked and is_player():
		queue_redraw()

	var hovered := is_player() and not is_dragging and Rect2(Vector2(-48, -40), Vector2(96, 80)).has_point(to_local(get_global_mouse_position()))
	if hovered != is_mouse_hover:
		is_mouse_hover = hovered
		queue_redraw()

	# Tick cooldowns and state timers
	if inert_timer > 0.0:
		inert_timer = maxf(0.0, inert_timer - delta)
		if inert_timer == 0.0 and grid_manager != null:
			grid_manager.check_triangulation()
		queue_redraw()

	if drag_cooldown_timer > 0.0:
		drag_cooldown_timer = maxf(0.0, drag_cooldown_timer - delta)
		queue_redraw()

	if refresh_cooldown_timer > 0.0:
		refresh_cooldown_timer = maxf(0.0, refresh_cooldown_timer - delta)

	if refresh_coin_penalty_timer > 0.0:
		refresh_coin_penalty_timer = maxf(0.0, refresh_coin_penalty_timer - delta)

	if shield_timer > 0.0:
		shield_timer = maxf(0.0, shield_timer - delta)
		queue_redraw()

	if enemy_capture_pause_timer > 0.0:
		enemy_capture_pause_timer = maxf(0.0, enemy_capture_pause_timer - delta)

	# Process Refresh Rush cursor burst (5 strikes over 2 seconds)
	if pending_refresh_strikes > 0:
		refresh_strike_timer -= delta
		if refresh_strike_timer <= 0.0:
			refresh_strike_timer = refresh_strike_interval
			pending_refresh_strikes -= 1
			_launch_mini_cursor_strike()

	# Process attached towers
	var fire_multiplier: float = 1.0
	if is_player():
		if is_active_focused:
			var gd = get_node_or_null("/root/GameData")
			fire_multiplier = gd.get_focus_boost_multiplier() if gd else 1.5
		else:
			fire_multiplier = 0.5 # Unfocused tabs fire at 50% rate
		# DevTools aura: +20% fire rate for orthogonally adjacent friendly tabs.
		if _adjacent_to_devtools(grid_manager.get_tab_grid_pos(self) if grid_manager else Vector2i(-1,-1)):
			fire_multiplier = fire_multiplier * 1.20
	
	var can_fire := not is_inert() and not is_dragging
	for tower in towers:
		if is_instance_valid(tower):
			tower.process_firing(delta, fire_multiplier, can_fire)

	# Follow mouse if actively dragging
	if is_dragging:
		global_position = get_global_mouse_position() - drag_offset

# Input handling with 8-pixel drag deadzone
func _unhandled_input(event: InputEvent) -> void:
	if not is_player():
		return

	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			var local_pos := to_local(mouse_event.global_position)
			var tab_rect := Rect2(Vector2(-48, -40), Vector2(96, 80))
			var close_rect := Rect2(Vector2(28, -38), Vector2(16, 16))

			if mouse_event.pressed:
				if tab_rect.has_point(local_pos):
					# Check close button 'X' click
					if close_rect.has_point(local_pos):
						_on_close_sacrifice_clicked()
						get_viewport().set_input_as_handled()
						return
					
					drag_start_mouse_pos = mouse_event.global_position
					drag_offset = local_pos
			else:
				# Left button released
				if is_dragging:
					_end_drag(mouse_event.global_position)
					get_viewport().set_input_as_handled()
				elif tab_rect.has_point(local_pos):
					# Released within tab without exceeding deadzone -> It's a click!
					_handle_tab_click()
					get_viewport().set_input_as_handled()

	elif event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		var motion_event := event as InputEventMouseMotion
		if not is_dragging and drag_start_mouse_pos != Vector2.ZERO:
			# 8-pixel deadzone check
			if drag_start_mouse_pos.distance_to(motion_event.global_position) >= DRAG_DEADZONE:
				_start_drag()

func _handle_tab_click() -> void:
	if not is_player():
		return
	var now := Time.get_ticks_msec() / 1000.0
	if (now - last_click_time) <= DOUBLE_CLICK_WINDOW:
		# Double Click -> Refresh Rush
		last_click_time = -10.0
		execute_refresh_rush()
	else:
		# Single Click -> Active Tab Focus
		last_click_time = now
		_request_active_focus()

func _request_active_focus() -> void:
	# Active Tab Focus is a player-only action. Rival/Neutral tabs never focus.
	if not is_player():
		return
	var bm = get_node_or_null("/root/BattleManager")
	if bm:
		bm.request_tab_focus(self)
	tab_clicked.emit(self)

# Execute Refresh Rush:
# Resets merge progress, launches 5 cursor strikes, pauses enemy capture 2s, 4s coin penalty
func execute_refresh_rush() -> void:
	if not is_player():
		return
	var bm = get_node_or_null("/root/BattleManager")
	if bm == null or not bm.can_use_refresh_rush():
		return
	if refresh_cooldown_timer > 0.0:
		return
	
	if not bm.use_refresh_rush_charge():
		return

	# Defensive cleanse: cancel any pending rival strike telegraph targeting this tab
	var battle_node := get_tree().root.find_child("Battle", true, false)
	var rival_ai := battle_node.get_node_or_null("RivalAI") if battle_node else null
	if rival_ai and rival_ai.has_method("cancel_telegraph_for_tab"):
		rival_ai.cancel_telegraph_for_tab(self)

	var synth = get_node_or_null("/root/AudioSynth")
	if synth:
		synth.play_refresh_rush()

	# Cooldowns and penalties
	refresh_cooldown_timer = 30.0
	refresh_coin_penalty_timer = 4.0
	enemy_capture_pause_timer = 2.0

	# Apply pending merge progress across attached towers
	merge_available_towers()

	# Queue 5 mini-cursor strikes over 2 seconds
	var gd = get_node_or_null("/root/GameData")
	pending_refresh_strikes = gd.get_refresh_cursor_count() if gd else 5
	refresh_strike_interval = 2.0 / float(pending_refresh_strikes)
	refresh_strike_timer = 0.0
	_launch_mini_cursor_strike()

	tab_double_clicked.emit(self)
	queue_redraw()

func _launch_mini_cursor_strike() -> void:
	var rival_tabs := get_tree().get_nodes_in_group("tabs").filter(func(t): return is_instance_valid(t) and t.has_method("is_rival") and t.is_rival() and t.is_alive())
	if rival_tabs.is_empty():
		return
	
	# Target closest or lowest HP rival tab
	var target: TabBase = rival_tabs[randi() % rival_tabs.size()]
	var strike: CursorStrike = CursorStrikeScene.instantiate()
	strike.init_strike(target, 12.0, "player", true, is_active_focused)
	_get_world_parent().add_child(strike)

func merge_available_towers() -> void:
	merge_cascade()

# Safe Cascade Merge Loop:
# Merges identical tiers (tier < 4) and repeats until no duplicate tiers remain on the tab
func merge_cascade() -> void:
	var merged := true
	while merged:
		merged = false
		for i in range(towers.size()):
			var t1: TabTower = towers[i]
			if not is_instance_valid(t1) or t1.is_queued_for_deletion():
				continue
			if int(t1.tier) >= int(TabTower.Tier.TIER_4):
				continue

			for j in range(i + 1, towers.size()):
				var t2: TabTower = towers[j]
				if not is_instance_valid(t2) or t2.is_queued_for_deletion():
					continue
				if t1.tier == t2.tier and int(t1.tier) < int(TabTower.Tier.TIER_4):
					# Found a duplicate tier pair: remove t2 cleanly
					towers.erase(t2)
					remove_child(t2)
					t2.queue_free()

					# Upgrade surviving turret t1 to tier + 1
					var new_tier: int = int(t1.tier) + 1
					t1.set_tier(new_tier as TabTower.Tier)
					if new_tier == 4 and is_player():
						var bm = get_node_or_null("/root/BattleManager")
						if bm and bm.is_match_active and not bm.is_attract_mode:
							var gd = get_node_or_null("/root/GameData")
							if gd and gd.has_method("unlock_achievement"):
								gd.unlock_achievement("t4_cache_cannon")

					var synth = get_node_or_null("/root/AudioSynth") if is_inside_tree() else null
					if synth:
						synth.play_merge()

					# Repeat loop to check if the new tier matches an existing turret
					merged = true
					break
			if merged:
				break

	# Sort towers descending by tier (e.g. [T4, T3, T2, T1])
	towers.sort_custom(func(a: TabTower, b: TabTower): return int(a.tier) > int(b.tier))
	_reposition_towers()

# Tab Drag Relocation
func _start_drag() -> void:
	if not is_draggable:
		return
	if drag_cooldown_timer > 0.0:
		# On 15s cooldown (pinned), cannot drag
		return
	
	is_dragging = true
	z_index = 20 # Render above other tabs during drag
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector2(1.05, 1.05), 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	var synth = get_node_or_null("/root/AudioSynth")
	if synth:
		synth.play_drag_pickup()

	if grid_manager:
		original_grid_pos = grid_manager.get_tab_grid_pos(self)
		var gd = get_node_or_null("/root/GameData")
		var max_range: int = gd.get_drag_max_range() if gd else 4
		grid_manager.highlight_valid_drop_tiles(self, max_range)

func _end_drag(drop_mouse_pos: Vector2) -> void:
	is_dragging = false
	z_index = 0
	drag_start_mouse_pos = Vector2.ZERO

	var scale_tween := create_tween()
	scale_tween.tween_property(self, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	if grid_manager == null:
		return

	grid_manager.clear_tile_highlights()
	var target_grid_pos := grid_manager.world_to_grid(drop_mouse_pos)
	var gd = get_node_or_null("/root/GameData")
	var max_range: int = gd.get_drag_max_range() if gd else 4
	var cooldown: float = gd.get_drag_cooldown() if gd else 15.0

	if grid_manager.can_relocate_tab_to(self, target_grid_pos, max_range):
		var target_pos := grid_manager.grid_to_world_center(target_grid_pos)
		var current_pos := position
		grid_manager.relocate_tab(self, target_grid_pos, max_range)
		position = current_pos
		var pos_tween := create_tween()
		pos_tween.tween_property(self, "position", target_pos, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		# Trigger inert downtime (scaled by drag_relocation upgrade) and cooldown
		inert_timer = gd.get_drag_inert_duration() if gd else 3.0
		# DevTools adjacent aura reduces post-drag inert downtime by 20%.
		if grid_manager != null and _adjacent_to_devtools(target_grid_pos):
			inert_timer = inert_timer * 0.8
		drag_cooldown_timer = cooldown
		var synth = get_node_or_null("/root/AudioSynth")
		if synth:
			synth.play_drag_drop()
	else:
		# Snap back to original tile
		var return_pos := grid_manager.grid_to_world_center(original_grid_pos)
		var pos_tween := create_tween()
		pos_tween.tween_property(self, "position", return_pos, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	queue_redraw()

# Close Tab Sacrifice Shield
func _on_close_sacrifice_clicked() -> void:
	if not is_player():
		return

	var bm = get_node_or_null("/root/BattleManager")
	# Enforce Close Tab Sacrifice Shield guardrails:
	# Disabled if player has <= 1 tab or < 3 viable grid tiles remain
	if bm and not bm.can_sacrifice_tab(self, grid_manager):
		var synth_err = get_node_or_null("/root/AudioSynth")
		if synth_err and synth_err.has_method("play_defeat"):
			synth_err.play_defeat()
		return

	var synth = get_node_or_null("/root/AudioSynth")
	if synth:
		synth.play_sacrifice()

	# Refund half tower coins (or upgraded ratio)
	var gd = get_node_or_null("/root/GameData")
	var refund_ratio: float = gd.get_sacrifice_refund_ratio() if gd else 0.50
	var shield_duration: float = gd.get_shield_duration() if gd else 4.0

	var total_tower_cost: int = 0
	for t in towers:
		if is_instance_valid(t):
			total_tower_cost += t.get_cost()
	
	var refund_amount: int = int(round(float(total_tower_cost) * refund_ratio))
	if bm:
		bm.add_coins(refund_amount)
		bm.record_player_tab_lost()

	# Prioritizes shielding an L-shape tab for 4.0s
	if grid_manager != null:
		var current_pos := grid_manager.get_tab_grid_pos(self)
		var neighbors := grid_manager.get_adjacent_friendly_tabs(current_pos)
		var target_shield: Node = null
		if bm and bm.has_method("find_best_sacrifice_shield_target"):
			target_shield = bm.find_best_sacrifice_shield_target(self, neighbors)
		elif not neighbors.is_empty():
			target_shield = neighbors[0]

		if target_shield != null and is_instance_valid(target_shield) and target_shield.has_method("apply_sacrifice_shield"):
			target_shield.apply_sacrifice_shield(shield_duration)

		grid_manager.unregister_tab(self)

	_spawn_death_particles()
	_add_shake_trauma(0.55)
	tab_sacrificed.emit(self)
	queue_free()

func apply_sacrifice_shield(duration: float) -> void:
	shield_timer = duration
	queue_redraw()

func take_damage(amount: float, attacker_faction: String, source: String = "") -> void:
	# Hard faction guard: a tab can never be damaged by its own faction.
	if owner_faction() == attacker_faction:
		return

	if is_shielded():
		var synth = get_node_or_null("/root/AudioSynth")
		if synth:
			synth.play_shield_hit()
		return

	if is_inert() and attacker_faction == "player":
		return

	# Paused enemy capture
	if enemy_capture_pause_timer > 0.0 and attacker_faction != "player":
		return

	# Tab hit flash (white for 0.1s) using Tween
	if _hit_flash_tween and _hit_flash_tween.is_valid():
		_hit_flash_tween.kill()
	_hit_flash_tween = create_tween()
	_hit_flash_tween.tween_property(self, "modulate", Color.WHITE, 0.1).from(Color(8.0, 8.0, 8.0, 1.0))

	# Pinned System Tab reduces cursor-strike damage by 25%.
	if archetype_id == "pinned" and source == "strike":
		amount = amount * 0.75

	current_hp = maxf(0.0, current_hp - amount)
	queue_redraw()

	if current_hp <= 0.0:
		if is_player():
			var bm = get_node_or_null("/root/BattleManager")
			if bm:
				bm.record_player_tab_lost()
		_on_tab_death()
		_on_captured(attacker_faction)

func _on_tab_death() -> void:
	_spawn_death_particles()
	var synth = get_node_or_null("/root/AudioSynth")
	if synth and synth.has_method("play_tab_destroyed"):
		synth.play_tab_destroyed()

func _spawn_death_particles() -> void:
	var particles := CPUParticles2D.new()
	particles.emitting = false
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.lifetime = 0.45
	particles.amount = 24
	particles.spread = 180.0
	particles.gravity = Vector2.ZERO
	particles.initial_velocity_min = 60.0
	particles.initial_velocity_max = 140.0
	particles.scale_amount_min = 2.0
	particles.scale_amount_max = 4.5
	particles.color = Color(1.0, 0.4, 0.3) if is_rival() else Color(0.3, 0.8, 1.0)
	particles.global_position = global_position
	var parent_node := _get_world_parent()
	if parent_node:
		parent_node.add_child(particles)
		particles.emitting = true
		get_tree().create_timer(particles.lifetime + 0.1).timeout.connect(particles.queue_free)

func _on_captured(by_faction: String) -> void:
	current_hp = max_hp
	var new_f := Faction.PLAYER if by_faction == "player" else Faction.RIVAL
	set_faction(new_f)
	if by_faction == "player":
		tab_title = _generate_player_tab_title()
		# Neutral tab capture reward: bonus coins + floating popup
		var bm = get_node_or_null("/root/BattleManager")
		if bm:
			bm.add_coins(bm.NEUTRAL_CAPTURE_BONUS)
			_show_capture_popup("+10 CAPTURE!")
	tab_captured.emit(self, by_faction)
	if grid_manager:
		grid_manager.check_triangulation()
	queue_redraw()

func _show_capture_popup(text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", VisualThemeLib.ui_text_font())
	lbl.add_theme_color_override("font_color", VisualThemeLib.EMERALD)
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.position = global_position + Vector2(-30, -40)
	lbl.z_index = 35
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_get_world_parent().add_child(lbl)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 24.0, 0.8)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.8)
	tw.chain().tween_callback(lbl.queue_free)

func _generate_player_tab_title() -> String:
	var existing_numbers: Array[int] = []
	if get_tree() != null:
		var all_tabs := get_tree().get_nodes_in_group("tabs")
		for t in all_tabs:
			if is_instance_valid(t) and t != self and t.has_method("is_player") and t.is_player():
				var title: String = t.tab_title if "tab_title" in t else ""
				if title.begins_with("Tab #"):
					var num_str := title.substr(5).strip_edges()
					if num_str.is_valid_int():
						existing_numbers.append(num_str.to_int())
	var next_num := 1
	while next_num in existing_numbers:
		next_num += 1
	return "Tab #%d" % next_num

func add_tower(tier: TabTower.Tier = TabTower.Tier.TIER_1) -> bool:
	if towers.size() >= max_tower_slots:
		return false
	var tower: TabTower = TowerScene.instantiate()
	tower.tier = tier
	tower.faction = "player" if is_player() else ("rival" if is_rival() else "neutral")
	if tower.has_method("set_active_focus"):
		tower.set_active_focus(is_active_focused and is_player())
	add_child(tower)
	# Towers always inherit ownership from their mounted tab.
	if tower.has_method("sync_faction_from_owner"):
		tower.sync_faction_from_owner()
	towers.append(tower)
	
	# Execute safe cascade merging across existing turrets
	merge_cascade()
	return true

func get_tower_tiers() -> Array[int]:
	var result: Array[int] = []
	for t in towers:
		if is_instance_valid(t) and not t.is_queued_for_deletion():
			result.append(int(t.tier))
	return result

func _reposition_towers() -> void:
	var count := towers.size()
	if count == 0:
		return
	if count == 1:
		towers[0].position = Vector2(0, 10)
	elif count == 2:
		towers[0].position = Vector2(-22, 10)
		towers[1].position = Vector2(22, 10)
	elif count == 3:
		towers[0].position = Vector2(-28, 10)
		towers[1].position = Vector2(0, 10)
		towers[2].position = Vector2(28, 10)
	else:
		var spacing: float = 68.0 / float(count - 1)
		for idx in range(count):
			towers[idx].position = Vector2(-34.0 + (idx * spacing), 10)

func _draw() -> void:
	var tab_w: float = 96.0
	var tab_h: float = 80.0
	var rect := Rect2(-tab_w * 0.5, -tab_h * 0.5, tab_w, tab_h)
	var radius := 10.0
	var colorblind_shapes := _colorblind_shapes_enabled()

	# Faction-tinted glass palette.
	var accent: Color
	var body_top: Color
	var body_bottom: Color
	match faction:
		Faction.PLAYER:
			accent = COLOR_PLAYER if not is_active_focused else COLOR_FOCUS
			body_top = VisualThemeLib.with_alpha(VisualThemeLib.GLASS_FILL_HI, 0.94)
			body_bottom = VisualThemeLib.with_alpha(VisualThemeLib.GLASS_FILL, 0.92)
		Faction.RIVAL:
			accent = COLOR_RIVAL
			body_top = VisualThemeLib.with_alpha(Color(0.25, 0.09, 0.16, 1.0), 0.94)
			body_bottom = VisualThemeLib.with_alpha(Color(0.14, 0.06, 0.11, 1.0), 0.92)
		Faction.NEUTRAL:
			accent = Color(0.58, 0.65, 0.78, 1.0)
			body_top = VisualThemeLib.with_alpha(Color(0.13, 0.16, 0.23, 1.0), 0.92)
			body_bottom = VisualThemeLib.with_alpha(Color(0.08, 0.11, 0.17, 1.0), 0.92)

	var border_col := VisualThemeLib.with_alpha(accent, 0.55)
	var glow_color := accent if is_rival() or is_active_focused else COLOR_PLAYER
	var l_shape_shimmer := 0.0
	if is_l_shape_linked and is_player():
		l_shape_shimmer = (sin(Time.get_ticks_msec() * 0.0055) + 1.0) * 0.5

	# Soft shadow + ambient faction glow behind the card.
	VisualThemeLib.draw_soft_shadow(self, rect, radius, VisualThemeLib.SHADOW, 8.0, 5)
	VisualThemeLib.draw_glow(self, rect.get_center(), 42.0, VisualThemeLib.with_alpha(glow_color, 0.16), 9, 1.0)
	if l_shape_shimmer > 0.0:
		VisualThemeLib.draw_glow(
			self, rect.get_center(), 46.0,
			VisualThemeLib.with_alpha(VisualThemeLib.EMERALD, 0.08 + l_shape_shimmer * 0.08), 8, 1.0
		)

	# Active focus ring (drawn beneath the glass body).
	if is_active_focused and is_player():
		VisualThemeLib.draw_round_rect_outline(
			self, rect.grow(4.0), radius + 4.0,
			VisualThemeLib.with_alpha(COLOR_FOCUS, 0.85), 2.5
		)

	# Glass tab body.
	VisualThemeLib.draw_round_rect_gradient(self, rect, radius, body_top, body_bottom)
	draw_line(
		rect.position + Vector2(8.0, 2.0),
		rect.end - Vector2(8.0, 2.0),
		VisualThemeLib.HIGHLIGHT,
		1.0,
		true
	)

	# Hover / focus accent border.
	if is_mouse_hover and is_player() and not is_active_focused:
		border_col = VisualThemeLib.with_alpha(COLOR_PLAYER, 0.85)
	VisualThemeLib.draw_round_rect_outline(self, rect, radius, border_col, 1.6)
	if l_shape_shimmer > 0.0:
		VisualThemeLib.draw_round_rect_outline(
			self, rect.grow(2.0), radius + 2.0,
			VisualThemeLib.with_alpha(
				VisualThemeLib.EMERALD, 0.34 + l_shape_shimmer * 0.42
			), 1.8
		)

	# Emerald anchor/crown badge on the L-shape corner tab. Colorblind mode uses
	# a diamond silhouette instead of the round crown.
	if is_l_shape_corner and is_player():
		var crown_pulse := (sin(Time.get_ticks_msec() * 0.008) + 1.0) * 0.5
		var crown_center := Vector2(0.0, -tab_h * 0.5 + 10.0)
		VisualThemeLib.draw_glow(
			self, crown_center, 14.0 + crown_pulse * 4.0,
			VisualThemeLib.with_alpha(VisualThemeLib.EMERALD, 0.35 + crown_pulse * 0.25), 8, 1.0
		)
		if colorblind_shapes:
			_draw_diamond(crown_center, 7.0, VisualThemeLib.EMERALD)
			VisualThemeLib.draw_round_rect_outline(
				self, Rect2(crown_center - Vector2(7.0, 7.0), Vector2(14.0, 14.0)), 2.0,
				VisualThemeLib.with_alpha(VisualThemeLib.TEXT_PRIMARY, 0.9), 1.2
			)
		else:
			draw_circle(crown_center, 5.0, VisualThemeLib.EMERALD)
			draw_circle(crown_center, 5.0, VisualThemeLib.with_alpha(VisualThemeLib.TEXT_PRIMARY, 0.9), false, 1.5, true)

	# Colorblind shield badge: square instead of the circular shield sprite.
	if colorblind_shapes and is_shielded():
		var shield_center := Vector2(tab_w * 0.5 - 24.0, -tab_h * 0.5 + 14.0)
		var shield_pulse := (sin(Time.get_ticks_msec() * 0.008) + 1.0) * 0.5
		VisualThemeLib.draw_glow(
			self, shield_center, 13.0 + shield_pulse * 3.0,
			VisualThemeLib.with_alpha(VisualThemeLib.GREEN, 0.34 + shield_pulse * 0.20), 8, 1.0
		)
		_draw_square(shield_center, 6.0 + shield_pulse * 0.6, VisualThemeLib.GREEN)
		VisualThemeLib.draw_round_rect_outline(
			self, Rect2(shield_center - Vector2(7.0, 7.0), Vector2(14.0, 14.0)), 2.0,
			VisualThemeLib.with_alpha(VisualThemeLib.TEXT_PRIMARY, 0.88), 1.2
		)

	# Crimson lock-on reticle when Rival AI is telegraphing a strike on this tab.
	if ai_lock_on:
		var lock_pulse := (sin(Time.get_ticks_msec() * 0.015) + 1.0) * 0.5
		var lock_r := 28.0 + lock_pulse * 6.0
		VisualThemeLib.draw_glow(
			self, Vector2.ZERO, lock_r,
			VisualThemeLib.with_alpha(VisualThemeLib.CRIMSON, 0.30 + lock_pulse * 0.20), 10, 1.0
		)
		draw_circle(Vector2.ZERO, lock_r, VisualThemeLib.CRIMSON, false, 2.0, true)
		draw_circle(Vector2.ZERO, lock_r * 0.5, VisualThemeLib.CRIMSON, false, 1.0, true)

	# Header glass strip.
	var header_rect := Rect2(
		rect.position + Vector2(4.0, 4.0),
		Vector2(rect.size.x - 8.0, 20.0)
	)
	VisualThemeLib.draw_round_rect(
		self, header_rect, 7.0,
		VisualThemeLib.with_alpha(accent, 0.22)
	)
	VisualThemeLib.draw_round_rect_outline(
		self, header_rect, 7.0,
		VisualThemeLib.with_alpha(accent, 0.35), 1.0
	)

	# Favicon dot with a tiny halo.
	var favicon_pos := Vector2(-tab_w * 0.5 + 11.0, -tab_h * 0.5 + 14.0)
	VisualThemeLib.draw_glow(
		self, favicon_pos, 10.0,
		VisualThemeLib.with_alpha(accent, 0.45), 6, 1.0
	)
	if colorblind_shapes and is_rival():
		_draw_triangle(favicon_pos, 6.0, accent)
	else:
		draw_circle(favicon_pos, 3.6, accent)
		draw_circle(favicon_pos, 3.6, VisualThemeLib.BORDER_STRONG, false, 1.0, true)

	# Tab title.
	var font := VisualThemeLib.ui_text_font()
	var text_col := VisualThemeLib.TEXT_PRIMARY if faction != Faction.NEUTRAL else VisualThemeLib.TEXT_SECONDARY

	# Archetype badge (player tabs only).
	if is_player() and archetype_id != "standard":
		var badge_col: Color = VisualThemeLib.CYAN
		var badge_text: String = "▶"
		match archetype_id:
			"media":
				badge_col = VisualThemeLib.PURPLE
				badge_text = "▶"
			"pinned":
				badge_col = VisualThemeLib.AMBER
				badge_text = "📌"
			"devtools":
				badge_col = VisualThemeLib.GREEN
				badge_text = "{}"
		draw_string(
			font,
			Vector2(-tab_w * 0.5 + 4.0, -tab_h * 0.5 + 18.0),
			badge_text,
			HORIZONTAL_ALIGNMENT_LEFT,
			12,
			10,
			badge_col
		)
	draw_string(
		font,
		Vector2(-tab_w * 0.5 + 20.0, -tab_h * 0.5 + 18.0),
		tab_title,
		HORIZONTAL_ALIGNMENT_LEFT,
		48,
		10,
		text_col
	)

	# Close button 'X' (only shown for player tabs).
	if is_player():
		var close_center := Vector2(tab_w * 0.5 - 11.0, -tab_h * 0.5 + 14.0)
		var close_box := Rect2(close_center - Vector2(7.0, 7.0), Vector2(14.0, 14.0))
		VisualThemeLib.draw_round_rect(
			self, close_box, 4.0,
			VisualThemeLib.with_alpha(COLOR_RIVAL, 0.30)
		)
		VisualThemeLib.draw_round_rect_outline(
			self, close_box, 4.0,
			VisualThemeLib.with_alpha(COLOR_RIVAL, 0.75), 1.0
		)
		draw_line(close_center + Vector2(-3.0, -3.0), close_center + Vector2(3.0, 3.0), VisualThemeLib.TEXT_PRIMARY, 1.6, true)
		draw_line(close_center + Vector2(3.0, -3.0), close_center + Vector2(-3.0, 3.0), VisualThemeLib.TEXT_PRIMARY, 1.6, true)

	# HP / capture progress bar.
	var hp_pct := clampf(current_hp / max_hp, 0.0, 1.0)
	var hp_bg_rect := Rect2(-tab_w * 0.5 + 6.0, tab_h * 0.5 - 12.0, tab_w - 12.0, 7.0)
	var hp_fill_rect := Rect2(hp_bg_rect.position, Vector2(hp_bg_rect.size.x * hp_pct, hp_bg_rect.size.y))
	var hp_col := VisualThemeLib.GREEN if hp_pct > 0.45 else (VisualThemeLib.AMBER if hp_pct > 0.2 else COLOR_RIVAL)
	VisualThemeLib.draw_round_rect(self, hp_bg_rect, 3.5, Color(0.02, 0.04, 0.08, 0.82))
	if hp_fill_rect.size.x > 0.0:
		VisualThemeLib.draw_round_rect(
			self, hp_fill_rect, 3.5,
			VisualThemeLib.with_alpha(hp_col, 0.88)
		)
	VisualThemeLib.draw_round_rect_outline(
		self, hp_bg_rect, 3.5,
		VisualThemeLib.with_alpha(accent, 0.35), 1.0
	)

	# Inert downtime overlay (3s relocation downtime).
	if is_inert():
		VisualThemeLib.draw_round_rect(
			self, rect, radius,
			Color(0.02, 0.04, 0.08, 0.78)
		)
		VisualThemeLib.draw_round_rect_outline(
			self, rect, radius,
			VisualThemeLib.with_alpha(COLOR_FOCUS, 0.55), 1.5
		)
		draw_string(
			font,
			Vector2(-34.0, 4.0),
			"INERT (%.1fs)" % inert_timer,
			HORIZONTAL_ALIGNMENT_CENTER,
			-1,
			10,
			COLOR_FOCUS
		)