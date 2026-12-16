class_name GameManager
extends Node3D
## 主場景的組裝者：把場地、鏡頭、角色、規則、特效、HUD 建起來並互相介紹。
## 這裡只接線，不寫任何遊戲規則。

const ARENA_SCENE := preload("res://scenes/arena/Arena.tscn")
const PLAYER_SCENE := preload("res://scenes/characters/Player.tscn")
const AI_SCENE := preload("res://scenes/characters/AIPlayer.tscn")
const HUD_SCENE := preload("res://scenes/ui/GameHUD.tscn")
const AUTOTEST_SCRIPT := "res://scripts/debug/autotest.gd"
const AUTOTEST_FLAG := "--autotest"

const PLAYER_NAME := "你"
const PLAYER_COLOR := Color(0.36, 0.86, 0.46)
const AI_NAMES: Array[String] = ["小紅", "小藍", "小黃"]
const AI_COLORS: Array[Color] = [
	Color(0.96, 0.38, 0.4), Color(0.36, 0.62, 0.98), Color(0.98, 0.8, 0.28),
]

var arena: Arena
var camera_rig: CameraRig
var player: SlimeCharacter
var characters: Array[SlimeCharacter] = []
var match_manager: MatchManager
var safe_zone: SafeZone
var respawn_manager: RespawnManager
var stealth: StealthSystem
var book_spawner: BookSpawner
var item_spawner: ItemBoxSpawner
var feedback: ImpactFeedback
var hud: GameHUD


func _ready() -> void:
	randomize()
	var cfg := Cfg.data

	arena = ARENA_SCENE.instantiate() as Arena
	add_child(arena)
	var spawn_points := arena.get_spawn_points()

	player = _spawn_character(PLAYER_SCENE, PLAYER_NAME, PLAYER_COLOR, spawn_points[0], true)
	for i in cfg.ai_count:
		var look := i % AI_NAMES.size()
		var spawn_point := spawn_points[(i + 1) % spawn_points.size()]
		_spawn_character(AI_SCENE, AI_NAMES[look], AI_COLORS[look], spawn_point, false)

	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	camera_rig.target = player
	camera_rig.snap_to_target()

	feedback = ImpactFeedback.new()
	feedback.name = "ImpactFeedback"
	feedback.setup(camera_rig)
	add_child(feedback)

	var aim_indicator := AimIndicator.new()
	aim_indicator.name = "AimIndicator"
	aim_indicator.setup(player)
	add_child(aim_indicator)

	match_manager = MatchManager.new()
	match_manager.name = "MatchManager"
	match_manager.setup(characters)
	add_child(match_manager)

	safe_zone = SafeZone.new()
	safe_zone.name = "SafeZone"
	safe_zone.setup(match_manager)
	add_child(safe_zone)

	respawn_manager = RespawnManager.new()
	respawn_manager.name = "RespawnManager"
	respawn_manager.setup(match_manager, safe_zone)
	add_child(respawn_manager)

	stealth = StealthSystem.new()
	stealth.name = "StealthSystem"
	stealth.setup(arena.get_grass_patches(), characters, player)
	add_child(stealth)

	book_spawner = BookSpawner.new()
	book_spawner.name = "BookSpawner"
	book_spawner.setup(match_manager, safe_zone)
	add_child(book_spawner)

	item_spawner = ItemBoxSpawner.new()
	item_spawner.name = "ItemBoxSpawner"
	item_spawner.setup(match_manager, safe_zone)
	add_child(item_spawner)

	hud = HUD_SCENE.instantiate() as GameHUD
	add_child(hud)
	hud.setup(match_manager, respawn_manager, player, characters, camera_rig.camera, safe_zone, stealth)
	hud.restart_requested.connect(_restart)

	var controller := _find_player_controller(player)
	controller.setup(camera_rig.camera, hud.move_stick, hud.aim_stick, hud.item_button)
	for character in characters:
		var ai_controller := _find_ai_controller(character)
		if ai_controller != null:
			ai_controller.setup(safe_zone, stealth)

	if AUTOTEST_FLAG in OS.get_cmdline_user_args():
		_start_autotest()


func _spawn_character(
	scene: PackedScene, display_name: String, color: Color, spawn_point: Vector3, is_local: bool
) -> SlimeCharacter:
	var character := scene.instantiate() as SlimeCharacter
	character.display_name = display_name
	character.body_color = color
	character.is_local_player = is_local
	character.position = spawn_point
	# 開場面向場地中心。
	character.facing = (-spawn_point).normalized()
	add_child(character)
	characters.append(character)
	return character


func _find_player_controller(character: SlimeCharacter) -> PlayerController:
	for child in character.get_children():
		if child is PlayerController:
			return child
	assert(false, "Player.tscn 底下找不到 PlayerController")
	return null


## 這隻角色底下的 AI 控制器。玩家那一隻沒有，回傳 null。
func _find_ai_controller(character: SlimeCharacter) -> AIController:
	for child in character.get_children():
		if child is AIController:
			return child
	return null


func _restart() -> void:
	get_tree().reload_current_scene()


## 自動試玩（開發驗證用）：godot --path . -- --autotest
func _start_autotest() -> void:
	var autotest := Node.new()
	autotest.name = "Autotest"
	autotest.set_script(load(AUTOTEST_SCRIPT))
	add_child(autotest)
