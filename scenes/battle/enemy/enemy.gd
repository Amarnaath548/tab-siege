class_name Enemy
extends Node2D

# Enemy units marching/rushing toward player tabs:
# - Pop-Up Swarm: fast, low-HP rusher bot.
# - Cookie Tracker: medium unit that steals coins unless intercepted.
# - Malware Brute: heavy tank that anchors on L-shape corners.
# Full-color sliced bot sprites stay un-tinted; the soft glowing HP bar and a
# white hit-flash overlay are layered around them.

signal enemy_defeated(enemy: Enemy)

enum EnemyType {
	POP_UP_SWARM,
	COOKIE_TRACKER,
	MALWARE_BRUTE
}

@export var enemy_type: EnemyType = EnemyType.POP_UP_SWARM

# Faction that owns this wave. Defaults to rival for all legacy call sites;
# attract mode also spawns player-owned waves for the opposing AI controller.
var faction: String = "rival"

const SPRITE_PATHS := {
	EnemyType.POP_UP_SWARM: "res://assets/sprites/enemy_popup.tres",
	EnemyType.COOKIE_TRACKER: "res://assets/sprites/enemy_cookie.tres",
	EnemyType.MALWARE_BRUTE: "res://assets/sprites/enemy_malware.tres"
}
const SPRITE_SIZES := {
	EnemyType.POP_UP_SWARM: 40.0,
	EnemyType.COOKIE_TRACKER: 38.0,
	EnemyType.MALWARE_BRUTE: 50.0
}

# White damage flash drawn above the un-tinted sprite.
class HitFlash extends Node2D:
	var extent: Vector2 = Vector2(36.0, 36.0)
	var alpha: float = 0.0
	var round_shape: bool = false

	func _draw() -> void:
		if alpha <= 0.0:
			return
		var col := Color(1.0, 1.0, 1.0, alpha)
		if round_shape:
			draw_circle(Vector2.ZERO, minf(extent.x, extent.y) * 0.5, col)
		else:
			VisualThemeLib.draw_round_rect(
				self, Rect2(-extent * 0.5, extent), 10.0, col
			)

var max_hp: float = 30.0
var current_hp: float = 30.0
var base_speed: float = 80.0
var move_speed: float = 80.0

var target_tab: Node2D = null
var is_slowed: bool = false
var slow_timer: float = 0.0

var coin_steal_timer: float = 0.0
var attack_timer: float = 0.0
var hit_flash: float = 0.0

# Cookie Tracker lifetime steal cap & refund tracking
const MAX_STOLEN_COINS: int = 15
var coins_stolen_by_this_enemy: int = 0

var _sprite: Sprite2D = null
var _hit_flash: HitFlash = null

func _ready() -> void:
	add_to_group("enemies")
	_setup_stats()
	_setup_sprite()
	queue_redraw()

# Exposed for cross-node faction guards.
func owner_faction() -> String:
	return faction

func set_faction(value: String) -> void:
	faction = "player" if value == "player" else "rival"
	queue_redraw()

func _target_faction() -> String:
	return "player" if faction == "rival" else "rival"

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

func _setup_sprite() -> void:
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.name = "Sprite2D"
		_sprite.z_index = 1
		_sprite.centered = true
		_sprite.modulate = Color.WHITE
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(_sprite)

	if _hit_flash == null:
		_hit_flash = HitFlash.new()
		_hit_flash.name = "HitFlash"
		_hit_flash.z_index = 3
		add_child(_hit_flash)

	var path := String(SPRITE_PATHS.get(enemy_type, ""))
	if path == "" or not ResourceLoader.exists(path):
		return
	var tex := load(path) as Texture2D
	if tex == null:
		return

	_sprite.texture = tex
	var target_size := float(SPRITE_SIZES.get(enemy_type, 40.0))
	var max_dim := maxf(tex.get_width(), tex.get_height())
	if max_dim > 0.0:
		_sprite.scale = Vector2(target_size / max_dim, target_size / max_dim)
	_sprite.position = Vector2.ZERO

	_hit_flash.extent = Vector2(target_size * 0.92, target_size * 0.92)
	_hit_flash.round_shape = enemy_type == EnemyType.COOKIE_TRACKER

func _setup_stats() -> void:
	match enemy_type:
		EnemyType.POP_UP_SWARM:
			max_hp = 25.0
			base_speed = 110.0
		EnemyType.COOKIE_TRACKER:
			max_hp = 60.0
			base_speed = 55.0
		EnemyType.MALWARE_BRUTE:
			max_hp = 200.0
			base_speed = 32.0
	current_hp = max_hp
	move_speed = base_speed

func init_enemy(type: EnemyType, spawn_pos: Vector2) -> void:
	enemy_type = type
	global_position = spawn_pos
	_setup_stats()
	_setup_sprite()
	queue_redraw()

func apply_wave_scaling(scale: float) -> void:
	max_hp = max_hp * scale
	current_hp = current_hp * scale
	base_speed = base_speed * minf(1.6, 1.0 + (scale - 1.0) * 0.35)
	move_speed = base_speed
	queue_redraw()

func _process(delta: float) -> void:
	if hit_flash > 0.0:
		hit_flash = maxf(0.0, hit_flash - delta * 5.0)
		if _hit_flash != null:
			_hit_flash.alpha = hit_flash * 0.58
			_hit_flash.queue_redraw()
		queue_redraw()

	# Tick slow debuff (e.g. from Firewall)
	if slow_timer > 0.0:
		slow_timer -= delta
		move_speed = base_speed * 0.5
		if slow_timer <= 0.0:
			move_speed = base_speed
	else:
		move_speed = base_speed

	_find_target()

	if target_tab != null and is_instance_valid(target_tab):
		var target_pos: Vector2 = target_tab.global_position
		var dist := global_position.distance_to(target_pos)

		# Movement toward target tab
		if dist > 32.0:
			var dir := (target_pos - global_position).normalized()
			global_position += dir * move_speed * delta
		else:
			# Close range interaction with target tab
			_interact_with_tab(delta)

	# Cookie Tracker passive coin stealing
	if enemy_type == EnemyType.COOKIE_TRACKER:
		coin_steal_timer += delta
		if coin_steal_timer >= 2.0:
			coin_steal_timer = 0.0
			_steal_coins()

func _find_target() -> void:
	var wanted_faction := _target_faction()
	if target_tab != null and is_instance_valid(target_tab):
		if target_tab.has_method("is_alive") and not target_tab.is_alive():
			target_tab = null
		elif target_tab.has_method("is_owned_by") and not target_tab.is_owned_by(wanted_faction):
			target_tab = null

	if target_tab == null:
		var bm = get_node_or_null("/root/BattleManager")
		var enemy_tabs := get_tree().get_nodes_in_group("tabs").filter(
			func(t): return is_instance_valid(t) and t.has_method("is_owned_by") and t.is_owned_by(wanted_faction) and t.has_method("is_alive") and t.is_alive()
		)
		if enemy_tabs.is_empty():
			return

		# Malware Brute prioritizes an L-shape corner held by the target faction.
		if enemy_type == EnemyType.MALWARE_BRUTE and bm and not bm.triangulation_nodes.is_empty():
			var l_tabs = bm.triangulation_nodes.filter(
				func(t): return is_instance_valid(t) and t.has_method("is_owned_by") and t.is_owned_by(wanted_faction) and t.has_method("is_alive") and t.is_alive()
			)
			if not l_tabs.is_empty():
				target_tab = l_tabs[0]
				return

		# Otherwise target the closest opposing tab.
		var closest_tab: Node2D = null
		var min_dist: float = 999999.0
		for t in enemy_tabs:
			var d := global_position.distance_to(t.global_position)
			if d < min_dist:
				min_dist = d
				closest_tab = t
		target_tab = closest_tab

func _interact_with_tab(delta: float) -> void:
	match enemy_type:
		EnemyType.POP_UP_SWARM:
			# Fast rush explosion
			if is_instance_valid(target_tab) and target_tab.has_method("take_damage"):
				target_tab.take_damage(15.0, faction)
			_spawn_explosion()
			queue_free()
		EnemyType.MALWARE_BRUTE:
			# Heavy tank pound
			attack_timer += delta
			if attack_timer >= 1.2:
				attack_timer = 0.0
				if is_instance_valid(target_tab) and target_tab.has_method("take_damage"):
					target_tab.take_damage(20.0, faction)
				_add_shake_trauma(0.35)
				var synth = get_node_or_null("/root/AudioSynth")
				if synth and synth.has_method("play_strike"):
					synth.play_strike()
		EnemyType.COOKIE_TRACKER:
			# Marches around player tab stealing coins
			pass

func _steal_coins() -> void:
	if coins_stolen_by_this_enemy >= MAX_STOLEN_COINS:
		return

	if faction == "rival":
		# Pinned System Tab blocks Cookie Tracker theft.
		var has_pinned := false
		if get_tree() != null:
			for tab in get_tree().get_nodes_in_group("tabs"):
				if is_instance_valid(tab) and tab.has_method("is_player") and tab.is_player() and tab.has_method("is_alive") and tab.is_alive() and String(tab.get("archetype_id")) == "pinned":
					has_pinned = true
					break
		if has_pinned:
			_show_steal_popup("BLOCKED BY PINNED TAB")
			return
		var bm = get_node_or_null("/root/BattleManager")
		if bm and bm.coins > 5:
			bm.spend_coins(5)
			coins_stolen_by_this_enemy += 5
			_show_steal_popup("-5 COINS!")
		return

	# Player-owned waves in attract mode drain the rival controller's wallet.
	for ai in get_tree().get_nodes_in_group("ai_controllers"):
		if ai == null or not ("rival_coins" in ai) or not ("faction" in ai):
			continue
		if int(ai.rival_coins) > 5 and String(ai.get("faction")) == "rival":
			ai.rival_coins -= 5
			coins_stolen_by_this_enemy += 5
			_show_steal_popup("-5 COINS!")
			return

func _show_steal_popup(text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", VisualThemeLib.ui_text_font())
	lbl.add_theme_color_override("font_color", VisualThemeLib.PURPLE)
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.position = global_position + Vector2(-20, -25)
	lbl.z_index = 30
	_get_world_parent().add_child(lbl)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 20.0, 0.7)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.7)
	tw.chain().tween_callback(lbl.queue_free)

func apply_slow(duration: float) -> void:
	slow_timer = duration
	is_slowed = true
	queue_redraw()

func take_damage(amount: float, attacker_faction: String = "player") -> void:
	# A wave can only be hit by the faction it is fighting against.
	if attacker_faction == faction:
		return

	current_hp = maxf(0.0, current_hp - amount)
	hit_flash = 1.0
	if _hit_flash != null:
		_hit_flash.alpha = 0.58
		_hit_flash.queue_redraw()
	queue_redraw()

	if current_hp <= 0.0:
		_on_defeated()

func _on_defeated() -> void:
	var refund := int(coins_stolen_by_this_enemy * 0.5)
	if faction == "rival":
		var bm = get_node_or_null("/root/BattleManager")
		if bm:
			bm.add_coins(bm.ENEMY_KILL_BOUNTY + refund)
			if bm.is_endless_mode:
				bm.add_endless_score(50 * bm.endless_wave)
		# Media tab nearby kill bonus.
		_award_media_nearby_bonus()
	else:
		for ai in get_tree().get_nodes_in_group("ai_controllers"):
			if ai == null or not ("rival_coins" in ai) or not ("faction" in ai):
				continue
			if String(ai.get("faction")) == "rival":
				ai.rival_coins += BattleManager.ENEMY_KILL_BOUNTY + refund
				break
		var bm2 = get_node_or_null("/root/BattleManager")
		if bm2 != null and bm2.is_endless_mode:
			bm2.add_endless_score(50 * bm2.endless_wave)
	_spawn_explosion()
	enemy_defeated.emit(self)
	queue_free()

func _award_media_nearby_bonus() -> void:
	if get_tree() == null:
		return
	var media_tab: Node = null
	for tab in get_tree().get_nodes_in_group("tabs"):
		if not is_instance_valid(tab) or tab.is_queued_for_deletion():
			continue
		if not (tab.has_method("is_player") and tab.is_player()):
			continue
		if String(tab.get("archetype_id")) != "media":
			continue
		if global_position.distance_to(tab.global_position) <= 220.0:
			media_tab = tab
			break
	if media_tab == null:
		return
	var bm = get_node_or_null("/root/BattleManager")
	if bm and bm.has_method("add_coins"):
		bm.add_coins(5)
	# Floating popup on the media tab.
	var lbl := Label.new()
	lbl.text = "+5 AD REV!"
	lbl.add_theme_font_override("font", VisualThemeLib.ui_text_font())
	lbl.add_theme_color_override("font_color", VisualThemeLib.CYAN)
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.position = media_tab.global_position + Vector2(-20, -30)
	lbl.z_index = 30
	var wp := media_tab.get_parent() if media_tab.get_parent() else self
	wp.add_child(lbl)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 20.0, 0.7)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.7)
	tw.chain().tween_callback(lbl.queue_free)

func _accent_color() -> Color:
	match enemy_type:
		EnemyType.POP_UP_SWARM:
			return VisualThemeLib.AMBER
		EnemyType.COOKIE_TRACKER:
			return VisualThemeLib.PURPLE
		EnemyType.MALWARE_BRUTE:
			return VisualThemeLib.PINK
	return VisualThemeLib.PINK

func _spawn_explosion() -> void:
	var accent := _accent_color()
	_add_burst(accent, 18, 45.0, 105.0, 2.0, 5.0, 0.38)
	_add_burst(Color.WHITE, 10, 70.0, 140.0, 1.0, 2.4, 0.26)

func _add_burst(
	color: Color,
	amount: int,
	vel_min: float,
	vel_max: float,
	scale_min: float,
	scale_max: float,
	lifetime: float
) -> void:
	var particles := CPUParticles2D.new()
	particles.emitting = false
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.lifetime = lifetime
	particles.amount = amount
	particles.direction = Vector2.RIGHT
	particles.spread = 180.0
	particles.gravity = Vector2.ZERO
	particles.initial_velocity_min = vel_min
	particles.initial_velocity_max = vel_max
	particles.scale_amount_min = scale_min
	particles.scale_amount_max = scale_max
	particles.color = color
	particles.global_position = global_position
	var parent_node := _get_world_parent()
	if parent_node:
		parent_node.add_child(particles)
		particles.emitting = true
		get_tree().create_timer(lifetime + 0.1).timeout.connect(particles.queue_free)

func _draw() -> void:
	var accent := _accent_color()
	var glow_radius := 24.0
	match enemy_type:
		EnemyType.POP_UP_SWARM:
			glow_radius = 24.0
		EnemyType.COOKIE_TRACKER:
			glow_radius = 26.0
		EnemyType.MALWARE_BRUTE:
			glow_radius = 32.0
	VisualThemeLib.draw_glow(
		self, Vector2.ZERO, glow_radius,
		VisualThemeLib.with_alpha(accent, 0.26), 8, 1.0
	)

	# Soft glowing HP bar.
	if current_hp < max_hp:
		var hp_w := 30.0
		var hp_pct := clampf(current_hp / max_hp, 0.0, 1.0)
		var bg_r := Rect2(-hp_w * 0.5, -22.0, hp_w, 5.0)
		var fill_r := Rect2(bg_r.position, Vector2(bg_r.size.x * hp_pct, bg_r.size.y))
		var hp_col := VisualThemeLib.GREEN if hp_pct > 0.35 else VisualThemeLib.PINK
		VisualThemeLib.draw_glow(
			self, bg_r.get_center(), 12.0,
			VisualThemeLib.with_alpha(hp_col, 0.32), 6, 1.0
		)
		VisualThemeLib.draw_round_rect(self, bg_r, 3.0, Color(0.02, 0.04, 0.08, 0.88))
		if fill_r.size.x > 0.0:
			VisualThemeLib.draw_round_rect(self, fill_r, 3.0, VisualThemeLib.with_alpha(hp_col, 0.95))
		VisualThemeLib.draw_round_rect_outline(
			self, bg_r, 3.0,
			VisualThemeLib.with_alpha(hp_col, 0.55), 1.0
		)