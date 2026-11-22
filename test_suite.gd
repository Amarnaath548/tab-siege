extends SceneTree

# Test suite for Tab-Fold Tactics core rules, math logic, and flat-vector components

const GameDataScript = preload("res://scripts/game_data.gd")
const BattleManagerScript = preload("res://scripts/battle_manager.gd")
const GridManagerScript = preload("res://scenes/battle/grid/grid_manager.gd")
const EnemyScript = preload("res://scenes/battle/enemy/enemy.gd")

var game_data_node: Node
var battle_manager_node: Node
var _tests_ran: bool = false

# SceneTree nodes are not fully attached until the first process frame, so run
# the suite then instead of _init()/_initialize().
func _process(_delta: float) -> bool:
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
	test_freed_target_safety()
	
	print("--- ALL TAB-FOLD TACTICS TESTS PASSED SUCCESSFULLY! ---")
	quit(0)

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
