class_name GameDataSingleton
extends Node

# GameData - Persistent game progression & settings Autoload singleton

const SAVE_PATH: String = "user://tab_siege_save.json"

signal pins_updated(new_amount: int)
signal upgrade_unlocked(upgrade_id: String, new_level: int)
signal achievement_unlocked(achievement_id: String, title: String, pin_reward: int)

var pins: int = 0
var battles_played: int = 0
var battles_won: int = 0
var tutorial_done: bool = false

# Endless Stress-Test leaderboard (top 5).
var endless_high_scores: Array = []

# Browser stage progression and persisted settings.
var unlocked_stage: int = 0
var selected_stage: int = 0

# Tab archetypes.
const TAB_ARCHETYPES: Dictionary = {
	"standard": {"id": "standard", "name": "Standard Tab", "cost": 0, "max_hp": 100.0, "income_mult": 1.0, "can_drag": true, "max_towers": 4, "desc": "Balanced browser tab with full mobility and 4 turret slots."},
	"media": {"id": "media", "name": "Media Tab", "cost": 2, "max_hp": 80.0, "income_mult": 1.35, "can_drag": true, "max_towers": 4, "desc": "+35% focus income and +5 coins on nearby kills. Fragile (80 HP)."},
	"pinned": {"id": "pinned", "name": "Pinned System Tab", "cost": 3, "max_hp": 135.0, "income_mult": 1.0, "can_drag": false, "max_towers": 4, "desc": "135 HP, -25% strike damage, blocks Cookie Tracker theft. Cannot be dragged."},
	"devtools": {"id": "devtools", "name": "DevTools Tab", "cost": 3, "max_hp": 100.0, "income_mult": 1.0, "can_drag": true, "max_towers": 3, "desc": "Orthogonal friendly tabs gain +20% fire rate & -20% inert time. Max 3 towers."}
}

var unlocked_archetypes: Array = ["standard"]
var equipped_loadout: Array = ["standard", "standard"]

# Achievements.
const ACHIEVEMENT_DEFS: Array[Dictionary] = [
	{"id": "first_triangulation", "title": "Triangulation Architect", "desc": "Win a battle via 30s L-Shape Triangulation.", "pin_reward": 1, "icon": "TRI"},
	{"id": "flawless_session", "title": "Zero Packet Loss", "desc": "Win a battle without losing a single player tab.", "pin_reward": 1, "icon": "SHD"},
	{"id": "speed_runner", "title": "Sub-2:00 Overclock", "desc": "Win a battle with 60s or more remaining.", "pin_reward": 1, "icon": "SPD"},
	{"id": "t4_cache_cannon", "title": "Cache Overflow", "desc": "Merge turrets up to a Tier-4 Cache Cannon in battle.", "pin_reward": 1, "icon": "T4"},
	{"id": "campaign_complete", "title": "Root Access", "desc": "Clear all 4 browser session stages.", "pin_reward": 2, "icon": "ROOT"},
	{"id": "archetype_collector", "title": "Full Tab Bar", "desc": "Unlock Media, Pinned, and DevTools tab archetypes.", "pin_reward": 1, "icon": "TAB"},
	{"id": "endless_survivor", "title": "Stress-Test Veteran", "desc": "Reach Wave 5 or higher in Endless Stress-Test.", "pin_reward": 1, "icon": "WAV"},
	{"id": "defrag_master", "title": "Serial Defragger", "desc": "Trigger 3 or more Defrag Purges in one Endless run.", "pin_reward": 2, "icon": "PRG"}
]

var unlocked_achievements: Dictionary = {}
var settings: Dictionary = {
	"master_volume": 1.0,
	"sfx_volume": 1.0,
	"screen_shake": true,
	"fullscreen": false,
	"colorblind_shapes": false
}

# Four browser layouts. Coordinates are 6x5 grid cells (x: 0..5, y: 0..4).
var STAGE_DEFS: Array[Dictionary] = [
	{
		"id": "sandbox",
		"name": "01 // Localhost Sandbox",
		"blocked": [],
		"player": [Vector2i(1, 1), Vector2i(1, 3)],
		"rival": [Vector2i(4, 1), Vector2i(4, 3)],
		"neutral": [Vector2i(2, 1), Vector2i(2, 2), Vector2i(3, 2), Vector2i(3, 3)],
		"ai_strike_interval": 4.5
	},
	{
		"id": "intranet",
		"name": "02 // Corporate Intranet",
		"blocked": [Vector2i(2, 2), Vector2i(3, 2)],
		"player": [Vector2i(0, 1), Vector2i(0, 3)],
		"rival": [Vector2i(5, 1), Vector2i(5, 3)],
		"neutral": [Vector2i(2, 0), Vector2i(3, 0), Vector2i(2, 4), Vector2i(3, 4)],
		"ai_strike_interval": 4.2
	},
	{
		"id": "proxy",
		"name": "03 // Incognito Proxy",
		"blocked": [Vector2i(1, 2), Vector2i(4, 2)],
		"player": [Vector2i(0, 0), Vector2i(0, 4)],
		"rival": [Vector2i(5, 0), Vector2i(5, 4)],
		"neutral": [Vector2i(2, 1), Vector2i(3, 1), Vector2i(2, 2), Vector2i(3, 2), Vector2i(2, 3), Vector2i(3, 3)],
		"ai_strike_interval": 3.9
	},
	{
		"id": "mainframe",
		"name": "04 // Cloud Mainframe",
		"blocked": [Vector2i(0, 0), Vector2i(5, 0), Vector2i(0, 4), Vector2i(5, 4)],
		"player": [Vector2i(1, 1), Vector2i(1, 3)],
		"rival": [Vector2i(4, 1), Vector2i(4, 2), Vector2i(4, 3)],
		"neutral": [Vector2i(2, 1), Vector2i(2, 3), Vector2i(3, 2)],
		"ai_strike_interval": 3.6
	}
]

# Upgrade paths and their current levels (0 to 3)
var upgrades: Dictionary = {
	"drag_relocation": 0,
	"refresh_rush": 0,
	"active_focus": 0,
	"sacrifice_shield": 0
}

# Upgrade definitions with metadata, max levels, and costs
const UPGRADE_DEFS: Dictionary = {
	"drag_relocation": {
		"name": "Tab-Fold Drag Range",
		"icon_symbol": "PIN",
		"max_level": 3,
		"costs": [1, 2, 3],
		"descriptions": [
			"Base: 4 tiles Manhattan range, 15s cooldown",
			"Level 1: 5 tiles Manhattan range, 13s cooldown",
			"Level 2: 6 tiles Manhattan range, 11s cooldown",
			"Level 3: 7 tiles Manhattan range, 9s cooldown"
		]
	},
	"refresh_rush": {
		"name": "Overclocked Refresh",
		"icon_symbol": "REFRESH",
		"max_level": 3,
		"costs": [1, 2, 4],
		"descriptions": [
			"Base: 2 charges per battle, 5 cursor strikes",
			"Level 1: 3 charges per battle, 6 cursor strikes",
			"Level 2: 4 charges per battle, 7 cursor strikes",
			"Level 3: 5 charges per battle, 8 cursor strikes"
		]
	},
	"active_focus": {
		"name": "Hyper-Focused Tab",
		"icon_symbol": "FOCUS",
		"max_level": 3,
		"costs": [1, 2, 3],
		"descriptions": [
			"Base: +50% fire rate & coin income, 1.0s switch delay",
			"Level 1: +65% fire rate & coin income, 0.8s switch delay",
			"Level 2: +80% fire rate & coin income, 0.6s switch delay",
			"Level 3: +100% fire rate & coin income, 0.4s switch delay"
		]
	},
	"sacrifice_shield": {
		"name": "Sacrifice Tab Shield",
		"icon_symbol": "SHIELD",
		"max_level": 3,
		"costs": [1, 2, 3],
		"descriptions": [
			"Base: 4s neighbor invulnerability, 50% coin refund",
			"Level 1: 5s neighbor invulnerability, 60% coin refund",
			"Level 2: 6s neighbor invulnerability, 70% coin refund",
			"Level 3: 7.5s neighbor invulnerability, 85% coin refund"
		]
	}
}

func _ready() -> void:
	load_data()
	apply_settings()

func get_drag_max_range() -> int:
	var lvl: int = upgrades.get("drag_relocation", 0)
	return 4 + lvl

func get_drag_cooldown() -> float:
	var lvl: int = upgrades.get("drag_relocation", 0)
	return maxf(8.0, 15.0 - (lvl * 2.0))

func get_max_refresh_charges() -> int:
	var lvl: int = upgrades.get("refresh_rush", 0)
	return 2 + lvl

func get_refresh_cursor_count() -> int:
	var lvl: int = upgrades.get("refresh_rush", 0)
	return 5 + lvl

func get_focus_boost_multiplier() -> float:
	var lvl: int = upgrades.get("active_focus", 0)
	return 1.5 + (lvl * 0.15)

func get_focus_switch_delay() -> float:
	var lvl: int = upgrades.get("active_focus", 0)
	return maxf(0.3, 1.0 - (lvl * 0.2))

func get_shield_duration() -> float:
	var lvl: int = upgrades.get("sacrifice_shield", 0)
	return 4.0 + (lvl * 1.0 if lvl < 3 else 3.5)

func get_sacrifice_refund_ratio() -> float:
	var lvl: int = upgrades.get("sacrifice_shield", 0)
	return 0.50 + (lvl * 0.10 if lvl < 3 else 0.35)

func get_drag_inert_duration() -> float:
	var lvl: int = upgrades.get("drag_relocation", 0)
	return maxf(1.5, 3.0 - (lvl * 0.5))

func is_achievement_unlocked(id: String) -> bool:
	return unlocked_achievements.has(id)

func get_achievement_progress() -> Vector2i:
	return Vector2i(unlocked_achievements.size(), ACHIEVEMENT_DEFS.size())

func unlock_achievement(id: String) -> bool:
	var def: Dictionary = {}
	for a in ACHIEVEMENT_DEFS:
		if String(a.get("id", "")) == id:
			def = a
			break
	if def.is_empty():
		return false
	if unlocked_achievements.has(id):
		return false
	unlocked_achievements[id] = Time.get_date_string_from_system()
	var reward: int = int(def.get("pin_reward", 0))
	if reward > 0:
		add_pins(reward)
	achievement_unlocked.emit(id, String(def.get("title", id)), reward)
	save_data()
	return true

func get_archetype_def(archetype_id: String) -> Dictionary:
	if TAB_ARCHETYPES.has(archetype_id):
		return TAB_ARCHETYPES[archetype_id].duplicate()
	return TAB_ARCHETYPES["standard"].duplicate()

func unlock_archetype(archetype_id: String) -> bool:
	if not TAB_ARCHETYPES.has(archetype_id):
		return false
	if unlocked_archetypes.has(archetype_id):
		return false
	var cost: int = int(TAB_ARCHETYPES[archetype_id].get("cost", 0))
	if pins < cost:
		return false
	pins -= cost
	unlocked_archetypes.append(archetype_id)
	pins_updated.emit(pins)
	if unlocked_archetypes.has("media") and unlocked_archetypes.has("pinned") and unlocked_archetypes.has("devtools"):
		unlock_achievement("archetype_collector")
	save_data()
	return true

func equip_archetype_slot(slot_idx: int, archetype_id: String) -> bool:
	if slot_idx < 0 or slot_idx > 1:
		return false
	if not TAB_ARCHETYPES.has(archetype_id):
		return false
	if not unlocked_archetypes.has(archetype_id):
		return false
	# Ensure array sized.
	while equipped_loadout.size() < 2:
		equipped_loadout.append("standard")
	equipped_loadout[slot_idx] = archetype_id
	save_data()
	return true

func add_pins(amount: int) -> void:
	pins += amount
	pins_updated.emit(pins)
	save_data()

func can_afford_upgrade(upgrade_id: String) -> bool:
	if not UPGRADE_DEFS.has(upgrade_id):
		return false
	var def: Dictionary = UPGRADE_DEFS[upgrade_id]
	var current_lvl: int = upgrades.get(upgrade_id, 0)
	if current_lvl >= def["max_level"]:
		return false
	var cost: int = def["costs"][current_lvl]
	return pins >= cost

func purchase_upgrade(upgrade_id: String) -> bool:
	if not can_afford_upgrade(upgrade_id):
		return false
	var def: Dictionary = UPGRADE_DEFS[upgrade_id]
	var current_lvl: int = upgrades.get(upgrade_id, 0)
	var cost: int = def["costs"][current_lvl]
	pins -= cost
	upgrades[upgrade_id] = current_lvl + 1
	pins_updated.emit(pins)
	upgrade_unlocked.emit(upgrade_id, upgrades[upgrade_id])
	save_data()
	return true

func record_battle_result(won: bool, pins_earned: int) -> void:
	battles_played += 1
	if won:
		battles_won += 1
	add_pins(pins_earned)
	save_data()

func record_endless_run(score: int, survival_time: float, wave: int, purges: int) -> bool:
	var entry := {
		"score": int(score),
		"survival_time": float(survival_time),
		"wave": int(wave),
		"purges": int(purges),
		"date": Time.get_date_string_from_system()
	}
	endless_high_scores.append(entry)
	# Sort descending by score, tie-breaker survival_time (descending).
	endless_high_scores.sort_custom(func(a: Dictionary, b: Dictionary):
		if int(a.get("score", 0)) != int(b.get("score", 0)):
			return int(a.get("score", 0)) > int(b.get("score", 0))
		return float(a.get("survival_time", 0.0)) > float(b.get("survival_time", 0.0))
	)
	# Trim to top 5.
	while endless_high_scores.size() > 5:
		endless_high_scores.pop_back()
	save_data()
	# New personal best if the run is rank #1.
	return endless_high_scores.size() > 0 and endless_high_scores[0].get("score", -1) == int(score) and endless_high_scores[0].get("survival_time", -1.0) == float(survival_time)

func format_survival_time(seconds: float) -> String:
	var s: int = int(round(seconds))
	var mins: int = s / 60
	var secs: int = s % 60
	return "%02d:%02d" % [mins, secs]

func save_data() -> void:
	var data: Dictionary = {
		"pins": pins,
		"battles_played": battles_played,
		"battles_won": battles_won,
		"upgrades": upgrades,
		"tutorial_done": tutorial_done,
		"unlocked_stage": unlocked_stage,
		"selected_stage": selected_stage,
		"settings": settings,
		"endless_high_scores": endless_high_scores,
		"unlocked_archetypes": unlocked_archetypes,
		"equipped_loadout": equipped_loadout,
		"unlocked_achievements": unlocked_achievements
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file:
		var json_string := JSON.stringify(data, "\t")
		file.store_string(json_string)
		file.close()

func load_data() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file:
		var content := file.get_as_text()
		file.close()
		var parsed = JSON.parse_string(content)
		if parsed is Dictionary:
			apply_loaded_data(parsed)

# Applies a decoded save dictionary with safe fallbacks. Exposed so persistence
# can be verified headlessly without touching the real user save file.
func apply_loaded_data(data: Dictionary) -> bool:
	pins = data.get("pins", 0)
	battles_played = data.get("battles_played", 0)
	battles_won = data.get("battles_won", 0)
	tutorial_done = data.get("tutorial_done", false)

	# Stage progression with safe fallbacks for older save files.
	unlocked_stage = clampi(int(data.get("unlocked_stage", 0)), 0, maxi(0, STAGE_DEFS.size() - 1))
	selected_stage = clampi(int(data.get("selected_stage", 0)), 0, unlocked_stage)

	var saved_upgrades = data.get("upgrades", {})
	if saved_upgrades is Dictionary:
		for k in saved_upgrades:
			if upgrades.has(k):
				upgrades[k] = saved_upgrades[k]

	# Merge saved settings over the defaults so new keys are always present.
	var saved_settings = data.get("settings", {})
	if saved_settings is Dictionary:
		for k in settings.keys():
			if saved_settings.has(k):
				settings[k] = saved_settings[k]
	apply_settings()

	# Endless leaderboard with safe fallback.
	var saved_scores = data.get("endless_high_scores", [])
	if saved_scores is Array:
		endless_high_scores.clear()
		for e in saved_scores:
			if e is Dictionary:
				endless_high_scores.append(e)

	# Archetypes with safe fallback.
	var saved_unlocked = data.get("unlocked_archetypes", [])
	if saved_unlocked is Array:
		unlocked_archetypes.clear()
		for a in saved_unlocked:
			if TAB_ARCHETYPES.has(String(a)):
				unlocked_archetypes.append(String(a))
	if not unlocked_archetypes.has("standard"):
		unlocked_archetypes.append("standard")

	var saved_loadout = data.get("equipped_loadout", [])
	if saved_loadout is Array:
		equipped_loadout = ["standard", "standard"]
		for i in range(mini(saved_loadout.size(), 2)):
			var aid := String(saved_loadout[i])
			if TAB_ARCHETYPES.has(aid) and unlocked_archetypes.has(aid):
				equipped_loadout[i] = aid

	# Achievements with safe fallback.
	var saved_ach = data.get("unlocked_achievements", {})
	if saved_ach is Dictionary:
		unlocked_achievements.clear()
		for k in saved_ach.keys():
			unlocked_achievements[String(k)] = String(saved_ach[k])
	return true

func get_selected_stage_def() -> Dictionary:
	if STAGE_DEFS.is_empty():
		return {}
	var idx: int = clampi(selected_stage, 0, STAGE_DEFS.size() - 1)
	return STAGE_DEFS[idx]

func get_stage_def(stage_index: int) -> Dictionary:
	if STAGE_DEFS.is_empty():
		return {}
	var idx: int = clampi(stage_index, 0, STAGE_DEFS.size() - 1)
	return STAGE_DEFS[idx]

func select_stage(stage_index: int) -> bool:
	if stage_index < 0 or stage_index >= STAGE_DEFS.size():
		return false
	if stage_index > unlocked_stage:
		return false
	selected_stage = stage_index
	save_data()
	return true

func set_setting(key: String, value: Variant) -> void:
	if not settings.has(key):
		return
	settings[key] = value
	save_data()
	apply_settings()

# Victory unlocks the next browser only when the current highest stage was beaten.
func unlock_next_stage() -> bool:
	if STAGE_DEFS.is_empty() or selected_stage != unlocked_stage:
		return false
	if unlocked_stage >= STAGE_DEFS.size() - 1:
		# Beating the final stage grants Root Access.
		unlock_achievement("campaign_complete")
		save_data()
		return false
	unlocked_stage += 1
	save_data()
	return true

func apply_settings() -> void:
	# Fullscreen is a no-op in headless builds; guard so tests stay clean.
	if DisplayServer.get_name() != "headless":
		var mode: int = DisplayServer.WINDOW_MODE_FULLSCREEN if bool(settings.get("fullscreen", false)) else DisplayServer.WINDOW_MODE_WINDOWED
		DisplayServer.window_set_mode(mode)

	var synth = get_node_or_null("/root/AudioSynth")
	if synth and synth.has_method("apply_volume_settings"):
		synth.apply_volume_settings()

	# Colorblind shape badges are drawn by tabs; refresh them immediately.
	if is_inside_tree() and get_tree() != null:
		get_tree().call_group("tabs", "queue_redraw")
