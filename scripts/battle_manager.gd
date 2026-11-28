class_name BattleManagerSingleton
extends Node

# BattleManager - Match-only state Autoload singleton
# Holds 3-minute countdown, match coins, Refresh Rush charges, active tab focus reference, and L-shape hold state.

signal coins_changed(new_amount: int)
signal match_time_updated(seconds_remaining: float)
signal refresh_charges_changed(remaining: int, max_charges: int)
signal active_tab_focus_changed(focused_tab: Node)
signal focus_transition_started(target_tab: Node, duration: float)
signal triangulation_hold_updated(current_hold: float, target_hold: float)
signal triangulation_completed()
signal match_ended(victory: bool, reason: String)
signal endless_stats_updated(survival_time: float, wave: int, score: int)
signal triangulation_purge_triggered(purge_count: int)

const BASE_MATCH_DURATION: float = 180.0 # 3 minutes
const TRIANGULATION_TARGET_TIME: float = 30.0 # 30 seconds hold
const TOWER_COST: int = 20
const L_SHAPE_HEAL_PER_SECOND: float = 2.0

# Centralized combat & economy constants
const PLAYER_STRIKE_COST: int = 15
const PLAYER_STRIKE_DAMAGE: float = 25.0
const RIVAL_STRIKE_DAMAGE: float = 18.0
const ENEMY_KILL_BOUNTY: int = 8
const NEUTRAL_CAPTURE_BONUS: int = 10

var is_match_active: bool = false
# Attract-mode skirmishes drive the same combat systems but never touch
# persisted progression or award pins.
var is_attract_mode: bool = false
var match_time_remaining: float = BASE_MATCH_DURATION
var coins: int = 60
var refresh_rush_charges: int = 2
var max_refresh_rush_charges: int = 2
var tabs_lost_this_match: int = 0

# Active Tab Focus (Single active tab reference)
var active_focused_tab: Node = null
var pending_focus_tab: Node = null
var focus_transition_timer: float = 0.0
var focus_transition_duration: float = 1.0

# Triangulation Hold state
var is_triangulation_holding: bool = false
var triangulation_hold_time: float = 0.0
var triangulation_nodes: Array = [] # [Node, Node, Node] forming the L-shape

# Income ticker
var coin_tick_accumulator: float = 0.0
const COIN_TICK_INTERVAL: float = 1.0

# --- Endless Stress-Test survival mode ---------------------------------------
var is_endless_mode: bool = false
var survival_time: float = 0.0
var endless_wave: int = 1
var endless_score: int = 0
var triangulation_purges: int = 0
# Set by end_match() so the HUD can highlight a new personal best.
var endless_new_record: bool = false
var _endless_score_accumulator: float = 0.0

const ENDLESS_WAVE_INTERVAL: float = 30.0
const ENDLESS_PURGE_SCORE: int = 500
const ENDLESS_PURGE_COINS: int = 25
const ENDLESS_KILL_SCORE_PER_WAVE: int = 50

func _process(delta: float) -> void:
	if not is_match_active:
		return

	# Tabs can be destroyed or captured mid-match; drop stale focus references
	# before they reach any typed helper or the HUD.
	if active_focused_tab != null and not is_instance_valid(active_focused_tab):
		clear_focused_tab()
	if pending_focus_tab != null and not is_instance_valid(pending_focus_tab):
		pending_focus_tab = null

	# Reward a maintained L-shape formation with slow allied regeneration.
	_update_l_shape_regeneration(delta)

	if is_endless_mode:
		_process_endless(delta)
		if not is_match_active:
			return
	else:
		# Tick match countdown timer (3 minutes)
		match_time_remaining = maxf(0.0, match_time_remaining - delta)
		match_time_updated.emit(match_time_remaining)
		if match_time_remaining <= 0.0:
			end_match(false, "Time expired! The 3-minute battle ended.")
			return

	# Tick 1-second Focus switch transition
	if pending_focus_tab != null:
		focus_transition_timer -= delta
		if focus_transition_timer <= 0.0:
			_apply_focused_tab(pending_focus_tab)
			pending_focus_tab = null

	# Tick focused tab passive coin generation (+50% bonus or upgraded rate)
	coin_tick_accumulator += delta
	if coin_tick_accumulator >= COIN_TICK_INTERVAL:
		coin_tick_accumulator -= COIN_TICK_INTERVAL
		if active_focused_tab != null and is_player_owned_tab(active_focused_tab):
			var boost_mult: float = 1.5
			var gd = _get_game_data()
			if gd:
				boost_mult = gd.get_focus_boost_multiplier()
			# If the tab is currently inert from relocation or penalised by refresh, no coins
			if active_focused_tab.has_method("can_generate_coins") and active_focused_tab.can_generate_coins():
				var income_mult: float = 1.0
				if "income_multiplier" in active_focused_tab:
					income_mult = float(active_focused_tab.income_multiplier)
				var income: int = int(round(4.0 * boost_mult * income_mult))
				add_coins(income)

	# Triangulation Hold Tick
	if is_triangulation_holding:
		triangulation_hold_time += delta
		triangulation_hold_updated.emit(triangulation_hold_time, TRIANGULATION_TARGET_TIME)
		if triangulation_hold_time >= TRIANGULATION_TARGET_TIME:
			if is_endless_mode:
				# Defrag purge: reward the hold, keep the L-shape alive.
				triangulation_purges += 1
				triangulation_hold_time = 0.0
				endless_score += ENDLESS_PURGE_SCORE * triangulation_purges
				add_coins(ENDLESS_PURGE_COINS)
				triangulation_hold_updated.emit(triangulation_hold_time, TRIANGULATION_TARGET_TIME)
				triangulation_purge_triggered.emit(triangulation_purges)
				var synth = _get_audio_synth()
				if synth and synth.has_method("play_triangulation_start"):
					synth.play_triangulation_start()
				endless_stats_updated.emit(survival_time, endless_wave, endless_score)
			else:
				is_triangulation_holding = false
				triangulation_completed.emit()
				end_match(true, "Tab Bar Triangulation Victory! Held L-formation for 30s.")

func _get_game_data() -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/GameData")
	return null

func _get_audio_synth() -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/AudioSynth")
	return null

func start_match(endless: bool = false) -> void:
	is_match_active = true
	is_endless_mode = endless
	match_time_remaining = BASE_MATCH_DURATION
	coins = 60
	tabs_lost_this_match = 0
	survival_time = 0.0
	endless_wave = 1
	endless_score = 0
	triangulation_purges = 0
	endless_new_record = false
	_endless_score_accumulator = 0.0
	var gd = _get_game_data()
	max_refresh_rush_charges = gd.get_max_refresh_charges() if gd else 2
	refresh_rush_charges = max_refresh_rush_charges
	active_focused_tab = null
	pending_focus_tab = null
	focus_transition_timer = 0.0
	is_triangulation_holding = false
	triangulation_hold_time = 0.0
	_clear_l_shape_links()
	triangulation_nodes.clear()
	coin_tick_accumulator = 0.0

	coins_changed.emit(coins)
	match_time_updated.emit(match_time_remaining)
	refresh_charges_changed.emit(refresh_rush_charges, max_refresh_rush_charges)
	active_tab_focus_changed.emit(null)
	triangulation_hold_updated.emit(0.0, TRIANGULATION_TARGET_TIME)
	endless_stats_updated.emit(survival_time, endless_wave, endless_score)

func set_attract_mode(enabled: bool) -> void:
	is_attract_mode = enabled

# Endless survival timer, wave escalation and passive score. Called each frame
# while a stress-test match is running.
func _process_endless(delta: float) -> void:
	survival_time += delta
	# Passive survival score via float accumulator (10 pts/sec).
	_endless_score_accumulator += delta * 10.0
	while _endless_score_accumulator >= 1.0:
		_endless_score_accumulator -= 1.0
		endless_score += 1

	# Wave escalation every 30s.
	var new_wave := 1 + int(survival_time / ENDLESS_WAVE_INTERVAL)
	if new_wave > endless_wave:
		endless_wave = new_wave
		endless_score += endless_wave * 100

	# Endless defeat: only when the player has no living player-owned tabs.
	var player_alive := 0
	if is_inside_tree() and get_tree() != null:
		for tab in get_tree().get_nodes_in_group("tabs"):
			if is_instance_valid(tab) and not tab.is_queued_for_deletion() and tab.has_method("is_player") and tab.is_player() and tab.has_method("is_alive") and tab.is_alive():
				player_alive += 1
	if player_alive == 0:
		end_match(false, "All player tabs overwhelmed in Endless Stress-Test!")
		return

	endless_stats_updated.emit(survival_time, endless_wave, endless_score)

# Tears down match state without awarding rewards or emitting match_ended.
# Used when leaving the attract-mode title screen or switching views.
func reset_match() -> void:
	is_match_active = false
	is_attract_mode = false
	is_endless_mode = false
	match_time_remaining = BASE_MATCH_DURATION
	coins = 60
	refresh_rush_charges = 2
	max_refresh_rush_charges = 2
	tabs_lost_this_match = 0
	active_focused_tab = null
	pending_focus_tab = null
	focus_transition_timer = 0.0
	is_triangulation_holding = false
	triangulation_hold_time = 0.0
	survival_time = 0.0
	endless_wave = 1
	endless_score = 0
	triangulation_purges = 0
	endless_new_record = false
	_endless_score_accumulator = 0.0
	_clear_l_shape_links()
	triangulation_nodes.clear()
	coin_tick_accumulator = 0.0
	match_time_updated.emit(match_time_remaining)
	refresh_charges_changed.emit(refresh_rush_charges, max_refresh_rush_charges)
	active_tab_focus_changed.emit(null)
	triangulation_hold_updated.emit(0.0, TRIANGULATION_TARGET_TIME)

func record_player_tab_lost() -> void:
	tabs_lost_this_match += 1

func can_sacrifice_tab(tab: Variant, grid: Node = null) -> bool:
	if not is_instance_valid(tab) or tab.is_queued_for_deletion():
		return false
	# Disabled if player has <= 1 tab
	var player_tabs: Array = []
	if tab.is_inside_tree() and tab.get_tree() != null:
		player_tabs = tab.get_tree().get_nodes_in_group("tabs").filter(
			func(t): return is_instance_valid(t) and not t.is_queued_for_deletion() and t.has_method("is_player") and t.is_player() and t.is_alive()
		)
	elif tab.get_parent() != null:
		player_tabs = tab.get_parent().get_children().filter(
			func(t): return is_instance_valid(t) and not t.is_queued_for_deletion() and t.has_method("is_player") and t.is_player() and t.is_alive()
		)
	else:
		player_tabs = [tab]
	if player_tabs.size() <= 1:
		return false

	# Disabled if < 3 viable grid tiles remain
	var gm = grid if grid != null else (tab.grid_manager if "grid_manager" in tab else null)
	if gm != null and "tiles" in gm:
		var empty_count := 0
		for cell_pos in gm.tiles.keys():
			if gm.has_method("is_blocked") and gm.is_blocked(cell_pos):
				continue
			if gm.has_method("get_tab_at") and gm.get_tab_at(cell_pos) == null:
				empty_count += 1
		if empty_count < 3:
			return false
	return true

func find_best_sacrifice_shield_target(source_tab: Variant, adjacent_tabs: Array) -> Node:
	if adjacent_tabs.is_empty():
		return null
	# Prioritizes shielding an L-shape tab
	for tab in adjacent_tabs:
		if is_instance_valid(tab) and tab in triangulation_nodes:
			return tab
	for tab in adjacent_tabs:
		if is_instance_valid(tab) and tab != source_tab:
			return tab
	return null

func add_coins(amount: int) -> void:
	if amount <= 0:
		return
	coins += amount
	coins_changed.emit(coins)

func add_endless_score(amount: int) -> void:
	if amount <= 0:
		return
	endless_score += amount
	endless_stats_updated.emit(survival_time, endless_wave, endless_score)

func spend_coins(amount: int) -> bool:
	if coins >= amount:
		coins -= amount
		coins_changed.emit(coins)
		return true
	return false

func is_player_owned_tab(tab: Variant) -> bool:
	if not is_instance_valid(tab) or tab.is_queued_for_deletion():
		return false
	if not tab.has_method("owner_faction") or not tab.has_method("is_player"):
		return false
	return String(tab.owner_faction()) == "player" and bool(tab.is_player())

func can_build_tower_on(tab: Variant) -> bool:
	return (
		is_match_active
		and is_player_owned_tab(tab)
		and tab.has_method("add_tower")
		and coins >= TOWER_COST
	)

func try_build_tower_on_focused_tab() -> bool:
	if not can_build_tower_on(active_focused_tab):
		return false
	if not spend_coins(TOWER_COST):
		return false
	active_focused_tab.add_tower(TabTower.Tier.TIER_1)
	return true

func request_tab_focus(tab: Variant) -> void:
	if tab == null:
		clear_focused_tab()
		return
	if not is_match_active:
		return
	if not is_player_owned_tab(tab):
		# Rival and Neutral tabs must never become the focused tab.
		if active_focused_tab == tab:
			clear_focused_tab()
		return
	if tab == active_focused_tab:
		return

	var gd = _get_game_data()
	focus_transition_duration = gd.get_focus_switch_delay() if gd else 1.0
	pending_focus_tab = tab
	focus_transition_timer = focus_transition_duration
	focus_transition_started.emit(tab, focus_transition_duration)
	var synth = _get_audio_synth()
	if synth:
		synth.play_focus_switch()

func _apply_focused_tab(tab: Variant) -> void:
	if tab != null and (not is_instance_valid(tab) or not is_player_owned_tab(tab)):
		# Ownership can change during the 1s transition (e.g. capture); abort.
		if active_focused_tab == tab:
			clear_focused_tab()
		return

	if active_focused_tab != null and is_instance_valid(active_focused_tab):
		if active_focused_tab.has_method("set_focused"):
			active_focused_tab.set_focused(false)

	active_focused_tab = tab
	if active_focused_tab != null and is_instance_valid(active_focused_tab):
		if active_focused_tab.has_method("set_focused"):
			active_focused_tab.set_focused(true)

	active_tab_focus_changed.emit(active_focused_tab)
	var synth = _get_audio_synth()
	if synth:
		synth.play_focus_active()

func clear_focused_tab() -> void:
	if active_focused_tab != null and is_instance_valid(active_focused_tab):
		if active_focused_tab.has_method("set_focused"):
			active_focused_tab.set_focused(false)
	active_focused_tab = null
	pending_focus_tab = null
	active_tab_focus_changed.emit(null)

func can_use_refresh_rush() -> bool:
	return is_match_active and refresh_rush_charges > 0

func use_refresh_rush_charge() -> bool:
	if not can_use_refresh_rush():
		return false
	refresh_rush_charges -= 1
	refresh_charges_changed.emit(refresh_rush_charges, max_refresh_rush_charges)
	return true

# Heal only valid, living player tabs that are currently part of the L-shape.
# Damaged or enemy tabs are skipped, and no tower fire is redirected here.
func _update_l_shape_regeneration(delta: float) -> void:
	for tab in triangulation_nodes:
		if not is_instance_valid(tab) or tab.is_queued_for_deletion():
			continue
		if not tab.has_method("is_player") or not tab.is_player():
			continue
		if tab.has_method("is_alive") and not tab.is_alive():
			continue
		if tab.has_method("set_l_shape_linked"):
			tab.set_l_shape_linked(true)
		if tab.has_method("heal"):
			tab.heal(L_SHAPE_HEAL_PER_SECOND * delta)

func _clear_l_shape_links() -> void:
	for tab in triangulation_nodes:
		if is_instance_valid(tab) and tab.has_method("set_l_shape_linked"):
			tab.set_l_shape_linked(false)

func update_triangulation_status(is_l_formed: bool, l_tabs: Array) -> void:
	if not is_match_active:
		return

	var synth = _get_audio_synth()
	if is_l_formed:
		_clear_l_shape_links()
		triangulation_nodes = l_tabs
		for tab in triangulation_nodes:
			if is_instance_valid(tab) and tab.has_method("set_l_shape_linked"):
				tab.set_l_shape_linked(true)
		if not is_triangulation_holding:
			is_triangulation_holding = true
			if synth:
				synth.play_triangulation_start()
	else:
		_clear_l_shape_links()
		if is_triangulation_holding:
			is_triangulation_holding = false
			# Reset hold timer when formation is broken
			triangulation_hold_time = 0.0
			triangulation_hold_updated.emit(0.0, TRIANGULATION_TARGET_TIME)
			if synth:
				synth.play_triangulation_lost()
		triangulation_nodes.clear()

func end_match(victory: bool, reason: String) -> void:
	if not is_match_active:
		return
	is_match_active = false
	is_triangulation_holding = false
	_clear_l_shape_links()
	triangulation_nodes.clear()

	var synth = _get_audio_synth()
	var gd = _get_game_data()
	var pins_earned: int = 0
	if is_endless_mode:
		# Endless runs always end in defeat (overwhelmed).
		victory = false
		if survival_time >= 60.0:
			pins_earned = clampi(int(survival_time / 60.0), 1, 5)
		else:
			pins_earned = 0
		if gd and not is_attract_mode:
			if pins_earned > 0:
				gd.add_pins(pins_earned)
			endless_new_record = gd.record_endless_run(endless_score, survival_time, endless_wave, triangulation_purges)
			if endless_wave >= 5:
				gd.unlock_achievement("endless_survivor")
			if triangulation_purges >= 3:
				gd.unlock_achievement("defrag_master")
		if synth:
			synth.play_defeat()
	elif victory:
		pins_earned = 1 # 1 base
		if tabs_lost_this_match == 0:
			pins_earned += 1 # +1 for zero tabs lost
		if match_time_remaining >= 60.0: # +1 for winning under 2:00
			pins_earned += 1
		pins_earned = clampi(pins_earned, 1, 3)
		if gd and not is_attract_mode:
			gd.record_battle_result(true, pins_earned)
			gd.unlock_next_stage()
			gd.unlock_achievement("first_triangulation")
			if tabs_lost_this_match == 0:
				gd.unlock_achievement("flawless_session")
			if match_time_remaining >= 60.0:
				gd.unlock_achievement("speed_runner")
		if synth:
			synth.play_victory()
	else:
		pins_earned = 0
		if gd and not is_attract_mode:
			gd.record_battle_result(false, 0)
		if synth:
			synth.play_defeat()

	match_ended.emit(victory, reason)
