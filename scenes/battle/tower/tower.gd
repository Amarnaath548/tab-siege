class_name TabTower
extends Node2D

# Turret mounted on a TabBase. Sliced T1-T4 turret sprites rotate with the aim,
# stay un-tinted and crisp, and carry a glassy upright tier badge plus
# accent-matched projectile / pulse trails. The three tower type icons are
# exposed for the HUD buy/upgrade preview slot.

signal tower_fired()
signal tower_merged(new_tier: int)

enum Tier {
	TIER_1 = 1,
	TIER_2 = 2,
	TIER_3 = 3,
	TIER_4 = 4
}

enum TowerType {
	AD_BLOCKER,
	FIREWALL,
	CACHE_CANNON
}

@export var tier: Tier = Tier.TIER_1
@export var tower_type: TowerType = TowerType.AD_BLOCKER

var faction: String = "player" # "player" or "rival"
var target_tab: Node2D = null

var fire_timer: float = 0.0
var base_fire_interval: float = 0.65
var base_damage: float = 14.0
var attack_range: float = 380.0
var is_active_focused: bool = false

# Firewall pulse visual
var pulse_anim_radius: float = 0.0
var pulse_anim_alpha: float = 0.0

const COLOR_PLAYER := Color(0.239, 0.851, 0.941)
const COLOR_RIVAL := Color(1.0, 0.361, 0.541)
const COLOR_FOCUS := Color(1.0, 0.776, 0.361)

# Type icons used by the bottom dock buy/upgrade preview.
const TYPE_ICON_PATHS := {
	TowerType.AD_BLOCKER: "res://assets/sprites/tower_adblocker.tres",
	TowerType.FIREWALL: "res://assets/sprites/tower_firewall.tres",
	TowerType.CACHE_CANNON: "res://assets/sprites/tower_cache.tres"
}

static func type_icon_path(t: TowerType) -> String:
	return String(TYPE_ICON_PATHS.get(t, ""))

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

# Upright glass tier badge drawn as a child so it never rotates with the turret.
class TierBadge extends Node2D:
	var badge_text: String = "T1"
	var accent: Color = VisualThemeLib.CYAN

	var text: String:
		get:
			return badge_text
		set(value):
			badge_text = value
			queue_redraw()

	func set_accent(value: Color) -> void:
		accent = value
		queue_redraw()

	func _draw() -> void:
		var box := Rect2(-13.0, -9.0, 26.0, 18.0)
		VisualThemeLib.draw_round_rect(
			self, box, 6.0,
			VisualThemeLib.with_alpha(VisualThemeLib.GLASS_FILL_HI, 0.96)
		)
		VisualThemeLib.draw_round_rect_outline(
			self, box, 6.0,
			VisualThemeLib.with_alpha(accent, 0.85), 1.2
		)
		draw_string(
			VisualThemeLib.ui_text_font(),
			Vector2(-8.0, 4.0),
			badge_text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			10,
			VisualThemeLib.TEXT_PRIMARY
		)

var _tier_label: TierBadge = null
var tier_label: Node2D:
	get:
		if _tier_label == null:
			_tier_label = TierBadge.new()
			_tier_label.name = "TierLabel"
			_tier_label.z_index = 3
			add_child(_tier_label)
			_tier_label.position = Vector2(0.0, -19.0)
			_tier_label.set_accent(_accent_color())
		return _tier_label
	set(value):
		_tier_label = value as TierBadge

var _sprite: Sprite2D = null

const ProjectileScene: PackedScene = preload("res://scenes/battle/tower/projectile.tscn")

func _ready() -> void:
	sync_faction_from_owner()
	_setup_sprite()
	if tier_label:
		tier_label.text = "T%d" % int(tier)
		tier_label.set_accent(_accent_color())
	_update_tower_stats()
	queue_redraw()

func _process(_delta: float) -> void:
	# A target can die between frames; drop the stale reference before it is
	# passed into any typed helper or used for aim/projectile spawn.
	if target_tab != null and not is_instance_valid(target_tab):
		target_tab = null

	# Match the mounted tab even if ownership changes without a direct setter call.
	sync_faction_from_owner()

	# Turret sprite inherits the mount's aim rotation; the tier pill stays upright.
	if _tier_label != null and is_instance_valid(_tier_label):
		_tier_label.global_rotation = 0.0
		_tier_label.global_position = global_position + Vector2(0.0, -19.0)

func _setup_sprite() -> void:
	if _sprite == null:
		_sprite = get_node_or_null("Sprite2D") as Sprite2D
		if _sprite == null:
			_sprite = Sprite2D.new()
			_sprite.name = "Sprite2D"
			add_child(_sprite)

	_sprite.z_index = 2
	_sprite.modulate = Color.WHITE
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.centered = true

	var path := "res://assets/sprites/turret_t%d.tres" % int(tier)
	if ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		if tex != null:
			_sprite.texture = tex
			var max_dim := maxf(tex.get_width(), tex.get_height())
			if max_dim > 0.0:
				var s := 34.0 / max_dim
				_sprite.scale = Vector2(s, s)
			_sprite.position = Vector2.ZERO

func _accent_color() -> Color:
	match tower_type:
		TowerType.AD_BLOCKER:
			return VisualThemeLib.PINK
		TowerType.FIREWALL:
			return VisualThemeLib.AMBER
		TowerType.CACHE_CANNON:
			return VisualThemeLib.CYAN
	return VisualThemeLib.CYAN

func _halo_color() -> Color:
	if faction == "rival":
		return VisualThemeLib.CRIMSON

	var parent_focused := is_active_focused
	var parent_node := get_parent()
	if parent_node != null and "is_active_focused" in parent_node:
		parent_focused = bool(parent_node.is_active_focused)
	return VisualThemeLib.GOLD if parent_focused else VisualThemeLib.CYAN

# Towers inherit ownership directly from the TabBase they are mounted on.
func sync_faction_from_owner() -> void:
	var parent_tab := get_parent()
	if parent_tab == null or not parent_tab.has_method("owner_faction"):
		return
	var owned := String(parent_tab.owner_faction())
	if owned == "player" or owned == "rival" or owned == "neutral":
		faction = owned

func _node_owner_faction(node: Node) -> String:
	if not is_instance_valid(node):
		return ""
	if node.has_method("owner_faction"):
		var owned := String(node.owner_faction())
		if owned == "player" or owned == "rival" or owned == "neutral":
			return owned
	return ""

# Strict hostile filter: no friendly tabs, no neutral tabs, no same-faction bots.
func _is_enemy_target(candidate: Variant) -> bool:
	if not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
		return false
	if candidate.has_method("is_alive") and not candidate.is_alive():
		return false
	if "current_hp" in candidate and candidate.current_hp <= 0.0:
		return false
	var candidate_faction := _node_owner_faction(candidate)
	if candidate_faction == "" or candidate_faction == "neutral" or candidate_faction == faction:
		return false
	if faction == "player":
		return candidate_faction == "rival"
	if faction == "rival":
		return candidate_faction == "player"
	return false

func set_tier(new_tier: Tier) -> void:
	tier = new_tier
	_setup_sprite()
	if tier_label:
		tier_label.text = "T%d" % int(tier)
		tier_label.set_accent(_accent_color())
	match tier:
		Tier.TIER_1, Tier.TIER_2:
			tower_type = TowerType.AD_BLOCKER
		Tier.TIER_3:
			tower_type = TowerType.FIREWALL
		Tier.TIER_4:
			tower_type = TowerType.CACHE_CANNON
	_update_tower_stats()
	queue_redraw()
	tower_merged.emit(int(tier))

func set_tower_type(new_type: TowerType) -> void:
	tower_type = new_type
	if tier_label:
		tier_label.set_accent(_accent_color())
	_update_tower_stats()
	queue_redraw()

func set_active_focus(focused: bool) -> void:
	is_active_focused = focused
	queue_redraw()

func _update_tower_stats() -> void:
	match tower_type:
		TowerType.AD_BLOCKER:
			base_damage = 12.0 * float(tier)
			base_fire_interval = maxf(0.25, 0.60 / float(tier))
			attack_range = 380.0
		TowerType.FIREWALL:
			base_damage = 25.0 * float(tier)
			base_fire_interval = 1.30
			attack_range = 220.0
		TowerType.CACHE_CANNON:
			base_damage = 50.0 * float(tier)
			base_fire_interval = 1.80
			attack_range = 580.0

func get_cost() -> int:
	match tier:
		Tier.TIER_1: return 20
		Tier.TIER_2: return 45
		Tier.TIER_3: return 90
		Tier.TIER_4: return 180
	return 20

func can_merge_with(other: TabTower) -> bool:
	return other != null and other != self and other.tier == tier and int(tier) < int(Tier.TIER_4)

func merge_upgrade() -> bool:
	if int(tier) < int(Tier.TIER_4):
		set_tier((int(tier) + 1) as Tier)
		var synth := get_node_or_null("/root/AudioSynth")
		if synth:
			synth.play_merge()
		return true
	return false

func process_firing(delta: float, fire_rate_multiplier: float, can_fire: bool) -> void:
	if pulse_anim_alpha > 0.0:
		pulse_anim_radius += delta * 240.0
		pulse_anim_alpha = maxf(0.0, pulse_anim_alpha - delta * 2.8)
		queue_redraw()

	if not can_fire or fire_rate_multiplier <= 0.0:
		return

	if tower_type == TowerType.FIREWALL:
		fire_timer += delta
		var effective_interval := base_fire_interval / fire_rate_multiplier
		if fire_timer >= effective_interval:
			fire_timer = 0.0
			_execute_firewall_pulse()
		return

	_acquire_target()

	if target_tab != null and is_instance_valid(target_tab):
		var dir: Vector2 = (target_tab.global_position - global_position).normalized()
		rotation = lerp_angle(rotation, dir.angle(), delta * 12.0)

		fire_timer += delta
		var effective_interval := base_fire_interval / fire_rate_multiplier
		if fire_timer >= effective_interval:
			fire_timer = 0.0
			_fire_projectile()
	else:
		fire_timer = 0.0

func _execute_firewall_pulse() -> void:
	pulse_anim_radius = 16.0
	pulse_anim_alpha = 1.0
	queue_redraw()

	var synth := get_node_or_null("/root/AudioSynth")
	if synth:
		synth.play_strike()

	# Rival-owned bots are hostile only to player towers; same-faction bots are
	# always skipped by _is_enemy_target().
	var enemy_bots = get_tree().get_nodes_in_group("enemies")
	for e in enemy_bots:
		if _is_enemy_target(e) and global_position.distance_to(e.global_position) <= attack_range:
			if e.has_method("take_damage"):
				e.take_damage(base_damage, faction)
			if e.has_method("apply_slow"):
				e.apply_slow(2.0)

	# Player towers hit Rival tabs; Rival towers hit Player tabs. Neutral and
	# friendly tabs are excluded by the strict hostile filter.
	var enemy_tabs = get_tree().get_nodes_in_group("tabs").filter(
		func(t): return _is_enemy_target(t)
	)
	for et in enemy_tabs:
		if global_position.distance_to((et as Node2D).global_position) <= attack_range:
			if et.has_method("take_damage"):
				et.take_damage(base_damage * 0.6, faction)

	tower_fired.emit()

func _acquire_target() -> void:
	if target_tab != null and is_instance_valid(target_tab) and (not _is_enemy_target(target_tab) or global_position.distance_to(target_tab.global_position) > attack_range):
		target_tab = null

	if target_tab == null:
		if tower_type == TowerType.CACHE_CANNON and faction == "player":
			var candidate_tabs := get_tree().get_nodes_in_group("tabs").filter(
				func(t): return _is_enemy_target(t)
			)
			var max_hp_val := -1.0
			for t in candidate_tabs:
				if global_position.distance_to((t as Node2D).global_position) <= attack_range:
					if t.current_hp > max_hp_val:
						max_hp_val = t.current_hp
						target_tab = t as Node2D
			if target_tab != null:
				return

		if faction == "player":
			var enemies = get_tree().get_nodes_in_group("enemies").filter(
				func(e): return _is_enemy_target(e)
			)
			var closest_enemy_dist := attack_range
			for e in enemies:
				var d = global_position.distance_to((e as Node2D).global_position)
				if d < closest_enemy_dist:
					closest_enemy_dist = d
					target_tab = e as Node2D
			if target_tab != null:
				return

		var all_tabs := get_tree().get_nodes_in_group("tabs").filter(
			func(t): return _is_enemy_target(t)
		)
		var closest_dist := attack_range
		for tab in all_tabs:
			var d: float = global_position.distance_to((tab as Node2D).global_position)
			if d < closest_dist:
				closest_dist = d
				target_tab = tab as Node2D

func _fire_projectile() -> void:
	if target_tab == null or not is_instance_valid(target_tab):
		return

	var proj: Projectile = ProjectileScene.instantiate()
	var spawn_pos := global_position + Vector2(cos(rotation), sin(rotation)) * 14.0
	proj.init_projectile(spawn_pos, target_tab, base_damage, faction, _accent_color())

	_get_world_parent().add_child(proj)
	if tower_type == TowerType.CACHE_CANNON:
		_add_shake_trauma(0.22)
	tower_fired.emit()

func _draw() -> void:
	var accent := _accent_color()
	var halo := _halo_color()

	# Ambient halo matches the owning tab: cyan / gold when focused / crimson.
	VisualThemeLib.draw_glow(
		self, Vector2.ZERO, 27.0,
		VisualThemeLib.with_alpha(halo, 0.26), 10, 1.0
	)

	# Accent-matched Firewall pulse trail.
	if pulse_anim_alpha > 0.0:
		for i in range(4):
			var t := float(i) / 3.0
			var width := lerpf(15.0, 3.0, t)
			var alpha := pulse_anim_alpha * lerpf(0.10, 0.55, t)
			draw_arc(
				Vector2.ZERO, pulse_anim_radius, 0.0, TAU, 48,
				VisualThemeLib.with_alpha(accent, alpha), width, true
			)

	# Fallback vector badge only if an atlas sprite is unavailable.
	if _sprite == null or _sprite.texture == null:
		_draw_fallback_icon(accent)

func _draw_fallback_icon(accent: Color) -> void:
	match tower_type:
		TowerType.AD_BLOCKER:
			var pts := PackedVector2Array()
			for i in range(8):
				var angle := i * (TAU / 8.0) + (PI / 8.0)
				pts.append(Vector2(cos(angle), sin(angle)) * 15.0)
			draw_colored_polygon(pts, VisualThemeLib.with_alpha(accent, 0.90))
		TowerType.FIREWALL:
			draw_circle(Vector2.ZERO, 16.0, VisualThemeLib.with_alpha(accent, 0.90))
		TowerType.CACHE_CANNON:
			draw_circle(Vector2.ZERO, 16.0, VisualThemeLib.with_alpha(accent, 0.90))