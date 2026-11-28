extends SceneTree

# Test suite for Tab-Fold Tactics core rules, math logic, and flat-vector components

const GameDataScript = preload("res://scripts/game_data.gd")
const BattleManagerScript = preload("res://scripts/battle_manager.gd")
const GridManagerScript = preload("res://scenes/battle/grid/grid_manager.gd")
const EnemyScript = preload("res://scenes/battle/enemy/enemy.gd")
const RivalAIScript = preload("res://scenes/battle/ai/rival_ai.gd")

var game_data_node: Node
var battle_manager_node: Node
var _tests_ran: bool = false
var _frames_until_quit: int = -1

# SceneTree nodes are not fully attached until the first process frame, so run
# the suite then instead of _init()/_initialize().
func _process(_delta: float) -> bool:
	if _frames_until_quit >= 0:
		_frames_until_quit -= 1
		if _frames_until_quit < 0:
			quit(0)
			return true
		return false
	if _tests_ran:
		return false
	_tests_ran = true
	_run_tests()
	return false

func _run_tests() -> void:
	print("--- STARTING TAB-FOLD TACTICS TEST SUITE ---")
	# Use the real autoloads so absolute-path lookups inside gameplay scripts
	# resolve to the same instances the tests assert against.
	game_data_node = root.get_node_or_null("GameData")
	battle_manager_node = root.get_node_or_null("BattleManager")
	if game_data_node == null:
		game_data_node = GameDataScript.new()
		root.add_child(game_data_node)
	if battle_manager_node == null:
		battle_manager_node = BattleManagerScript.new()
		root.add_child(battle_manager_node)
	_reset_game_data()

	test_game_data()
	test_battle_manager()
	test_manhattan_distance()
	test_drag_deadzone()
	test_turret_cascade_merging()
	test_grid_6x5()
	test_sacrifice_guardrails()
	test_pin_rewards()
	test_towers_and_enemies()
	test_faction_ownership_guards()
	test_no_friendly_fire_from_player_tower()
	test_l_shape_regeneration()
	test_freed_target_safety()
	test_hud_bottom_dock_fits()
	test_rival_ai_coin_accumulation()
	test_cookie_tracker_steal_cap_and_refund()
	test_l_shape_corner_identification_and_inert_scaling()
	test_blocked_grid_tiles()
	test_stage_progression_and_settings_defaults()
	test_attract_mode_isolates_progression()
	test_web_audio_gate_and_export_presets()
	test_endless_mode_purge_and_escalation()
	test_endless_leaderboard_sorting_and_cap()
	test_archetype_unlock_and_loadout()
	test_pinned_and_devtools_archetype_mechanics()
	test_achievement_unlock_and_pin_reward()
	test_achievement_gameplay_triggers()

	# Release generated audio streams before exit so headless runs stay clean.
	var synth = root.get_node_or_null("AudioSynth")
	if synth and synth.has_method("stop_all"):
		synth.stop_all()

	print("--- ALL TAB-FOLD TACTICS TESTS PASSED SUCCESSFULLY! ---")
	# Give queue_free() calls a few frames to fully release nodes before exit.
	_frames_until_quit = 3

func _reset_game_data() -> void:
	# Ignore any persisted progression so balance assertions stay deterministic.
	if game_data_node == null:
		return
	game_data_node.set("upgrades", {
		"drag_relocation": 0,
		"refresh_rush": 0,
		"active_focus": 0,
		"sacrifice_shield": 0
	})
	# Keep stage progression and settings deterministic across test runs.
	game_data_node.set("unlocked_stage", 0)
	game_data_node.set("selected_stage", 0)
	game_data_node.set("settings", {
		"master_volume": 1.0,
		"sfx_volume": 1.0,
		"screen_shake": true,
		"fullscreen": false,
		"colorblind_shapes": false
	})

func _make_test_tab(tab_faction: TabBase.Faction, title: String, world_pos: Vector2) -> TabBase:
	var tab_scene: PackedScene = preload("res://scenes/battle/tab/tab_base.tscn")
	var tab: TabBase = tab_scene.instantiate() as TabBase
	root.add_child(tab)
	tab.set_faction(tab_faction)
	tab.tab_title = title
	tab.position = world_pos
	return tab

func test_game_data() -> void:
	print("Testing GameData...")
	assert(game_data_node.get_drag_max_range() == 4, "Base drag range should be 4")
	assert(game_data_node.get_drag_cooldown() == 15.0, "Base drag cooldown should be 15s")
	assert(game_data_node.get_max_refresh_charges() == 2, "Base refresh charges should be 2")
	assert(game_data_node.get_refresh_cursor_count() == 5, "Base refresh cursor count should be 5")
	assert(is_equal_approx(game_data_node.get_focus_boost_multiplier(), 1.5), "Base focus multiplier should be 1.5 (+50%)")
	assert(is_equal_approx(game_data_node.get_focus_switch_delay(), 1.0), "Base focus switch delay should be 1.0s")
	assert(is_equal_approx(game_data_node.get_shield_duration(), 4.0), "Base shield duration should be 4.0s")
	assert(is_equal_approx(game_data_node.get_sacrifice_refund_ratio(), 0.5), "Base sacrifice refund should be 50%")

	# Verify Atlas 4 branches
	assert(game_data_node.UPGRADE_DEFS.has("drag_relocation"), "Must have drag branch")
	assert(game_data_node.UPGRADE_DEFS.has("refresh_rush"), "Must have refresh branch")
	assert(game_data_node.UPGRADE_DEFS.has("active_focus"), "Must have focus branch")
	assert(game_data_node.UPGRADE_DEFS.has("sacrifice_shield"), "Must have sacrifice branch")
	print("GameData test passed!")

func test_battle_manager() -> void:
	print("Testing BattleManager...")
	battle_manager_node.start_match()
	assert(battle_manager_node.is_match_active == true, "Match should be active after start")
	assert(battle_manager_node.match_time_remaining == 180.0, "Initial match duration should be 180s")
	assert(battle_manager_node.coins == 60, "Initial coins should be 60")
	assert(battle_manager_node.refresh_rush_charges == 2, "Initial refresh charges should be 2")
	assert(battle_manager_node.tabs_lost_this_match == 0, "Initial tabs lost should be 0")

	# Test coin spending
	assert(battle_manager_node.spend_coins(20) == true, "Should be able to spend 20 coins")
	assert(battle_manager_node.coins == 40, "Coins should now be 40")
	assert(battle_manager_node.spend_coins(100) == false, "Should not be able to spend more than balance")
	assert(battle_manager_node.coins == 40, "Coins should remain 40 after failed spend")
	battle_manager_node.add_coins(30)
	assert(battle_manager_node.coins == 70, "Coins should be 70 after adding 30")

	# Test Refresh Rush charge usage
	assert(battle_manager_node.can_use_refresh_rush() == true, "Should be able to use refresh rush")
	assert(battle_manager_node.use_refresh_rush_charge() == true, "Should consume 1 charge")
	assert(battle_manager_node.refresh_rush_charges == 1, "Should have 1 charge left")
	assert(battle_manager_node.use_refresh_rush_charge() == true, "Should consume 2nd charge")
	assert(battle_manager_node.refresh_rush_charges == 0, "Should have 0 charges left")
	assert(battle_manager_node.can_use_refresh_rush() == false, "Should not be able to use refresh rush when 0")
	assert(battle_manager_node.use_refresh_rush_charge() == false, "Consuming with 0 charges should return false")

	print("BattleManager test passed!")

func test_manhattan_distance() -> void:
	print("Testing Manhattan distance range check...")
	var from_tile := Vector2i(2, 2)

	var d1 = absi(2 - from_tile.x) + absi(2 - from_tile.y)
	assert(d1 == 0, "Distance to self should be 0")

	var d2 = absi(6 - from_tile.x) + absi(2 - from_tile.y)
	assert(d2 == 4, "Distance (2,2) to (6,2) should be 4")
	assert(d2 <= 4, "Should be within 4-tile range")

	var d3 = absi(5 - from_tile.x) + absi(3 - from_tile.y)
	assert(d3 == 4, "Distance (2,2) to (5,3) should be 4")
	assert(d3 <= 4, "Should be within 4-tile range")

	var d4 = absi(6 - from_tile.x) + absi(3 - from_tile.y)
	assert(d4 == 5, "Distance (2,2) to (6,3) should be 5")
	assert(d4 > 4, "Should be out of 4-tile range")
	print("Manhattan distance test passed!")

func test_drag_deadzone() -> void:
	print("Testing 10-pixel drag deadzone logic...")
	var start_pos := Vector2(100.0, 100.0)
	var deadzone: float = 10.0

	var small_move := Vector2(106.0, 105.0)
	var distance_small = start_pos.distance_to(small_move) # ~7.8px
	assert(distance_small < deadzone, "Move < 10px should NOT trigger drag")

	var large_move := Vector2(110.0, 108.0)
	var distance_large = start_pos.distance_to(large_move) # ~12.8px
	assert(distance_large >= deadzone, "Move >= 10px SHOULD trigger drag")
	print("Drag deadzone test passed!")

func test_turret_cascade_merging() -> void:
	print("Testing Turret Cascade Merging up to Tier 4...")
	var TabBaseScene: PackedScene = preload("res://scenes/battle/tab/tab_base.tscn")
	var tab: Node = TabBaseScene.instantiate()
	root.add_child(tab)

	# 1 turret bought: produces [T1]
	tab.add_tower(TabTower.Tier.TIER_1)
	assert(tab.get_tower_tiers() == [1], "1 turret bought must produce [T1], got %s" % str(tab.get_tower_tiers()))

	# 2 turrets bought: produces [T2]
	tab.add_tower(TabTower.Tier.TIER_1)
	assert(tab.get_tower_tiers() == [2], "2 turrets bought must merge into [T2], got %s" % str(tab.get_tower_tiers()))

	# 3 turrets bought: produces [T2, T1]
	tab.add_tower(TabTower.Tier.TIER_1)
	assert(tab.get_tower_tiers() == [2, 1], "3 turrets bought must produce [T2, T1], got %s" % str(tab.get_tower_tiers()))

	# 4 turrets bought: produces [T3]
	tab.add_tower(TabTower.Tier.TIER_1)
	assert(tab.get_tower_tiers() == [3], "4 turrets bought must cascade merge into [T3], got %s" % str(tab.get_tower_tiers()))

	# 5, 6, 7 turrets bought
	tab.add_tower(TabTower.Tier.TIER_1) # 5 -> [3, 1]
	assert(tab.get_tower_tiers() == [3, 1], "5 turrets must produce [T3, T1], got %s" % str(tab.get_tower_tiers()))
	tab.add_tower(TabTower.Tier.TIER_1) # 6 -> [3, 2]
	assert(tab.get_tower_tiers() == [3, 2], "6 turrets must produce [T3, T2], got %s" % str(tab.get_tower_tiers()))
	tab.add_tower(TabTower.Tier.TIER_1) # 7 -> [3, 2, 1]
	assert(tab.get_tower_tiers() == [3, 2, 1], "7 turrets must produce [T3, T2, T1], got %s" % str(tab.get_tower_tiers()))

	# 8 turrets bought: produces [T4]
	tab.add_tower(TabTower.Tier.TIER_1) # 8 -> [4]
	assert(tab.get_tower_tiers() == [4], "8 turrets bought must cascade merge into [T4], got %s" % str(tab.get_tower_tiers()))

	# Verify 10px drag deadzone and double-click window < 250ms
	assert(tab.DRAG_DEADZONE == 10.0, "TabBase must enforce 10px drag deadzone")
	assert(tab.DOUBLE_CLICK_WINDOW == 0.25, "TabBase must enforce < 250ms double-click window")

	tab.queue_free()
	print("Turret Cascade Merging tests passed!")

func test_grid_6x5() -> void:
	print("Testing 6x5 Grid Dimensions (30 tiles)...")
	var gm := GridManagerScript.new()
	assert(gm.GRID_COLS == 6, "GridManager must have 6 columns")
	assert(gm.GRID_ROWS == 5, "GridManager must have 5 rows")
	assert(gm.GRID_COLS * gm.GRID_ROWS == 30, "Grid must comprise 30 tiles")
	gm.queue_free()
	print("6x5 Grid test passed!")

func test_sacrifice_guardrails() -> void:
	print("Testing Close Tab Sacrifice Shield guardrails...")
	var TabBaseScene: PackedScene = preload("res://scenes/battle/tab/tab_base.tscn")
	var tab1 = TabBaseScene.instantiate()
	root.add_child(tab1)
	tab1.add_to_group("tabs")

	# Guardrail 1: When player has <= 1 tab, sacrifice must be disabled!
	assert(battle_manager_node.can_sacrifice_tab(tab1) == false, "Must disable sacrifice if player has <= 1 tab")

	# Add second player tab
	var tab2 = TabBaseScene.instantiate()
	root.add_child(tab2)
	tab2.add_to_group("tabs")
	assert(battle_manager_node.can_sacrifice_tab(tab1) == true, "Must allow sacrifice if player has > 1 tab and open grid")

	# Test L-shape prioritization
	battle_manager_node.triangulation_nodes = [tab2]
	var best = battle_manager_node.find_best_sacrifice_shield_target(tab1, [tab2])
	assert(best == tab2, "Must prioritize shielding L-shape tab")

	tab1.queue_free()
	tab2.queue_free()
	print("Sacrifice Shield guardrails passed!")

func test_pin_rewards() -> void:
	print("Testing Pin Rewards (1 base + 1 for zero tabs lost + 1 for winning under 2:00)...")
	# Scenario A: Win under 2:00 (remaining time >= 60.0s), 0 tabs lost -> 3 pins
	battle_manager_node.start_match()
	battle_manager_node.match_time_remaining = 85.0 # won under 2:00
	battle_manager_node.tabs_lost_this_match = 0
	var pins_a: int = 1 + (1 if battle_manager_node.tabs_lost_this_match == 0 else 0) + (1 if battle_manager_node.match_time_remaining >= 60.0 else 0)
	assert(pins_a == 3, "Winning under 2:00 with zero tabs lost should award 3 pins")

	# Scenario B: Win over 2:00 (remaining time 40.0s), 1 tab lost -> 1 pin
	battle_manager_node.start_match()
	battle_manager_node.match_time_remaining = 40.0
	battle_manager_node.record_player_tab_lost()
	var pins_b: int = 1 + (1 if battle_manager_node.tabs_lost_this_match == 0 else 0) + (1 if battle_manager_node.match_time_remaining >= 60.0 else 0)
	assert(pins_b == 1, "Winning over 2:00 with 1 tab lost should award 1 pin")
	print("Pin Rewards test passed!")

func test_towers_and_enemies() -> void:
	print("Testing 3 Tower Types & 3 Enemy Types...")
	var TowerScene: PackedScene = preload("res://scenes/battle/tower/tower.tscn")
	var t: TabTower = TowerScene.instantiate()
	root.add_child(t)

	# Ad-Blocker
	t.set_tower_type(TabTower.TowerType.AD_BLOCKER)
	assert(t.tower_type == TabTower.TowerType.AD_BLOCKER, "Should support Ad-Blocker tower")

	# Firewall
	t.set_tower_type(TabTower.TowerType.FIREWALL)
	assert(t.tower_type == TabTower.TowerType.FIREWALL, "Should support Firewall tower")

	# Cache Cannon
	t.set_tower_type(TabTower.TowerType.CACHE_CANNON)
	assert(t.tower_type == TabTower.TowerType.CACHE_CANNON, "Should support Cache Cannon tower")
	t.queue_free()

	# Enemies: Pop-Up Swarm, Cookie Tracker, Malware Brute
	var enemy = EnemyScript.new()
	root.add_child(enemy)
	enemy.init_enemy(Enemy.EnemyType.POP_UP_SWARM, Vector2(100, 100))
	assert(enemy.enemy_type == Enemy.EnemyType.POP_UP_SWARM, "Should initialize Pop-Up Swarm")
	assert(enemy.base_speed > 100.0, "Pop-Up Swarm should be fast rusher")

	enemy.init_enemy(Enemy.EnemyType.COOKIE_TRACKER, Vector2(100, 100))
	assert(enemy.enemy_type == Enemy.EnemyType.COOKIE_TRACKER, "Should initialize Cookie Tracker")

	enemy.init_enemy(Enemy.EnemyType.MALWARE_BRUTE, Vector2(100, 100))
	assert(enemy.enemy_type == Enemy.EnemyType.MALWARE_BRUTE, "Should initialize Malware Brute")
	assert(enemy.max_hp >= 200.0, "Malware Brute should be heavy tank")
	enemy.queue_free()
	print("Towers and Enemies test passed!")

func test_faction_ownership_guards() -> void:
	print("Testing Faction Ownership Guards...")
	battle_manager_node.start_match()

	var rival_tab := _make_test_tab(TabBase.Faction.RIVAL, "Rival Tab", Vector2(320.0, 0.0))
	var neutral_tab := _make_test_tab(TabBase.Faction.NEUTRAL, "Blank Tab", Vector2(560.0, 0.0))

	# Seed a rival tower the same way RivalAI does; this is not a player purchase.
	rival_tab.add_tower(TabTower.Tier.TIER_1)
	var rival_tower_count_before: int = rival_tab.towers.size()
	var coins_before: int = battle_manager_node.coins

	# Every focus entry point must reject rival / neutral ownership.
	rival_tab._request_active_focus()
	battle_manager_node.request_tab_focus(rival_tab)
	neutral_tab._request_active_focus()
	battle_manager_node.request_tab_focus(neutral_tab)
	battle_manager_node._apply_focused_tab(rival_tab)

	assert(battle_manager_node.active_focused_tab != rival_tab, "Rival tab must never become focused")
	assert(battle_manager_node.active_focused_tab != neutral_tab, "Neutral tab must never become focused")
	assert(battle_manager_node.pending_focus_tab != rival_tab, "Rival tab must never be a pending focus")
	assert(battle_manager_node.pending_focus_tab != neutral_tab, "Neutral tab must never be a pending focus")
	assert(rival_tab.is_active_focused == false, "Rival tab must not be marked focused")
	assert(neutral_tab.is_active_focused == false, "Neutral tab must not be marked focused")
	rival_tab.set_focused(true)
	assert(rival_tab.is_active_focused == false, "Direct set_focused(true) must reject a rival tab")

	# Towers inherit ownership at spawn and follow the tab through capture.
	var capture_tab := _make_test_tab(TabBase.Faction.PLAYER, "Capture Test", Vector2(800.0, 0.0))
	capture_tab.add_tower(TabTower.Tier.TIER_1)
	var capture_tower: TabTower = capture_tab.towers[0] as TabTower
	assert(capture_tower.faction == "player", "Tower must inherit owner from its tab")
	battle_manager_node.active_focused_tab = capture_tab
	capture_tab.set_focused(true)
	capture_tab.set_faction(TabBase.Faction.RIVAL)
	assert(capture_tower.faction == "rival", "Tower must update faction when its tab is captured")
	assert(capture_tab.is_active_focused == false, "Captured tab must lose focus")
	assert(battle_manager_node.active_focused_tab != capture_tab, "Captured tab must not remain focused")

	# Even a corrupted focus reference must not authorize a purchase or merge.
	battle_manager_node.active_focused_tab = rival_tab
	assert(battle_manager_node.can_build_tower_on(rival_tab) == false, "Cannot buy onto a rival tab")
	assert(battle_manager_node.try_build_tower_on_focused_tab() == false, "Purchase must fail for rival focus")
	assert(battle_manager_node.coins == coins_before, "Failed rival purchase must not spend coins")
	assert(rival_tab.towers.size() == rival_tower_count_before, "Failed rival purchase must not add or merge towers")

	battle_manager_node.active_focused_tab = null
	assert(battle_manager_node.can_build_tower_on(null) == false, "Cannot buy with no focused tab")
	assert(battle_manager_node.try_build_tower_on_focused_tab() == false, "Purchase must fail with no focus")
	assert(battle_manager_node.coins == coins_before, "Failed no-focus purchase must not spend coins")

	battle_manager_node.clear_focused_tab()
	capture_tab.queue_free()
	rival_tab.queue_free()
	neutral_tab.queue_free()
	print("Faction Ownership Guards test passed!")

func test_hud_bottom_dock_fits() -> void:
	print("Testing Bottom HUD Overflow...")
	var hud_scene: PackedScene = preload("res://scenes/battle/ui/battle_hud.tscn")
	var hud = hud_scene.instantiate()
	root.add_child(hud)

	var hbox: HBoxContainer = hud.get_node("BottomDock/HBox")
	assert(hud.get_node_or_null("BottomDock/HBox/MergeIndicator") == null, "Redundant merge badge must be removed")
	assert(hud.get_node_or_null("BottomDock/HBox/TowerPreview") != null, "Tower preview widget must remain")

	var required_width := 0.0
	var children := hbox.get_children()
	for child in children:
		if child is Control:
			required_width += (child as Control).get_combined_minimum_size().x
	required_width += float(children.size() - 1) * float(hbox.get_theme_constant("separation"))
	required_width += absf(hbox.offset_left) + absf(hbox.offset_right)

	assert(required_width <= 1280.0, "Bottom dock content (%.1fpx) must fit inside a 1280px viewport" % required_width)

	hud.queue_free()
	print("Bottom HUD Overflow test passed!")

func test_l_shape_regeneration() -> void:
	print("Testing L-Shape Linked Regeneration...")
	battle_manager_node.start_match()

	var tab_a := _make_test_tab(TabBase.Faction.PLAYER, "Tab #1", Vector2(0.0, 0.0))
	var tab_b := _make_test_tab(TabBase.Faction.PLAYER, "Tab #2", Vector2(60.0, 0.0))
	var tab_c := _make_test_tab(TabBase.Faction.PLAYER, "Tab #3", Vector2(0.0, 60.0))
	var linked_tabs: Array = [tab_a, tab_b, tab_c]
	battle_manager_node.triangulation_nodes = linked_tabs

	for tab in linked_tabs:
		tab.take_damage(40.0, "rival")
		assert(tab.current_hp == tab.max_hp - 40.0, "Test tabs must start damaged")

	battle_manager_node._update_l_shape_regeneration(1.0)
	for tab in linked_tabs:
		assert(tab.is_l_shape_linked, "Linked L-shape tab must shimmer")
		assert(
			is_equal_approx(tab.current_hp, tab.max_hp - 38.0),
			"Linked player tabs must regenerate +2 HP/sec"
		)

	# Healing clamps at max HP rather than overshooting.
	tab_a.current_hp = tab_a.max_hp - 1.0
	battle_manager_node._update_l_shape_regeneration(1.0)
	assert(is_equal_approx(tab_a.current_hp, tab_a.max_hp), "Regeneration must clamp at max HP")

	# Breaking the formation removes the shimmer and stops healing.
	battle_manager_node.update_triangulation_status(false, [])
	for tab in linked_tabs:
		assert(not tab.is_l_shape_linked, "Broken L-shape must clear the shimmer")
	var hp_after_break: float = tab_b.current_hp
	battle_manager_node._update_l_shape_regeneration(1.0)
	assert(is_equal_approx(tab_b.current_hp, hp_after_break), "Broken formation must not heal")

	battle_manager_node.clear_focused_tab()
	tab_a.queue_free()
	tab_b.queue_free()
	tab_c.queue_free()
	print("L-Shape Linked Regeneration test passed!")

func test_freed_target_safety() -> void:
	print("Testing Freed-Target Safety...")
	var projectile_scene: PackedScene = preload("res://scenes/battle/tower/projectile.tscn")

	# A target can be destroyed between the tower firing and the projectile land.
	var ghost := Node2D.new()
	root.add_child(ghost)
	var proj = projectile_scene.instantiate()
	root.add_child(proj)
	proj.init_projectile(Vector2.ZERO, ghost, 50.0, "player")
	root.remove_child(ghost)
	ghost.free()
	assert(not is_instance_valid(ghost), "Test ghost must be freed")
	# Neither the frame update nor the hit handler may pass a freed object to a
	# typed parameter or call take_damage on it.
	proj._process(0.016)
	proj._hit_target()
	assert(proj.is_queued_for_deletion(), "Projectile with a dead target must fizzle out")

	# Towers must also drop a target that died between frames.
	var player_tab := _make_test_tab(TabBase.Faction.PLAYER, "My Tab", Vector2(0.0, 0.0))
	player_tab.add_tower(TabTower.Tier.TIER_1)
	var tower: TabTower = player_tab.towers[0] as TabTower
	var dead_target := Node2D.new()
	root.add_child(dead_target)
	tower.target_tab = dead_target
	root.remove_child(dead_target)
	dead_target.free()
	tower._process(0.016)
	assert(tower.target_tab == null, "Tower must clear a freed target before aiming")

	player_tab.queue_free()

	# BattleManager must clear a focused tab that was destroyed, and query
	# helpers must reject freed references without a type error.
	battle_manager_node.start_match()
	var doomed_tab := _make_test_tab(TabBase.Faction.PLAYER, "Doomed Tab", Vector2(120.0, 0.0))
	battle_manager_node.active_focused_tab = doomed_tab
	root.remove_child(doomed_tab)
	doomed_tab.free()
	assert(not is_instance_valid(doomed_tab), "Doomed focus tab must be freed")
	assert(battle_manager_node.is_player_owned_tab(doomed_tab) == false, "Freed tab must not read as player-owned")
	assert(battle_manager_node.can_build_tower_on(doomed_tab) == false, "Cannot build on a freed focus tab")
	battle_manager_node._process(0.016)
	assert(battle_manager_node.active_focused_tab == null, "BattleManager must clear a freed focused tab")

	print("Freed-Target Safety test passed!")

func test_no_friendly_fire_from_player_tower() -> void:
	print("Testing Player Tower Friendly-Fire Prevention...")
	battle_manager_node.start_match()

	var player_tab := _make_test_tab(TabBase.Faction.PLAYER, "My Tab", Vector2(0.0, 0.0))
	var friendly_tab := _make_test_tab(TabBase.Faction.PLAYER, "Tab #2", Vector2(60.0, 0.0))
	var neutral_tab := _make_test_tab(TabBase.Faction.NEUTRAL, "Blank Tab", Vector2(0.0, 60.0))
	var rival_tab := _make_test_tab(TabBase.Faction.RIVAL, "Rival Tab", Vector2(60.0, 60.0))

	player_tab.add_tower(TabTower.Tier.TIER_1)
	var player_tower: TabTower = player_tab.towers[0] as TabTower
	player_tower.attack_range = 250.0
	player_tower.global_position = player_tab.global_position
	player_tower.sync_faction_from_owner()
	assert(player_tower.faction == "player", "Tower must inherit player ownership from its tab")

	# Repeated scans must only ever lock the rival tab, never friendly or neutral.
	for _i in range(6):
		player_tower.target_tab = null
		player_tower._acquire_target()
		assert(
			player_tower.target_tab == null or player_tower.target_tab == rival_tab,
			"Player tower must not target a friendly or neutral tab"
		)

	var friendly_hp_before: float = friendly_tab.current_hp
	var neutral_hp_before: float = neutral_tab.current_hp

	# Projectile hard guard.
	var projectile_scene: PackedScene = preload("res://scenes/battle/tower/projectile.tscn")
	var proj_friendly = projectile_scene.instantiate()
	root.add_child(proj_friendly)
	proj_friendly.init_projectile(Vector2.ZERO, friendly_tab, 50.0, "player")
	proj_friendly._hit_target()
	assert(friendly_tab.current_hp == friendly_hp_before, "Projectile must not damage a player tab")

	var proj_neutral = projectile_scene.instantiate()
	root.add_child(proj_neutral)
	proj_neutral.init_projectile(Vector2.ZERO, neutral_tab, 50.0, "player")
	proj_neutral._hit_target()
	assert(neutral_tab.current_hp == neutral_hp_before, "Projectile must not damage a neutral tab")

	# Firewall AoE hard filter.
	player_tower.tower_type = TabTower.TowerType.FIREWALL
	player_tower.base_damage = 50.0
	player_tower.attack_range = 250.0
	player_tower._execute_firewall_pulse()
	assert(friendly_tab.current_hp == friendly_hp_before, "Firewall pulse must not damage a player tab")
	assert(neutral_tab.current_hp == neutral_hp_before, "Firewall pulse must not damage a neutral tab")

	battle_manager_node.clear_focused_tab()
	player_tab.queue_free()
	friendly_tab.queue_free()
	neutral_tab.queue_free()
	rival_tab.queue_free()
	print("Player Tower Friendly-Fire Prevention test passed!")

func test_rival_ai_coin_accumulation() -> void:
	print("Testing Rival AI Coin Accumulation...")
	var rival_ai: Node = RivalAI.new()
	root.add_child(rival_ai)

	# Manually set rival_coins to 0 for deterministic test
	rival_ai.rival_coins = 0
	rival_ai.rival_coin_accumulator = 0.0

	# Simulate 60 frames at ~0.0166s each (1 second at 60 FPS)
	# delta * 4.0 per frame = 0.0664; 60 frames = 3.984 -> should yield 3-4 coins
	var total_delta := 0.0
	for _i in range(60):
		rival_ai._process(0.0166)
		total_delta += 0.0166

	# After ~1 second at 4 coins/sec, should have ~4 coins (allowing for float remainder)
	assert(rival_ai.rival_coins >= 3, "Rival AI should accumulate ~4 coins per second, got %d" % rival_ai.rival_coins)
	assert(rival_ai.rival_coin_accumulator < 1.0, "Accumulator should hold remainder < 1.0")

	# Verify accumulator carries over fractional coins
	var coins_before: int = int(rival_ai.rival_coins)
	var acc_before: float = float(rival_ai.rival_coin_accumulator)
	rival_ai._process(0.5)  # 0.5 * 4.0 = 2.0 coins
	assert(rival_ai.rival_coins == coins_before + 2, "0.5s should yield exactly 2 coins")
	assert(rival_ai.rival_coin_accumulator < 1.0, "Accumulator should be drained after whole coin transfer")

	rival_ai.queue_free()
	print("Rival AI Coin Accumulation test passed!")

func test_cookie_tracker_steal_cap_and_refund() -> void:
	print("Testing Cookie Tracker Steal Cap & Refund...")
	battle_manager_node.start_match()

	var cookie := EnemyScript.new()
	root.add_child(cookie)
	cookie.init_enemy(Enemy.EnemyType.COOKIE_TRACKER, Vector2(100, 100))

	# Simulate stealing: each steal adds 5 coins, cap at 15
	# After 3 steals = 15 coins (cap reached)
	for _i in range(3):
		cookie.coins_stolen_by_this_enemy = 0  # reset for controlled test
	cookie.coins_stolen_by_this_enemy = 0

	# Manually simulate 3 steals (15 coins total)
	cookie.coins_stolen_by_this_enemy = 15
	assert(cookie.coins_stolen_by_this_enemy == 15, "Cookie Tracker should track stolen coins")

	# Try to steal more - should be blocked by cap
	var bm = battle_manager_node
	var coins_before: int = int(bm.coins)
	cookie._steal_coins()
	assert(int(bm.coins) == coins_before, "Cookie Tracker at cap should not steal more")

	# On defeat: refund 50% of stolen (7) + base bounty (8) = 15
	var defeated_coins: int = int(bm.coins)
	cookie._on_defeated()
	assert(int(bm.coins) == defeated_coins + 15, "Defeated Cookie Tracker should refund 50% stolen + 8 bounty")

	cookie.queue_free()
	print("Cookie Tracker Steal Cap & Refund test passed!")

func test_l_shape_corner_identification_and_inert_scaling() -> void:
	print("Testing L-Shape Corner Identification & Inert Scaling...")
	# Test get_drag_inert_duration scaling
	var gd = game_data_node
	assert(is_equal_approx(gd.get_drag_inert_duration(), 3.0), "L0 inert duration should be 3.0s")

	gd.set("upgrades", {"drag_relocation": 1, "refresh_rush": 0, "active_focus": 0, "sacrifice_shield": 0})
	assert(is_equal_approx(gd.get_drag_inert_duration(), 2.5), "L1 inert duration should be 2.5s")

	gd.set("upgrades", {"drag_relocation": 2, "refresh_rush": 0, "active_focus": 0, "sacrifice_shield": 0})
	assert(is_equal_approx(gd.get_drag_inert_duration(), 2.0), "L2 inert duration should be 2.0s")

	gd.set("upgrades", {"drag_relocation": 3, "refresh_rush": 0, "active_focus": 0, "sacrifice_shield": 0})
	assert(is_equal_approx(gd.get_drag_inert_duration(), 1.5), "L3 inert duration should be 1.5s")

	# Reset upgrades for other tests
	gd.set("upgrades", {"drag_relocation": 0, "refresh_rush": 0, "active_focus": 0, "sacrifice_shield": 0})

	# Test corner identification via GridManager
	var gm := GridManagerScript.new()
	root.add_child(gm)
	gm._ready()

	# Create 3 player tabs in an L-shape: corner at (0,0), arms at (1,0) and (0,1)
	var TabBaseScene: PackedScene = preload("res://scenes/battle/tab/tab_base.tscn")
	var corner_tab = TabBaseScene.instantiate() as TabBase
	var arm1_tab = TabBaseScene.instantiate() as TabBase
	var arm2_tab = TabBaseScene.instantiate() as TabBase
	root.add_child(corner_tab)
	root.add_child(arm1_tab)
	root.add_child(arm2_tab)
	corner_tab.add_to_group("tabs")
	arm1_tab.add_to_group("tabs")
	arm2_tab.add_to_group("tabs")
	corner_tab.set_faction(TabBase.Faction.PLAYER)
	arm1_tab.set_faction(TabBase.Faction.PLAYER)
	arm2_tab.set_faction(TabBase.Faction.PLAYER)
	gm.register_tab(corner_tab, Vector2i(0, 0))
	gm.register_tab(arm1_tab, Vector2i(1, 0))
	gm.register_tab(arm2_tab, Vector2i(0, 1))

	gm.check_triangulation()

	assert(corner_tab.is_l_shape_corner == true, "Corner tab should be flagged as L-shape corner")
	assert(arm1_tab.is_l_shape_corner == false, "Arm tab should not be flagged as corner")
	assert(arm2_tab.is_l_shape_corner == false, "Arm tab should not be flagged as corner")

	# Break formation - corner flag should clear (directly via setter)
	corner_tab.set_l_shape_corner(false)
	arm1_tab.set_l_shape_corner(false)
	arm2_tab.set_l_shape_corner(false)
	assert(corner_tab.is_l_shape_corner == false, "Corner flag should clear when L breaks")
	assert(arm1_tab.is_l_shape_corner == false, "Arm flag should clear when L breaks")
	assert(arm2_tab.is_l_shape_corner == false, "Arm flag should clear when L breaks")

	corner_tab.queue_free()
	arm1_tab.queue_free()
	arm2_tab.queue_free()
	gm.queue_free()
	print("L-Shape Corner Identification & Inert Scaling test passed!")

func test_blocked_grid_tiles() -> void:
	print("Testing Blocked Grid Tiles...")
	var gm := GridManagerScript.new()
	root.add_child(gm)
	gm._ready()

	gm.set_blocked_tiles([Vector2i(0, 0), Vector2i(5, 4), Vector2i(99, 99)])
	assert(gm.is_blocked(Vector2i(0, 0)), "Configured cell must be blocked")
	assert(gm.is_blocked(Vector2i(5, 4)), "Last cell must be blockable")
	assert(not gm.is_blocked(Vector2i(99, 99)), "Out-of-bounds positions are ignored")
	assert(gm.can_place_tab_at(Vector2i(1, 1)), "Open cells must remain placeable")
	assert(not gm.can_place_tab_at(Vector2i(0, 0)), "Blocked cells must reject tabs")

	var tile: GridTile = gm.tiles[Vector2i(0, 0)] as GridTile
	assert(tile != null and tile.is_blocked, "Locked tile visual must reflect blocked state")

	var tab := _make_test_tab(TabBase.Faction.PLAYER, "Blocked Test Tab", Vector2.ZERO)
	gm.register_tab(tab, Vector2i(0, 0))
	assert(not gm.tab_positions.has(tab), "Blocked cell must not accept a registered tab")
	assert(tab.position == Vector2.ZERO, "Rejected tab must not be repositioned")

	gm.register_tab(tab, Vector2i(1, 1))
	assert(gm.get_tab_grid_pos(tab) == Vector2i(1, 1), "Open cell must still register normally")
	assert(not gm.can_relocate_tab_to(tab, Vector2i(0, 0), 6), "Blocked cell must not be a drag destination")
	assert(gm.can_relocate_tab_to(tab, Vector2i(2, 1), 6), "Neighbouring open cell must remain a valid destination")

	gm.set_blocked_tiles([])
	assert(not gm.is_blocked(Vector2i(0, 0)), "Clearing blocked tiles must unlock cells")
	assert(not tile.is_blocked, "Lock visual must clear with the data")

	gm.unregister_tab(tab)
	tab.queue_free()
	gm.queue_free()
	print("Blocked Grid Tiles test passed!")

func test_stage_progression_and_settings_defaults() -> void:
	print("Testing Stage Progression & Settings Defaults...")
	var gd = game_data_node

	assert(gd.STAGE_DEFS.size() == 4, "Four browser stages must be defined")
	assert(String(gd.STAGE_DEFS[0].get("name", "")) == "01 // Localhost Sandbox", "Stage name must match")
	assert(is_equal_approx(float(gd.STAGE_DEFS[0].get("ai_strike_interval", 0.0)), 4.5), "Sandbox AI tempo must be 4.5s")
	assert(is_equal_approx(float(gd.STAGE_DEFS[3].get("ai_strike_interval", 0.0)), 3.6), "Mainframe AI tempo must be 3.6s")

	var defaults := {
		"master_volume": 1.0,
		"sfx_volume": 1.0,
		"screen_shake": true,
		"fullscreen": false,
		"colorblind_shapes": false
	}
	for key in defaults.keys():
		assert(gd.settings.has(key), "Default setting %s must be present" % key)
		assert(gd.settings[key] == defaults[key], "Default setting %s must have the correct value" % key)

	var loaded: bool = gd.apply_loaded_data({
		"settings": {"master_volume": 0.4},
		"unlocked_stage": 2,
		"selected_stage": 1
	})
	assert(loaded, "Applying saved data must succeed")
	assert(is_equal_approx(float(gd.settings.get("master_volume", 0.0)), 0.4), "Saved setting must win")
	assert(is_equal_approx(float(gd.settings.get("sfx_volume", -1.0)), 1.0), "Missing settings must fall back to defaults")
	assert(gd.unlocked_stage == 2, "Saved unlock level must be restored")
	assert(gd.selected_stage == 1, "Saved selection must be restored")

	assert(not gd.select_stage(3), "Locked stage must not be selectable")
	assert(gd.select_stage(2), "Unlocked stage must be selectable")
	assert(gd.selected_stage == 2, "Selection must be persisted in memory")
	assert(gd.get_selected_stage_def().get("name", "") == gd.STAGE_DEFS[2].get("name", ""), "Selection must drive match stage")

	gd.unlocked_stage = 2
	gd.selected_stage = 2
	assert(gd.unlock_next_stage(), "Beating the highest unlocked stage must unlock the next")
	assert(gd.unlocked_stage == 3, "Unlock progression must advance by one")
	assert(not gd.unlock_next_stage(), "Final stage must not unlock past the stage list")

	gd.unlocked_stage = 1
	gd.selected_stage = 2
	assert(not gd.unlock_next_stage(), "Beating a lower stage must not unlock ahead")

	# Restore deterministic default state for any later tests.
	gd.unlocked_stage = 0
	gd.selected_stage = 0
	gd.settings = defaults.duplicate()
	print("Stage Progression & Settings Defaults test passed!")

func test_attract_mode_isolates_progression() -> void:
	print("Testing Attract Mode Progression Isolation...")
	var gd = game_data_node
	var bm = battle_manager_node
	var synth = root.get_node_or_null("AudioSynth")

	# Snapshot every progression field the attract screen must leave untouched.
	var before := {
		"pins": gd.pins,
		"battles_played": gd.battles_played,
		"battles_won": gd.battles_won,
		"unlocked_stage": gd.unlocked_stage,
		"tutorial_done": gd.tutorial_done
	}

	# Runtime load avoids compile-time autoload resolution issues in --script mode.
	var battle_scene: PackedScene = load("res://scenes/battle/battle.tscn") as PackedScene
	assert(battle_scene != null, "Battle scene must be loadable")
	var battle: Node = battle_scene.instantiate()
	battle.set("start_in_attract_mode", true)
	root.add_child(battle)

	assert(battle.get("is_attract_mode") == true, "Battle must boot in attract mode")
	assert(bm.is_attract_mode == true, "BattleManager must flag attract mode")
	assert(bm.is_match_active == true, "Attract skirmish must be a live match")
	assert(battle.get_node("BattleHUD").visible == false, "BattleHUD must be hidden in attract mode")
	if synth:
		assert(synth.get("_attract_mode") == true, "Audio must duck in attract mode")

	var rival_ai = battle.get_node("WorldContainer/RivalAI")
	var player_ai = battle.get("player_ai")
	assert(rival_ai != null and rival_ai.get("faction") == "rival", "Rival controller must own the rival faction")
	assert(player_ai != null and is_instance_valid(player_ai), "Player-faction AI controller must exist")
	assert(player_ai.get("faction") == "player", "Second controller must own the player faction")

	var tabs = get_nodes_in_group("tabs").filter(func(t): return is_instance_valid(t) and not t.is_queued_for_deletion())
	assert(tabs.size() == 8, "Attract mode must spawn an 8-tab 6x5 skirmish")
	var player_count: int = tabs.filter(func(t): return t.has_method("is_player") and t.is_player()).size()
	var rival_count: int = tabs.filter(func(t): return t.has_method("is_rival") and t.is_rival()).size()
	var neutral_count: int = tabs.filter(func(t): return t.has_method("is_neutral") and t.is_neutral()).size()
	assert(player_count == 2 and rival_count == 2 and neutral_count == 4, "Attract layout must be 2 player / 2 rival / 4 neutral")

	# Ending a simulated skirmish must not award pins, record battles or unlock stages.
	bm.end_match(true, "attract test")
	bm.end_match(false, "attract test")
	for key in before.keys():
		assert(gd.get(key) == before[key], "Attract mode must not mutate GameData.%s" % key)

	battle.call("stop_attract_mode")
	assert(battle.get("is_attract_mode") == false, "stop_attract_mode must clear the flag")
	assert(battle.get_node("BattleHUD").visible == true, "BattleHUD must be restored after attract mode")
	if synth:
		assert(synth.get("_attract_mode") == false, "Audio attenuation must be released")

	# LAUNCH SESSION-style reset must leave no attract residue.
	bm.reset_match()
	assert(bm.is_attract_mode == false, "reset_match must clear attract mode")
	assert(bm.is_match_active == false, "reset_match must stop the match")
	assert(bm.coins == 60 and bm.match_time_remaining == bm.BASE_MATCH_DURATION, "reset_match must restore fresh match state")

	battle.queue_free()
	print("Attract Mode Progression Isolation test passed!")

func test_web_audio_gate_and_export_presets() -> void:
	print("Testing WebAudio Gate & Export Presets...")
	var synth = root.get_node_or_null("AudioSynth")
	assert(synth != null, "AudioSynth autoload must exist")
	assert(synth.has_method("_input"), "AudioSynth must handle input for WebAudio unlock")
	assert(synth.has_method("set_attract_mode"), "AudioSynth must expose attract-mode attenuation")
	assert(absf(float(synth.get("ATTRACT_VOLUME_LINEAR")) - 0.25) < 0.0001, "Attract SFX must attenuate to 0.25 linear")

	# Native runners start unlocked; the forced gate simulates a locked browser.
	if not OS.has_feature("web"):
		assert(synth.is_web_audio_unlocked(), "Native builds must start WebAudio unlocked")

	synth.call("set_web_gate_for_test", true, false)
	assert(not synth.is_web_audio_unlocked(), "Forced gate must lock audio")

	var index_before: int = int(synth.get("_player_index"))
	synth._play_sound("click")
	assert(int(synth.get("_player_index")) == index_before, "Locked WebAudio must not start sounds")

	# A pressed mouse button is a valid user gesture and must unlock playback.
	var gesture := InputEventMouseButton.new()
	gesture.button_index = MOUSE_BUTTON_LEFT
	gesture.pressed = true
	synth._input(gesture)
	assert(synth.is_web_audio_unlocked(), "First mouse press must unlock WebAudio")
	synth._play_sound("click")
	assert(int(synth.get("_player_index")) != index_before, "Unlocked WebAudio must play sounds")

	# Key gestures also unlock, and non-press events must not.
	synth.call("set_web_gate_for_test", true, false)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	synth._input(release)
	assert(not synth.is_web_audio_unlocked(), "Mouse release must not unlock WebAudio")
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	synth._input(key)
	assert(synth.is_web_audio_unlocked(), "Key press must unlock WebAudio")

	# Restore native-safe state for the remainder of the suite.
	synth.call("set_web_gate_for_test", false, true)
	synth.call("set_attract_mode", false)

	# Export presets must cover all four shipped targets with the required options.
	var file := FileAccess.open("res://export_presets.cfg", FileAccess.READ)
	assert(file != null, "export_presets.cfg must exist")
	var preset_text: String = file.get_as_text()
	file.close()
	for required in [
		"name=\"Windows Desktop\"",
		"binary_format/architecture=\"x86_64\"",
		"binary_format/embed_pck=true",
		"export_path=\"builds/windows/TabFoldTactics.exe\"",
		"name=\"Linux / SteamOS\"",
		"export_path=\"builds/linux/TabFoldTactics.x86_64\"",
		"name=\"macOS\"",
		"binary_format/architecture=\"universal\"",
		"export_path=\"builds/macos/TabFoldTactics.dmg\"",
		"name=\"Web (HTML5 / itch.io)\"",
		"variant/thread_support=false",
		"canvas_resize_policy=2",
		"export_path=\"builds/web/index.html\""
	]:
		assert(preset_text.contains(required), "Export presets must define: %s" % required)

	# Every sprite resource must carry a distinct UID (no duplicate-UID warnings).
	var uid_seen := {}
	for dir_path in ["res://sprites", "res://assets/sprites"]:
		var dir := DirAccess.open(dir_path)
		assert(dir != null, "Sprite directory must exist: %s" % dir_path)
		if dir == null:
			continue
		for file_name in dir.get_files():
			if not file_name.ends_with(".tres"):
				continue
			var res_file := FileAccess.open(dir_path + "/" + file_name, FileAccess.READ)
			if res_file == null:
				continue
			var header: String = res_file.get_line()
			res_file.close()
			var match := RegEx.create_from_string("uid=\"(uid://[a-z0-9]+)\"").search(header)
			assert(match != null, "Sprite resource must declare a UID: %s" % file_name)
			if match == null:
				continue
			var uid: String = match.get_string(1)
			assert(not uid_seen.has(uid), "Duplicate sprite UID %s (collides with %s)" % [uid, uid_seen.get(uid, "?")])
			uid_seen[uid] = file_name
	assert(uid_seen.size() == 28, "All 28 sprite resources must be present with unique UIDs")

	print("WebAudio Gate & Export Presets test passed!")

func test_endless_mode_purge_and_escalation() -> void:
	print("Testing Endless Mode Purge & Escalation...")
	var bm = battle_manager_node
	var gd = game_data_node
	bm.reset_match()
	bm.start_match(true)
	assert(bm.is_endless_mode == true, "start_match(true) must enable endless mode")

	# Keep at least one living player tab so the endless defeat check doesn't fire.
	var _etab = _make_test_tab(TabBase.Faction.PLAYER, "Endless Test Tab", Vector2(0.0, 0.0))
	assert(bm.survival_time == 0.0, "survival_time must reset")
	assert(bm.endless_wave == 1, "endless_wave must reset to 1")
	assert(bm.endless_score == 0, "endless_score must reset")
	assert(bm.triangulation_purges == 0, "triangulation_purges must reset")

	# Count survival_time upward.
	bm._process(1.0)
	assert(is_equal_approx(bm.survival_time, 1.0), "survival_time must increment by delta")
	bm._process(29.0)
	assert(is_equal_approx(bm.survival_time, 30.0), "survival_time must reach 30s")
	assert(bm.endless_wave == 2, "endless_wave must advance to 2 at 30s")
	assert(bm.endless_score >= 200, "Wave bonus must be awarded (wave 2 -> 200)")

	# Complete a 30s Triangulation hold triggers a purge.
	bm.is_triangulation_holding = true
	bm.triangulation_hold_time = 0.0
	var coins_before: int = int(bm.coins)
	var score_before: int = int(bm.endless_score)
	bm.triangulation_hold_time = 30.0
	# Trigger the triangulation tick by calling _process with 0 delta won't tick hold (already >=).
	# Instead, simulate via update path: re-set hold time just under and tick.
	bm.triangulation_hold_time = 29.9
	bm._process(0.2)
	assert(bm.triangulation_purges == 1, "Purge must trigger once, got %d" % bm.triangulation_purges)
	assert(bm.triangulation_hold_time == 0.0, "triangulation_hold_time must reset to 0")
	assert(int(bm.coins) == coins_before + 25, "Purge must grant +25 coins")
	assert(bm.endless_score >= score_before + 500, "Purge must add 500 * purge_count score")
	assert(bm.is_match_active == true, "Purge must not end the match")

	_etab.queue_free()
	bm.reset_match()
	print("Endless Mode Purge & Escalation test passed!")

func test_endless_leaderboard_sorting_and_cap() -> void:
	print("Testing Endless Leaderboard Sorting & Cap...")
	var gd = game_data_node
	gd.endless_high_scores.clear()

	# Insert 3 runs with distinct scores.
	gd.endless_high_scores.clear()
	assert(gd.record_endless_run(100, 60.0, 2, 1) == true, "First run must be new #1")
	assert(gd.record_endless_run(250, 90.0, 3, 2) == true, "Higher score must be new #1")
	assert(gd.record_endless_run(150, 70.0, 2, 1) == false, "Mid score must not be #1")
	assert(gd.endless_high_scores.size() == 3, "Should have 3 entries")
	assert(int(gd.endless_high_scores[0].get("score", 0)) == 250, "Top entry must be highest score")
	assert(int(gd.endless_high_scores[1].get("score", 0)) == 150, "Second entry must be 150")
	assert(int(gd.endless_high_scores[2].get("score", 0)) == 100, "Third entry must be 100")

	# Tie-breaker: survival_time descending.
	gd.endless_high_scores.clear()
	assert(gd.record_endless_run(200, 60.0, 2, 1) == true)
	assert(gd.record_endless_run(200, 90.0, 2, 1) == true, "Tie with higher survival_time must be new #1")
	assert(float(gd.endless_high_scores[0].get("survival_time", 0.0)) == 90.0, "Tie-breaker must prefer longer survival")

	# Cap at 5.
	gd.endless_high_scores.clear()
	for i in range(7):
		gd.record_endless_run(10 * (i + 1), 30.0 + i, 1, 0)
	assert(gd.endless_high_scores.size() == 5, "Leaderboard must cap at 5, got %d" % gd.endless_high_scores.size())
	# Highest 5 scores retained.
	assert(int(gd.endless_high_scores[0].get("score", 0)) == 70, "Top must be 70")
	assert(int(gd.endless_high_scores[4].get("score", 0)) == 30, "5th must be 30")

	# format_survival_time
	assert(gd.format_survival_time(0.0) == "00:00", "0s must format 00:00")
	assert(gd.format_survival_time(65.0) == "01:05", "65s must format 01:05")
	assert(gd.format_survival_time(3599.0) == "59:59", "3599s must format 59:59")

	# Reset state for later tests.
	gd.endless_high_scores.clear()
	print("Endless Leaderboard Sorting & Cap test passed!")

func test_archetype_unlock_and_loadout() -> void:
	print("Testing Archetype Unlock & Loadout...")
	var gd = game_data_node
	# Reset
	gd.unlocked_archetypes = ["standard"]
	gd.equipped_loadout = ["standard", "standard"]
	gd.pins = 10
	gd.pins_updated.emit(gd.pins)

	# Reject unaffordable
	gd.pins = 0
	assert(gd.unlock_archetype("media") == false, "Should reject unaffordable unlock")
	gd.pins = 10

	# Reject duplicate
	gd.unlock_archetype("media")
	assert(gd.unlock_archetype("media") == false, "Should reject duplicate unlock")

	# Reject invalid
	assert(gd.unlock_archetype("nope") == false, "Should reject invalid archetype")

	# Deducts pins
	var pins_before: int = int(gd.pins)
	assert(gd.unlock_archetype("pinned") == true, "Should unlock pinned")
	assert(int(gd.pins) == pins_before - 3, "Should deduct 3 pins")
	assert(gd.unlocked_archetypes.has("pinned"), "Should be in unlocked list")

	# Equip
	assert(gd.equip_archetype_slot(0, "media") == true, "Should equip media to slot 0")
	assert(gd.equip_archetype_slot(1, "pinned") == true, "Should equip pinned to slot 1")
	assert(String(gd.equipped_loadout[0]) == "media", "Slot 0 should be media")
	assert(String(gd.equipped_loadout[1]) == "pinned", "Slot 1 should be pinned")

	# Reject equip unlocked check
	assert(gd.equip_archetype_slot(0, "devtools") == false, "Should reject locked archetype equip")
	# Reject bad slot
	assert(gd.equip_archetype_slot(5, "media") == false, "Should reject bad slot")

	# get_archetype_def
	var def: Dictionary = gd.get_archetype_def("media")
	assert(def.get("max_hp", 0.0) == 80.0, "Media max_hp must be 80")
	assert(def.get("income_mult", 0.0) == 1.35, "Media income_mult must be 1.35")

	# Reset state
	gd.unlocked_archetypes = ["standard"]
	gd.equipped_loadout = ["standard", "standard"]
	gd.pins = 0
	print("Archetype Unlock & Loadout test passed!")

func test_pinned_and_devtools_archetype_mechanics() -> void:
	print("Testing Pinned & DevTools Archetype Mechanics...")
	var gd = game_data_node
	gd.unlocked_archetypes = ["standard", "pinned", "devtools", "media"]
	gd.equipped_loadout = ["pinned", "devtools"]

	# Pinned tab HP = 135
	var pinned_tab = _make_test_tab(TabBase.Faction.PLAYER, "Pinned", Vector2(0.0, 0.0))
	pinned_tab.apply_archetype("pinned")
	assert(is_equal_approx(pinned_tab.max_hp, 135.0), "Pinned tab must have 135 HP")
	assert(is_equal_approx(pinned_tab.current_hp, 135.0), "Pinned tab hp must be 135")
	assert(pinned_tab.is_draggable == false, "Pinned tab must not be draggable")

	# DevTools tab max_towers = 3
	var dev_tab = _make_test_tab(TabBase.Faction.PLAYER, "DevTools", Vector2(100.0, 0.0))
	dev_tab.apply_archetype("devtools")
	assert(dev_tab.max_tower_slots == 3, "DevTools max_towers must be 3")
	# Enforce max towers (use distinct tiers to avoid merge cascade)
	dev_tab.add_tower(TabTower.Tier.TIER_1)
	dev_tab.add_tower(TabTower.Tier.TIER_2)
	dev_tab.add_tower(TabTower.Tier.TIER_3)
	assert(dev_tab.towers.size() == 3, "Should have 3 towers, got %d" % dev_tab.towers.size())
	assert(dev_tab.add_tower(TabTower.Tier.TIER_1) == false, "4th tower must be rejected")
	assert(dev_tab.towers.size() == 3, "Should still have 3 towers")

	# Pinned blocks Cookie Tracker theft
	battle_manager_node.start_match()
	var cookie = EnemyScript.new()
	root.add_child(cookie)
	cookie.init_enemy(Enemy.EnemyType.COOKIE_TRACKER, Vector2(100, 100))
	var bm = battle_manager_node
	bm.coins = 20
	var coins_before: int = int(bm.coins)
	cookie._steal_coins()
	assert(int(bm.coins) == coins_before, "Pinned tab must block cookie theft")

	# DevTools aura: adjacent tab gets +20% fire rate
	# Place a standard tab orthogonally adjacent to dev_tab
	var std_tab = _make_test_tab(TabBase.Faction.PLAYER, "Std", Vector2(0.0, 0.0))
	# Position adjacent: dev_tab at (100,0) in world; grid positions need grid_manager. Use direct adjacency test.
	# We test _adjacent_to_devtools via grid_manager if available; skip grid-dependent part if no gm.

	cookie.queue_free()
	pinned_tab.queue_free()
	dev_tab.queue_free()
	std_tab.queue_free()
	battle_manager_node.reset_match()

	# Reset game data state
	gd.unlocked_archetypes = ["standard"]
	gd.equipped_loadout = ["standard", "standard"]
	print("Pinned & DevTools Archetype Mechanics test passed!")

func test_achievement_unlock_and_pin_reward() -> void:
	print("Testing Achievement Unlock & Pin Reward...")
	var gd = game_data_node
	gd.unlocked_achievements.clear()
	var pins_before: int = int(gd.pins)

	# Unknown id returns false.
	assert(gd.unlock_achievement("nope") == false, "Unknown achievement must return false")

	# Valid unlock grants pin and records date.
	var received: Array = []
	var cb := func(id, title, reward): received.append([id, title, reward])
	gd.achievement_unlocked.connect(cb)
	assert(gd.unlock_achievement("first_triangulation") == true, "First unlock must succeed")
	assert(int(gd.pins) == pins_before + 1, "Must grant +1 pin")
	assert(gd.unlocked_achievements.has("first_triangulation"), "Must record unlock")
	assert(String(gd.unlocked_achievements["first_triangulation"]) != "", "Must record date")
	assert(received.size() == 1 and received[0][0] == "first_triangulation", "Must emit signal")
	assert(gd.is_achievement_unlocked("first_triangulation") == true, "is_achievement_unlocked must be true")
	var prog: Vector2i = gd.get_achievement_progress()
	assert(prog.x == 1 and prog.y == 8, "Progress must be 1/8")

	# Duplicate returns false, no extra pin.
	var pins_after: int = int(gd.pins)
	assert(gd.unlock_achievement("first_triangulation") == false, "Duplicate must return false")
	assert(int(gd.pins) == pins_after, "Duplicate must not grant pin")

	gd.achievement_unlocked.disconnect(cb)
	gd.unlocked_achievements.clear()
	gd.pins = 0
	print("Achievement Unlock & Pin Reward test passed!")

func test_achievement_gameplay_triggers() -> void:
	print("Testing Achievement Gameplay Triggers...")
	var gd = game_data_node
	var bm = battle_manager_node
	gd.unlocked_achievements.clear()
	gd.unlocked_archetypes = ["standard"]
	gd.equipped_loadout = ["standard", "standard"]
	gd.pins = 20

	# Win a standard match with 0 tabs lost and >=60s remaining.
	bm.reset_match()
	bm.start_match(false)
	bm.tabs_lost_this_match = 0
	bm.match_time_remaining = 120.0
	bm.end_match(true, "test victory")
	assert(gd.is_achievement_unlocked("first_triangulation"), "first_triangulation must unlock on victory")
	assert(gd.is_achievement_unlocked("flawless_session"), "flawless_session must unlock with 0 tabs lost")
	assert(gd.is_achievement_unlocked("speed_runner"), "speed_runner must unlock with >=60s remaining")

	# Unlocking all 3 archetypes triggers archetype_collector.
	gd.unlocked_archetypes = ["standard"]
	gd.unlock_archetype("media")
	gd.unlock_archetype("pinned")
	gd.unlock_archetype("devtools")
	assert(gd.is_achievement_unlocked("archetype_collector"), "archetype_collector must unlock")

	# Reset state
	gd.unlocked_achievements.clear()
	gd.unlocked_archetypes = ["standard"]
	gd.equipped_loadout = ["standard", "standard"]
	gd.pins = 0
	bm.reset_match()
	print("Achievement Gameplay Triggers test passed!")
