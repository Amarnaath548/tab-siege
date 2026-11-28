class_name MainController
extends Node

# MainController: Top-level scene router managing Title, Battle and Bookmark Atlas transitions.

@onready var content_holder: Node = $ContentHolder

const TitleScene: PackedScene = preload("res://scenes/title/title_screen.tscn")
const BattleScene: PackedScene = preload("res://scenes/battle/battle.tscn")
const AtlasScene: PackedScene = preload("res://scenes/atlas/bookmark_atlas.tscn")
const SettingsModalScene: PackedScene = preload("res://scenes/settings_modal.tscn")

var current_view: Node = null
var settings_modal: CanvasLayer = null
var _last_battle_endless: bool = false

func _ready() -> void:
	settings_modal = SettingsModalScene.instantiate()
	add_child(settings_modal)
	if settings_modal.has_signal("quit_requested"):
		settings_modal.quit_requested.connect(load_atlas)
	load_title()

func clear_current_view() -> void:
	if current_view != null and is_instance_valid(current_view):
		current_view.queue_free()
		current_view = null

# The title screen owns a live attract-mode Battle. LAUNCH SESSION routes through
# here so the skirmish is fully disposed and match state is pristine before the
# Atlas (and subsequently a real match) is created.
func load_title() -> void:
	clear_current_view()
	BattleManager.reset_match()
	var title: Node = TitleScene.instantiate()
	if title.has_signal("session_requested"):
		title.session_requested.connect(load_atlas)
	if title.has_signal("settings_requested"):
		title.settings_requested.connect(_on_settings_requested.bind(false))
	if title.has_signal("quit_requested"):
		title.quit_requested.connect(_on_quit_requested)
	content_holder.add_child(title)
	current_view = title

func load_battle(endless: bool = false) -> void:
	clear_current_view()
	BattleManager.reset_match()
	_last_battle_endless = endless
	var battle: Node = BattleScene.instantiate()
	battle.set("start_in_endless_mode", endless)
	if battle.has_signal("open_atlas_requested"):
		battle.open_atlas_requested.connect(load_atlas)
	if battle.has_signal("battle_restarted"):
		battle.battle_restarted.connect(func(): load_battle(_last_battle_endless))
	if battle.has_signal("settings_requested"):
		battle.settings_requested.connect(_on_settings_requested.bind(true))
	content_holder.add_child(battle)
	current_view = battle

func load_atlas() -> void:
	clear_current_view()
	BattleManager.reset_match()
	var atlas: Node = AtlasScene.instantiate()
	if atlas.has_signal("start_battle_requested"):
		atlas.start_battle_requested.connect(load_battle)
	if atlas.has_signal("start_endless_requested"):
		atlas.start_endless_requested.connect(func(): load_battle(true))
	if atlas.has_signal("settings_requested"):
		atlas.settings_requested.connect(_on_settings_requested.bind(false))
	content_holder.add_child(atlas)
	current_view = atlas

func _on_settings_requested(from_battle: bool) -> void:
	if settings_modal == null or not is_instance_valid(settings_modal):
		return
	if settings_modal.has_method("open"):
		settings_modal.open(from_battle)

func _on_quit_requested() -> void:
	get_tree().quit()
