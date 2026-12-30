class_name GameManager
extends Node3D
## 主場景的組裝者：把場地、鏡頭、角色、規則、特效、HUD 建起來並互相介紹。
## 這裡只接線，不寫任何遊戲規則。暫停、重新開始、回主畫面也從這裡進出。

const ARENA_SCENE := preload("res://scenes/arena/Arena.tscn")
const PLAYER_SCENE := preload("res://scenes/characters/Player.tscn")
const AI_SCENE := preload("res://scenes/characters/AIPlayer.tscn")
const HUD_SCENE := preload("res://scenes/ui/GameHUD.tscn")
const START_SCENE_PATH := "res://scenes/main/Start.tscn"
const LEAGUE_SCENE_PATH := "res://scenes/main/League.tscn"
const CAREER_SCENE_PATH := "res://scenes/main/Career.tscn"
const RUN_SCENE_PATH := "res://scenes/main/Run.tscn"
const AUTOTEST_SCRIPT := "res://scripts/debug/autotest.gd"
const AUTOTEST_FLAG := "--autotest"
const SIM_SCRIPT := "res://scripts/debug/sim.gd"
## 命令列有任何 --sim 開頭的參數就進全 AI 模擬（參數由 sim.gd 驗）。
const SIM_FLAG_PREFIX := "--sim"
## 手機上 3D 畫面最多畫幾個像素高。
const MAX_RENDER_HEIGHT := 900.0
## 對手同一隊的時候（MatchRules.enemies_allied），玩家與對手各是哪一隊。
const PLAYER_TEAM := 1
const ENEMY_TEAM := 2

## 名字（2026-12-17 多米：要像玩家自己取的暱稱）：自己的名字存在手機裡（PlayerNames），AI 每場從名字庫隨機抽。
## 顏色與頭像照 TeamPalette 的順序。


## 玩家與 AI 的隊伍色。
static func player_color() -> Color:
	return TeamPalette.player_color()


static func ai_colors() -> Array[Color]:
	return TeamPalette.ai_colors()

var arena: Arena
var camera_rig: CameraRig
var player: SlimeCharacter
var characters: Array[SlimeCharacter] = []
var match_manager: MatchManager
var safe_zone: SafeZone
var respawn_manager: RespawnManager
var book_spawner: BookSpawner
var item_spawner: ItemBoxSpawner
## 必殺球（照時刻表出球、打破的人拿到三連斬）。
var finisher_director: FinisherOrbDirector
## 突然死亡（時間到同分的人留下來、血變一擊就倒、天上掉炸彈）。
var sudden_death: SuddenDeath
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
## 開打前的菁英出場，放完就沒了；沒有菁英、測試、模擬時是 null。
var elite_intro: EliteIntro
## 這一場是聯賽就是聯賽進度（卡片、裝備、對手血量、記勝場都看它）；單場練習、測試是 null。
var league: LeagueProgress
var _league_recorded := false
## 這一場是試玩版「打上去」就是它的進度，career_match 數這一場拿到幾個頭盔；其他是 null。
var career: CareerProgress
var career_match: CareerMatch
## 這一場是「打進羅馬」就是這一趟的進度，run_match 記這一場的勝負；其他（含模擬）是 null。
var run: RunProgress
var run_match: RunMatch
## 場上的機關；觀眾（這一場不丟東西就是 null）。
var hazards: Array[Hazard] = []
var crowd: CrowdDirector
## 「打進羅馬」這一站的資料（RunData.STATIONS 的一筆），模擬時也有；其他玩法是空的。
var station: Dictionary = {}
## 這一場是不是每人一條命（單場練習也是）：是的話血量照 GameConfig.one_life_max_hp。
var _one_life := false


func _ready() -> void:
	randomize()
	# 模擬模式：先驗參數、固定這一場的亂數種子，才開始建場景。
	var sim := _prepare_sim()
	var rules := MatchRules.for_match()
	station = RunData.station(rules.run_station)
	assert(rules.run_station == &"" or not station.is_empty(), "沒有這一站：%s" % rules.run_station)
	if not station.is_empty():
		if sim == null:
			run = RunProgress.current()
			assert(run.station == rules.run_station, "進度跟要打的站對不上：%s、%s" % [run.station, rules.run_station])
	elif CareerProgress.playing and sim == null:
		career = CareerProgress.current()
	elif LeagueProgress.playing and sim == null:
		league = LeagueProgress.current()
	_one_life = rules.lives == 1
	# 場地多大要最先定：場地、鏡頭、縮圈、角色都照 ArenaBounds 算。
	ArenaBounds.set_diameter(rules.arena_diameter)
	arena = ARENA_SCENE.instantiate() as Arena
	add_child(arena)
	# 機關比角色、縮圈先建：出生點與圈心要避開。
	for id in rules.hazards:
		var hazard := Hazard.create(id)
		hazards.append(hazard)
		add_child(hazard)
	var ai_count := rules.fighter_count - 1
	var spawn_points := arena.spawn_points_for(rules.fighter_count)
	for i in spawn_points.size():
		spawn_points[i] = Hazard.safe_point(get_tree(), spawn_points[i], Cfg.data.body_radius * 2.0)

	# 模擬時玩家那一格也換成 AI，而且不算本機玩家（不觸發擊殺慢動作）。
	var player_scene := AI_SCENE if sim != null else PLAYER_SCENE
	# 模擬不讀也不寫玩家的存檔，那一格也從名字庫抽。
	var names := PlayerNames.pick_ai_names(ai_count + 1, "")
	var player_name := names[ai_count] if sim != null else PlayerNames.player_name()
	if sim == null:
		names = PlayerNames.pick_ai_names(ai_count, player_name)
	player = _spawn_character(player_scene, player_name, player_color(), spawn_points[0], sim == null, "", &"", PLAYER_TEAM if rules.enemies_allied else 0)
	var ai_look_colors := ai_colors()
	for i in ai_count:
		var look := i % ai_look_colors.size()
		var spawn_point := spawn_points[i + 1]
		_spawn_character(
			AI_SCENE, names[i], ai_look_colors[look], spawn_point, false, rules.elites[i] if i < rules.elites.size() else "",
			rules.enemy_kinds[i] if i < rules.enemy_kinds.size() else &"", ENEMY_TEAM if rules.enemies_allied else 0
		)

	if rules.enemies_allied:
		add_child(TeamTurns.create(ENEMY_TEAM))

	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	camera_rig.target = player
	camera_rig.snap_to_target()
	camera_rig.start_opening()
	# 掛在鏡頭底下，結算台收掉場上東西時才不會一起關燈。
	camera_rig.add_child(FighterLight.new())

	feedback = ImpactFeedback.new()
	feedback.name = "ImpactFeedback"
	feedback.setup(camera_rig)
	add_child(feedback)

	add_child(EffectWarmup.new())
	if PixelFilter.wanted() and sim == null:
		add_child(PixelFilter.new())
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
	match_manager.setup(characters, rules)
	# 玩家（模擬時是代打的那一格）一倒下這場就結束。
	match_manager.player = player
	add_child(match_manager)
	match_manager.death_resolved.connect(_on_death_resolved)
	if league != null:
		# 勝負一定就記，不等決勝特寫播完：這時關掉遊戲也算贏。
		match_manager.decisive_kill.connect(func(_victim, _killer, winner: SlimeCharacter) -> void: _record_league(winner))
		match_manager.match_ended.connect(_record_league)
	if career != null:
		career_match = CareerMatch.new()
		career_match.name = "CareerMatch"
		career_match.setup(match_manager, player, career)
		add_child(career_match)
	if run != null:
		run_match = RunMatch.new()
		run_match.name = "RunMatch"
		run_match.setup(match_manager, player, run)
		add_child(run_match)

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

	finisher_director = FinisherOrbDirector.new()
	finisher_director.name = "FinisherOrbDirector"
	finisher_director.setup(match_manager, safe_zone, characters, camera_rig)
	add_child(finisher_director)

	if not rules.classic_pickups:
		for spawner: Node in [book_spawner, item_spawner, finisher_director]:
			spawner.set_process(false)

	sudden_death = SuddenDeath.new()
	sudden_death.name = "SuddenDeath"
	sudden_death.setup(match_manager, safe_zone, camera_rig)
	add_child(sudden_death)

	kill_announcer = KillAnnouncer.new()
	kill_announcer.name = "KillAnnouncer"
	kill_announcer.setup(match_manager)
	add_child(kill_announcer)

	achievement_stats = AchievementStats.new()
	achievement_stats.name = "AchievementStats"
	achievement_stats.setup(match_manager, characters, kill_announcer)
	add_child(achievement_stats)

	if sim == null:
		achievements = AchievementTracker.new()
		achievements.name = "AchievementTracker"
		achievements.setup(match_manager, achievement_stats, player, run_match)
		add_child(achievements)

	if rules.crowd_drops:
		crowd = CrowdDirector.new()
		crowd.name = "CrowdDirector"
		crowd.setup(self)
		add_child(crowd)

	hud = HUD_SCENE.instantiate() as GameHUD
	add_child(hud)
	hud.setup(match_manager, respawn_manager, player, characters, camera_rig.camera, safe_zone)
	hud.setup_finisher(finisher_director)
	hud.restart_requested.connect(_restart)
	hud.home_requested.connect(_go_home)
	hud.league_requested.connect(_go_league)
	hud.run_requested.connect(_go_run)
	hud.pause_requested.connect(pause_match)
	pause_menu = PauseMenu.new()
	pause_menu.name = "PauseMenu"
	pause_menu.resume_requested.connect(resume_match)
	pause_menu.restart_requested.connect(_restart)
	pause_menu.home_requested.connect(_go_home)
	add_child(pause_menu)
	if run != null:
		pause_menu.use_run_labels()
		pause_menu.show_hand(run.perks, run.boons)
	if career != null:
		hud.add_child(CareerHud.new(self))
	# 畫面外的對手、縮圈往哪走的箭頭掛在 HUD 底下。
	var edge_arrows := EdgeArrows.new()
	edge_arrows.setup(self)
	hud.add_child(edge_arrows)
	# 突然死亡的預告大字掛在 HUD 底下。
	var sudden_death_hud := SuddenDeathHud.new()
	sudden_death_hud.setup(sudden_death)
	hud.add_child(sudden_death_hud)
	match_manager.decisive_kill.connect(func(_victim, _killer, _winner) -> void: sudden_death_hud.close())

	if sim == null:
		var controller := _find_player_controller(player)
		controller.setup(camera_rig.camera, hud.move_stick, hud.aim_stick, hud.item_button, hud.skill_button, hud.pause_button)
		controller.setup_tap(safe_zone)
	var profiles := AIProfile.pick_for_match(characters.size(), _difficulty())
	for i in characters.size():
		var ai_controller := _find_ai_controller(characters[i])
		if ai_controller != null:
			ai_controller.setup(safe_zone, profiles[i])
	for hazard in hazards:
		hazard.setup(self)

	if AUTOTEST_FLAG in OS.get_cmdline_user_args():
		_start_autotest()
	if sim != null:
		add_child(sim)
	elif not rules.elites.is_empty() and EliteIntro.allowed():
		_play_elite_intro(rules)


## 出場時整棵樹停住，HUD 收起來，放完才開打。
func _play_elite_intro(rules: MatchRules) -> void:
	# 同一場＝同樣的菁英、人數、場地；聯賽再看打到第幾場。
	var match_key := "%s %d %.0f" % [rules.elites, rules.fighter_count, rules.arena_diameter]
	if league != null:
		match_key += " 聯賽 %d-%d" % [league.venue, league.wins]
	elif career != null:
		match_key += " 打上去 %d" % career.stage
	elif run != null:
		match_key += " 打進羅馬 %d" % run.run_seed
	elite_intro = EliteIntro.new()
	elite_intro.setup(characters, camera_rig.camera, match_key)
	elite_intro.finished.connect(func() -> void:
		elite_intro = null
		camera_rig.start_opening()
		hud.show()
	)
	hud.hide()
	add_child(elite_intro)


## 自己出局之後鏡頭改跟還沒出局的人（排名最前面的），那個人也出局就換下一個：大場地停在原地會看不到比賽。
func _on_death_resolved(victim: SlimeCharacter, _killer: SlimeCharacter, eliminated: bool) -> void:
	if not eliminated or victim != camera_rig.target:
		return
	# 玩家倒下這場就結束了：鏡頭留在他身上，看他倒地。
	if victim == player:
		return
	if not match_manager.survivors().is_empty():
		camera_rig.target = match_manager.get_ranking()[0]


## 聯賽的電腦多強看場地，試玩版看第幾關，「打進羅馬」看哪一站，單場練習看開始畫面選的。
func _difficulty() -> MatchSetup.Difficulty:
	if not station.is_empty():
		return station["difficulty"]
	if career != null:
		return career.stage_data()["difficulty"]
	return league.venue_data()["difficulty"] if league != null else MatchSetup.load_difficulty()


## 聯賽：拿第一名才算贏。輸了（玩家倒下時 winner 是別人或 null）什麼都不記，重打同一場。
func _record_league(winner: SlimeCharacter) -> void:
	if _league_recorded:
		return
	_league_recorded = true
	if winner == player:
		league.record_win()


## 手機的螢幕像素很多（一張 300 多萬點），3D 畫面全解析度畫會讓手機發燙降速：最高只畫到 MAX_RENDER_HEIGHT 那麼高再放大。
## 字、搖桿、血條不受影響，照原本的解析度畫。
func _limit_render_size() -> void:
	if not OS.has_feature("mobile"):
		return
	var window := get_window()
	window.scaling_3d_scale = minf(MAX_RENDER_HEIGHT / maxf(minf(window.size.x, window.size.y), 1.0), 1.0)


func _spawn_character(
	scene: PackedScene, display_name: String, color: Color, spawn_point: Vector3, is_local: bool, elite := "", kind := &"", team := 0
) -> SlimeCharacter:
	var character := scene.instantiate() as SlimeCharacter
	character.display_name = display_name
	character.body_color = color
	character.is_local_player = is_local
	character.team = team
	character.position = spawn_point
	# 開場面向場地中心。
	character.facing = (-spawn_point).normalized()
	if not station.is_empty():
		character.stats = RunData.player_stats() if characters.is_empty() else LeagueData.opponent_stats(station)
	elif career != null:
		character.stats = career.player_stats() if is_local else LeagueData.opponent_stats(career.stage_data())
	elif league != null:
		character.stats = league.player_stats() if is_local else LeagueData.opponent_stats(league.venue_data())
	elif _one_life:
		character.stats = LeagueData.base_stats()
	if not elite.is_empty():
		var entry := EliteData.entry(elite)
		if character.stats == null:
			character.stats = FighterStats.from_config(Cfg.data)
		EliteData.apply_stats(character.stats, elite)
		character.elite_id = elite
		character.display_name = entry["name"]
		character.kill_worth = entry["worth"]
	if kind != &"":
		EnemyKind.apply(character, kind)
	add_child(character)
	if league != null and is_local:
		character.inventory.keep_for_match(league.skill_books())
		character.visual.wear(league.gear)
	elif career != null and is_local:
		character.inventory.keep_for_match(CareerData.books(career.owned))
		character.visual.wear(career.worn_gear())
		PlayerSkill.equip(character, career.skill)
	elif run != null and is_local:
		character.health.hp = run.hp
		for id in run.perks:
			character.perks.add(id)
		Boons.apply_all(character, run.boons)
		# 商人或怪事給的戰鼓：這一場開打的前幾次跳斬不用等。
		if run.next_drum:
			character.slash.grant_free(int(RunData.drop(&"drum")["slashes"]))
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


## 「打進羅馬」一條命，不能用進場前的血重打同一站：整趟從第 1 站重來，這一場打倒人的頭盔不算，也不算倒下一次。
## 勝負已經記了就不清，直接回路線圖。其他玩法照舊重打同一場。
func _restart() -> void:
	if run != null:
		if not run_match.recorded:
			run.start_again()
		_go_run()
		return
	_leave(get_tree().reload_current_scene)


## 「打進羅馬」打到一半回主畫面就是放棄這一趟：照倒下記（勝負已經記了就不會再記）。
func _go_home() -> void:
	if run_match != null:
		run_match.give_up()
	_leave(get_tree().change_scene_to_file.bind(START_SCENE_PATH))


func _go_league() -> void:
	_leave(get_tree().change_scene_to_file.bind(CAREER_SCENE_PATH if career != null else LEAGUE_SCENE_PATH))


## 「打進羅馬」打完一場：回路線圖，選牌或結算都在那邊。
func _go_run() -> void:
	_leave(get_tree().change_scene_to_file.bind(RUN_SCENE_PATH))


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
