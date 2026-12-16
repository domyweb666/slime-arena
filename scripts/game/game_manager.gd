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
const SIM_SCRIPT := "res://scripts/debug/sim.gd"
## 命令列有任何 --sim 開頭的參數就進全 AI 模擬（參數由 sim.gd 驗）。
const SIM_FLAG_PREFIX := "--sim"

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
	# 模擬模式：先驗參數、固定這一場的亂數種子，才開始建場景。
	var sim := _prepare_sim()

	arena = ARENA_SCENE.instantiate() as Arena
	add_child(arena)
	var spawn_points := arena.get_spawn_points()

	# 模擬時玩家那一格也換成 AI，而且不算本機玩家（不觸發擊殺慢動作）。
	var player_scene := AI_SCENE if sim != null else PLAYER_SCENE
	player = _spawn_character(player_scene, PLAYER_NAME, PLAYER_COLOR, spawn_points[0], sim == null)
	for i in cfg.ai_count:
		var look := i % AI_NAMES.size()
		var spawn_point := spawn_points[(i + 1) % spawn_points.size()]
		_spawn_character(AI_SCENE, AI_NAMES[look], AI_COLORS[look], spawn_point, false)

	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	camera_rig.target = player
	camera_rig.snap_to_target()

	# 隱身要比特效先建：特效要問它「玩家看不看得到這個人」。
	stealth = StealthSystem.new()
	stealth.name = "StealthSystem"
	stealth.setup(arena.get_grass_patches(), characters, player)
	add_child(stealth)

	feedback = ImpactFeedback.new()
	feedback.name = "ImpactFeedback"
	feedback.setup(camera_rig, stealth)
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

	if sim == null:
		var controller := _find_player_controller(player)
		controller.setup(camera_rig.camera, hud.move_stick, hud.aim_stick, hud.item_button)
	for character in characters:
		var ai_controller := _find_ai_controller(character)
		if ai_controller != null:
			ai_controller.setup(safe_zone, stealth)

	if AUTOTEST_FLAG in OS.get_cmdline_user_args():
		_start_autotest()
	if sim != null:
		add_child(sim)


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


## 全 AI 模擬（量節奏用）：godot --headless --fixed-fps 60 --path . -- --sim --sim-matches=30
## 不是模擬、或參數不合法（sim.gd 已報錯並結束程式）就回傳 null。
func _prepare_sim() -> Node:
	var wants_sim := false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(SIM_FLAG_PREFIX):
			wants_sim = true
	if not wants_sim:
		return null
	var sim := Node.new()
	sim.name = "Sim"
	sim.set_script(load(SIM_SCRIPT))
	if not sim.prepare_match():
		sim.free()
		return null
	return sim


## 自動試玩（開發驗證用）：godot --path . -- --autotest
func _start_autotest() -> void:
	var autotest := Node.new()
	autotest.name = "Autotest"
	autotest.set_script(load(AUTOTEST_SCRIPT))
	add_child(autotest)
