class_name GameManager
extends Node3D
## 主場景的組裝者：把場地、鏡頭、角色、規則、特效、HUD 建起來並互相介紹。
## 這裡只接線，不寫任何遊戲規則。暫停、重新開始、回主畫面也從這裡進出。

const ARENA_SCENE := preload("res://scenes/arena/Arena.tscn")
const PLAYER_SCENE := preload("res://scenes/characters/Player.tscn")
const AI_SCENE := preload("res://scenes/characters/AIPlayer.tscn")
const HUD_SCENE := preload("res://scenes/ui/GameHUD.tscn")
const START_SCENE_PATH := "res://scenes/main/Start.tscn"
const AUTOTEST_SCRIPT := "res://scripts/debug/autotest.gd"
const AUTOTEST_FLAG := "--autotest"
const SIM_SCRIPT := "res://scripts/debug/sim.gd"
## 命令列有任何 --sim 開頭的參數就進全 AI 模擬（參數由 sim.gd 驗）。
const SIM_FLAG_PREFIX := "--sim"
## 手機上 3D 畫面最多畫幾個像素高。
const MAX_RENDER_HEIGHT := 900.0

const PLAYER_COLOR := Color(0.36, 0.86, 0.46)
## 名字（2026-12-17 多米：要像玩家自己取的暱稱）：自己的名字存在手機裡（PlayerNames），AI 每場從名字庫隨機抽。
## AI 的外觀（顏色、結算頭像）照順序輪：紅、藍、黃。
const AI_COLORS: Array[Color] = [
	Color(0.96, 0.38, 0.4), Color(0.36, 0.62, 0.98), Color(0.98, 0.8, 0.28),
]


## 這一局玩家的角色色：上面兩個常數是卡通畫風的；平塗畫風用 AAP-64 色盤的四個本色（FlatPalette.SLIME_TONES 第 0 組）。
static func player_color() -> Color:
	return FlatPalette.SLIME_TONES[0][0] if Art.is_flat() else PLAYER_COLOR


## 這一局 AI 的角色色，順序跟 AI_COLORS 一樣（平塗：粉紅、藍、黃，FlatPalette.SLIME_TONES 第 1～3 組）。
static func ai_colors() -> Array[Color]:
	if not Art.is_flat():
		return AI_COLORS
	var colors: Array[Color] = []
	for i in range(1, FlatPalette.SLIME_TONES.size()):
		colors.append(FlatPalette.SLIME_TONES[i][0])
	return colors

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
## 場地事件（每場一次：地板塌陷／強風／草叢起火）。
var stage_events: StageEvents
## 必殺球（照時刻表出球、打破的人拿到三連斬）。
var finisher_director: FinisherOrbDirector
## 突然死亡（時間到同分的人留下來、血變一擊就倒、天上掉炸彈）。
var sudden_death: SuddenDeath
## 搶果凍玩法的規則（原本的玩法是 null）。
var jelly: JellySystem
## 整場統計（賽後趣味獎用）。
var match_stats: MatchStats
## 每隻各自的統計（成就用），與自己的成就判定、存檔（模擬模式沒有後面這個）。
var achievement_stats: AchievementStats
var achievements: AchievementTracker
## 連殺音效（一殺到五殺，越多越振奮）。
var kill_announcer: KillAnnouncer
var feedback: ImpactFeedback
var haptics: Haptics
## 決勝一擊特寫（模擬模式不建，決勝那一殺直接結算）。
var finale: DecisiveFinale
var hud: GameHUD
var pause_menu: PauseMenu


func _ready() -> void:
	randomize()
	var cfg := Cfg.data
	# 模擬模式：先驗參數、固定這一場的亂數種子，才開始建場景。
	var sim := _prepare_sim()
	# 自動試玩要的設定（整組試玩要有草叢）得在建場地之前改好。
	if AUTOTEST_FLAG in OS.get_cmdline_user_args():
		load(AUTOTEST_SCRIPT).prepare_config()

	arena = ARENA_SCENE.instantiate() as Arena
	add_child(arena)
	var spawn_points := arena.get_spawn_points()

	# 模擬時玩家那一格也換成 AI，而且不算本機玩家（不觸發擊殺慢動作）。
	var player_scene := AI_SCENE if sim != null else PLAYER_SCENE
	# 模擬不讀也不寫玩家的存檔，那一格也從名字庫抽。
	var names := PlayerNames.pick_ai_names(cfg.ai_count + 1, "")
	var player_name := names[cfg.ai_count] if sim != null else PlayerNames.player_name()
	if sim == null:
		names = PlayerNames.pick_ai_names(cfg.ai_count, player_name)
	player = _spawn_character(player_scene, player_name, player_color(), spawn_points[0], sim == null)
	var ai_look_colors := ai_colors()
	for i in cfg.ai_count:
		var look := i % ai_look_colors.size()
		var spawn_point := spawn_points[(i + 1) % spawn_points.size()]
		_spawn_character(AI_SCENE, names[i], ai_look_colors[look], spawn_point, false)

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

	add_child(EffectWarmup.new())
	_limit_render_size()

	haptics = Haptics.new()
	haptics.name = "Haptics"
	add_child(haptics)

	var aim_indicator := AimIndicator.new()
	aim_indicator.name = "AimIndicator"
	aim_indicator.setup(player)
	add_child(aim_indicator)

	match_manager = MatchManager.new()
	match_manager.name = "MatchManager"
	match_manager.setup(characters)
	add_child(match_manager)

	if sim == null:
		finale = DecisiveFinale.new()
		finale.name = "DecisiveFinale"
		finale.setup(camera_rig, feedback)
		add_child(finale)
		match_manager.finale = finale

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

	stage_events = StageEvents.new()
	stage_events.name = "StageEvents"
	stage_events.setup(match_manager, safe_zone, arena, characters)
	add_child(stage_events)

	finisher_director = FinisherOrbDirector.new()
	finisher_director.name = "FinisherOrbDirector"
	finisher_director.setup(match_manager, safe_zone, characters, camera_rig)
	add_child(finisher_director)

	sudden_death = SuddenDeath.new()
	sudden_death.name = "SuddenDeath"
	sudden_death.setup(match_manager, safe_zone, camera_rig)
	add_child(sudden_death)

	if cfg.jelly_mode:
		jelly = JellySystem.new()
		jelly.name = "JellySystem"
		jelly.setup(match_manager, safe_zone, characters)
		add_child(jelly)

	match_stats = MatchStats.new()
	match_stats.name = "MatchStats"
	match_stats.setup(match_manager, stealth, characters, finisher_director)
	add_child(match_stats)

	kill_announcer = KillAnnouncer.new()
	kill_announcer.name = "KillAnnouncer"
	kill_announcer.setup(match_manager)
	add_child(kill_announcer)

	achievement_stats = AchievementStats.new()
	achievement_stats.name = "AchievementStats"
	achievement_stats.setup(match_manager, characters, kill_announcer, jelly)
	add_child(achievement_stats)

	if sim == null:
		achievements = AchievementTracker.new()
		achievements.name = "AchievementTracker"
		achievements.setup(match_manager, achievement_stats, player)
		add_child(achievements)

	hud = HUD_SCENE.instantiate() as GameHUD
	add_child(hud)
	hud.setup(match_manager, respawn_manager, player, characters, camera_rig.camera, safe_zone, stealth)
	hud.setup_finisher(finisher_director)
	hud.restart_requested.connect(_restart)
	hud.home_requested.connect(_go_home)
	hud.pause_requested.connect(pause_match)
	pause_menu = PauseMenu.new()
	pause_menu.name = "PauseMenu"
	pause_menu.resume_requested.connect(resume_match)
	pause_menu.restart_requested.connect(_restart)
	pause_menu.home_requested.connect(_go_home)
	add_child(pause_menu)
	# 場地事件的提示掛在 HUD 底下（預告、進行中、風向箭頭）。
	var stage_event_hud := StageEventHud.new()
	stage_event_hud.name = "StageEventHud"
	stage_event_hud.setup(stage_events, camera_rig.camera, match_manager)
	hud.add_child(stage_event_hud)
	# 突然死亡的預告大字掛在 HUD 底下；結算頒獎台要整場統計發趣味獎。
	var sudden_death_hud := SuddenDeathHud.new()
	sudden_death_hud.setup(sudden_death)
	hud.add_child(sudden_death_hud)
	hud.setup_podium(match_stats)

	if sim == null:
		var controller := _find_player_controller(player)
		controller.setup(camera_rig.camera, hud.move_stick, hud.aim_stick, hud.item_button)
		controller.setup_tap(safe_zone, stealth, stage_events)
	var profiles := AIProfile.pick_for_match(characters.size(), MatchSetup.load_difficulty())
	for i in characters.size():
		var ai_controller := _find_ai_controller(characters[i])
		if ai_controller != null:
			ai_controller.setup(safe_zone, stealth, profiles[i])

	if AUTOTEST_FLAG in OS.get_cmdline_user_args():
		_start_autotest()
	if sim != null:
		add_child(sim)


## 手機的螢幕像素很多（一張 300 多萬點），3D 畫面全解析度畫會讓手機發燙降速：最高只畫到 MAX_RENDER_HEIGHT 那麼高再放大。
## 字、搖桿、血條不受影響，照原本的解析度畫。
func _limit_render_size() -> void:
	if not OS.has_feature("mobile"):
		return
	var window := get_window()
	window.scaling_3d_scale = minf(MAX_RENDER_HEIGHT / maxf(minf(window.size.x, window.size.y), 1.0), 1.0)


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


func _notification(what: int) -> void:
	# App 被切到背景，或來電、下拉通知中心蓋住：手機才會收到，電腦切視窗不算。
	var covered := what == NOTIFICATION_APPLICATION_FOCUS_OUT and OS.has_feature("mobile")
	if what == NOTIFICATION_APPLICATION_PAUSED or covered:
		pause_match()


func _exit_tree() -> void:
	# 不管怎麼離開這個場景（重新開始、回主畫面、F2／F3 重載），下一個場景都從正常速度、沒暫停開始。
	get_tree().paused = false
	Engine.time_scale = 1.0


## 暫停對戰。只有對戰進行中才停；分出勝負之後（決勝特寫、結算）不停。
func pause_match() -> void:
	if not is_node_ready() or match_manager == null or not match_manager.is_running() or get_tree().paused:
		return
	# 停住的期間收不到手指、滑鼠放開：先全部放掉、取消瞄準，恢復後才不會卡著一直走或一直瞄。
	hud.release_touches()
	player.slash.cancel_aim()
	_release_held_mouse()
	get_tree().paused = true
	pause_menu.open()


func resume_match() -> void:
	pause_menu.close()
	get_tree().paused = false


## 電腦上按著右鍵瞄準時暫停：補送一個放開給 PlayerController（瞄準已經取消，不會真的跳出去）。
func _release_held_mouse() -> void:
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		return
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = false
	event.position = get_viewport().get_mouse_position()
	get_viewport().push_input(event, true)


func _restart() -> void:
	_leave(get_tree().reload_current_scene)


func _go_home() -> void:
	_leave(get_tree().change_scene_to_file.bind(START_SCENE_PATH))


func _leave(change_scene: Callable) -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	var error: Error = change_scene.call()
	if error != OK:
		push_error("[GameManager] 換場景失敗：%s" % error_string(error))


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
