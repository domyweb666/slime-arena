extends Node
## 自動試玩（開發驗證用，正常遊玩不會載入）。
## 前三組驗的是原本的 11 殺，一定要加 --mode=classic（遊戲預設是搶果凍，沒加會直接報錯結束）。
## 用法：godot --path . -- --mode=classic --autotest            → 操作、戰鬥、搖桿、無敵、技能書、縮圈、草叢、
##                                                 撿取模式、問號箱與五個道具、打到 11 殺結束（這場用「書和道具都有」）
##       godot --path . -- --mode=classic --autotest --aitest   → 只跑電腦對手那幾項（打法、難度、四種打法的行為），不截圖，可以加 --headless
##       godot --path . -- --mode=classic --autotest --timeup   → 跑滿 180 秒、時間到同分進突然死亡、打到分出勝負
## 會模擬真的鍵盤、滑鼠、觸控事件（走跟玩家一樣的輸入路徑），逐項檢查並截圖到 .autotest/。
## 草叢預設不放，但上面三組都有用到草叢的段落，所以會自己把草叢開起來（prepare_config）；
## --sceneshot、--showcase 是截圖，照預設（沒有草）。

const SHOT_DIR := "res://.autotest/"
## 截圖最多等畫面多久（毫秒）。
const SHOT_TIMEOUT_MSEC := 10000
const TIMEUP_FLAG := "--timeup"
const AITEST_FLAG := "--aitest"
## 只跑「戰鬥表現力」的固定鏡頭截圖（做改前改後對照圖用），存成 .autotest/showcase_*.png。
const SHOWCASE_FLAG := "--showcase"
## 只截場景對照圖（舊／新場景各跑一次，配 --scene=old|new）：對戰中一張、拉遠俯瞰一張，存成 .autotest/scene_<名>_*.png。
const SCENESHOT_FLAG := "--sceneshot"
## 只截搶果凍玩法的畫面（配 --mode=jelly），存到 .autotest/jelly/。
const JELLYSHOT_FLAG := "--jellyshot"
const FAST_FORWARD := 6.0
## 史萊姆身體（翻滾、無敵閃爍都作用在這個節點）在 SlimeVisual 底下的路徑。
const SPIN_PATH := ^"HeightPivot/Yaw/Lean/Squash/Spin"
const SQUASH_PATH := ^"HeightPivot/Yaw/Lean/Squash"
const YAW_PATH := ^"HeightPivot/Yaw"
## 瞄準、蓄勢時身體的長寬高最多跟原形差幾成、身體中心最多偏離腳下幾公尺（待機的小彈動約 0.04，舊的拉彈弓與壓扁都在 0.5 以上）。
const SHAPE_TOLERANCE := 0.09
const SHAPE_SHIFT_TOLERANCE := 0.05
## 起跳前後身體高矮每秒最多變幾倍（正常約 9；從壓扁直接跳到原形那種一格的跳動在 30 以上）。
const SHAPE_MAX_RATE := 14.0

## 「再來一局」會重新載入場景，這個腳本也會跟著重生，所以結果要用 static 帶過去。
static var _restarted := false
static var _failures: Array[String] = []
static var _passes := 0

var _gm: GameManager
var _cfg: GameConfig
var _player: SlimeCharacter
var _dummy: SlimeCharacter
var _game_clock := 0.0
## 空中互撞測試用：發生了幾次空中互撞。
var _air_clashes := 0
## 道具測試用：每一次用道具的紀錄 { "character", "type" }。
var _item_uses: Array[Dictionary] = []


## GameManager 在建場地之前呼叫：整組試玩（主組、--aitest、--timeup）把草叢開起來。
## 只截圖的 --sceneshot、--showcase 不開；命令列明寫 --no-grass 也不開（照寫的為準）。
static func prepare_config() -> void:
	var arguments := OS.get_cmdline_user_args()
	if JELLYSHOT_FLAG in arguments:
		return
	if SCENESHOT_FLAG in arguments or SHOWCASE_FLAG in arguments:
		return
	if Cfg.data.jelly_mode:
		push_error("[Autotest] 這組試玩驗的是原本的 11 殺，要加 %s=classic" % Cfg.MODE_FLAG)
		Cfg.get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	if Cfg.NO_GRASS_FLAG in arguments:
		return
	Cfg.data.grass_enabled = true
	print("[Autotest] 整組試玩：場上放草叢")


func _ready() -> void:
	_gm = get_parent() as GameManager
	assert(_gm != null, "Autotest 必須掛在 GameManager 底下")
	_cfg = Cfg.data
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	_run.call_deferred()


## 切到舊規則時先記下設定檔的預設（連斬、存幾格、連鎖碰撞），切回來用。
var _default_rules: Array = []


func _process(delta: float) -> void:
	_game_clock += delta


func _run() -> void:
	_player = _gm.player
	_dummy = _gm.characters[1]
	await _frames(10)
	if _restarted:
		await _test_after_restart()
	elif SCENESHOT_FLAG in OS.get_cmdline_user_args():
		await _scene_shots()
		get_tree().quit()
		return
	elif JELLYSHOT_FLAG in OS.get_cmdline_user_args():
		await _jelly_shots()
	elif SHOWCASE_FLAG in OS.get_cmdline_user_args():
		_set_ai_enabled(false)
		_set_match_clock_enabled(false)
		await _showcase_combat("showcase_")
	elif AITEST_FLAG in OS.get_cmdline_user_args():
		_set_ai_enabled(false)
		_set_match_clock_enabled(false)
		_gm.safe_zone.lethal = false
		_test_ai_profiles()
		await _test_ai_styles()
	elif TIMEUP_FLAG in OS.get_cmdline_user_args():
		_use_plain_ai()
		# 這組靠「休戰＝全員無敵」撐到時間到，圈外即死不認無敵，所以整組關掉圈外判死（圈外即死在主組測）。
		_gm.safe_zone.lethal = false
		await _test_time_up()
		# 按「再來一局」：場景重載，新的一局由新的 Autotest 接手檢查。
		_restarted = true
		_gm.hud.restart_requested.emit()
		return
	else:
		_set_ai_enabled(false)
		# 單項測試期間對戰時間不走（不縮圈）、不自動出書，才不會互相干擾。
		_set_match_clock_enabled(false)
		# 電腦每場隨機抽打法、難度照玩家存檔：單項測試一律換成沒有特色的普通電腦，結果才固定；完整對戰前再換回來。
		_use_plain_ai()
		# 單項測試會把時間往後調、把人隨手擺在圈外：圈外判死先關掉，縮圈測試與完整對戰自己打開。
		_gm.safe_zone.lethal = false
		# 單項測試會讓假人死很多次、玩家殺很多次，先把命數與目標殺數調到用不完；
		# 命數與出局有自己的測試，目標殺數在「再來一局」之後測。
		var saved_lives := _cfg.lives
		var saved_kill_target := _cfg.kill_target
		_cfg.lives = 999
		_cfg.kill_target = 999
		await _test_keyboard_move()
		await _test_mouse_slash()
		# 下面標「舊規則」的幾段是照一格、3 秒冷卻、打中不還格寫的，跑的時候把連斬、存兩格、連鎖碰撞關掉，跑完開回預設。
		_set_classic_rules(true)
		await _test_cooldown()
		await _test_two_hits_kill()
		await _test_combat_juice()
		await _test_crowded_landing()
		await _test_air_clash()
		_set_classic_rules(false)
		await _test_player_death()
		await _test_touch_sticks()
		await _test_touch_response()
		await _test_respawn_invuln()
		await _test_book_instant()
		_set_classic_rules(true)
		await _test_book_double()
		_set_classic_rules(false)
		await _test_slash_experiments()
		await _test_crash_experiment()
		await _test_book_shock()
		await _test_book_lethal()
		_set_classic_rules(true)
		await _test_book_chain()
		_set_classic_rules(false)
		await _test_book_pickup()
		await _test_safe_zone()
		await _test_grass_stealth()
		await _test_aim_color_invulnerable()
		await _test_foot_rings()
		_set_classic_rules(true)
		await _test_aim_keeps_shape()
		_set_classic_rules(false)
		await _test_camera_follow()
		await _test_notice_fade()
		await _test_knockback_toward_edge()
		await _test_knockback_hurt_scaling()
		await _test_pickup_modes()
		await _test_item_roll_weights()
		# 道具的單項測試都在「書和道具都有」模式下跑（道具鈕才會出現），跑完還原。
		var saved_mode := _cfg.pickup_mode
		_cfg.pickup_mode = GameConfig.PickupMode.BOTH
		await _test_item_box_pickup()
		await _test_item_shield()
		_set_classic_rules(true)
		await _test_item_spring()
		await _test_item_mine()
		_set_classic_rules(false)
		await _test_item_quake()
		await _test_item_grow()
		await _test_item_button()
		await _test_ai_items()
		_test_ai_profiles()
		await _test_ai_styles()
		await _test_item_death_clear()
		await _test_crates()
		await _test_stage_events()
		_cfg.pickup_mode = saved_mode
		await _test_lives_and_elimination()
		_cfg.lives = saved_lives
		_cfg.kill_target = saved_kill_target
		_set_match_clock_enabled(true)
		_set_classic_rules(true)
		await _test_finisher_orb()
		_set_classic_rules(false)
		await _test_full_match()
	_report()


# ---------- 各項測試 ----------

## 場景對照截圖：AI 打一陣子截一張遊戲畫面，再把鏡頭拉高拉遠截整個場地。
func _scene_shots() -> void:
	var prefix := "scene_%s_" % ("new" if Art.is_new_scene() else "old")
	_set_match_clock_enabled(false)
	_gm.safe_zone.lethal = false
	_place(_player, Vector3(0.5, 0, 1.0))
	_gm.camera_rig.snap_to_target()
	await _wait(2.5)
	await _shot(prefix + "1_play")
	# 拉遠：同一個鏡頭角度，視角放大，看得到牆外一圈。
	var camera := _gm.camera_rig.camera
	var saved_fov := camera.fov
	camera.far = 300.0
	camera.fov = 62.0
	_place(_player, Vector3(0.0, 0, 0.0))
	await _wait(0.8)
	await _shot(prefix + "2_overview")
	camera.fov = saved_fov
	_gm.camera_rig.process_mode = Node.PROCESS_MODE_DISABLED
	var saved_camera := camera.transform
	camera.global_position = Vector3(-6, 7.5, 2.0)
	camera.look_at(Vector3(-9.5, 0, -6.5))
	await _frames(3)
	await _shot(prefix + "3_corner")
	camera.transform = saved_camera
	_gm.camera_rig.process_mode = Node.PROCESS_MODE_INHERIT
	await _scene_shots_pit_and_zone(prefix)


## 場景截圖的後半：掉洞（預告、磚正在掉、洞打開、長回來）與縮圈（縮到一半、第一圈縮完的全場俯瞰、有人被打飛到圈外）。
func _scene_shots_pit_and_zone(prefix: String) -> void:
	_set_ai_enabled(false)
	_park_enemies()
	await _settle()
	var events := _gm.stage_events
	var saved_open := _cfg.pit_open_time
	_cfg.pit_open_time = 1.5
	var cells: Array[Vector2i] = [Vector2i(6, 8), Vector2i(6, 9), Vector2i(8, 6)]
	var pit_center := _gm.arena.cell_center(Vector2i(6, 8))
	_place(_player, pit_center + Vector3(0, 0, 3.5))
	_gm.camera_rig.snap_to_target()
	events.start_pits(cells)
	await _wait(_cfg.pit_crack_time * 0.7)
	await _shot(prefix + "4_pit_warn")
	await _until(events.get_pits()[0].is_open, _cfg.pit_crack_time + 1.0)
	await _wait(0.2)
	await _shot(prefix + "5_pit_dropping")
	await _wait(0.6)
	await _shot(prefix + "6_pit_open")
	await _until(func() -> bool: return events.get_pits()[0].state == StagePit.State.CLOSING, 3.0)
	await _wait(0.25)
	await _shot(prefix + "7_pit_closing")
	events.clear_all()
	_cfg.pit_open_time = saved_open

	# 縮圈：第一圈縮到一半（玩家站在第一圈圓心附近）、縮完後拉遠看全場。
	var zone := _gm.safe_zone
	var first := zone.round_center(0)
	_place(_player, first + Vector3(0, 0, 1.0))
	_place(_dummy, first + Vector3(1.5, 0, -1.0))
	_gm.camera_rig.snap_to_target()
	await _set_match_elapsed((_cfg.zone_round_shrink_at[0] + _cfg.zone_round_shrink_end_at[0]) * 0.5)
	await _wait(0.4)
	await _shot(prefix + "8_zone_shrinking")
	await _set_match_elapsed(_cfg.zone_round_announce_at[1] + 0.5)
	# 假人從圈邊被打飛到圈外：還在空中，要看得到。
	var edge := first + Vector3(-(_cfg.zone_round_radius[0] - 0.8), 0, 0)
	_place(_player, first + Vector3(-1.5, 0, 1.0))
	_place(_dummy, edge)
	_gm.camera_rig.snap_to_target()
	await _wait(0.4)
	_dummy.push_away(Vector3.LEFT, 4.0)
	await _wait(0.18)
	await _shot(prefix + "9_zone_knocked_out")
	await _settle()
	var camera := _gm.camera_rig.camera
	camera.far = 300.0
	camera.fov = 62.0
	_place(_player, Vector3.ZERO)
	_gm.camera_rig.snap_to_target()
	await _wait(0.8)
	await _shot(prefix + "10_zone_overview")


## 搶果凍的固定場面截圖：開場、體型並排、吃、噴、王冠倒數、貼牆、結算。規則（吃、王冠、自然長）只在需要的那幾張打開。
func _jelly_shots() -> void:
	assert(_cfg.jelly_mode, "--jellyshot 要配 --mode=jelly")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR + "jelly/"))
	_set_ai_enabled(false)
	_set_match_clock_enabled(false)
	var system := _gm.jelly
	await _wait(0.6)
	await _shot("jelly/01_start")

	system.set_process(false)
	await _jelly_line_up([0, 15, 30, 45], 0.0)
	await _shot("jelly/02_sizes")

	# 地上的果凍：五種顏色 × 1、2、4、8 顆。
	_park_enemies()
	_player.jelly = 0
	_place(_player, Vector3(0, 0, 2.6))
	var colors: Array[Color] = [FlatPalette.JELLY]
	for character in _gm.characters:
		colors.append(character.body_color)
	for row in 4:
		for column in colors.size():
			var at := Vector3((column - 2) * 1.5, 0, -2.6 + row * 1.2)
			system._add_bit([1, 2, 4, 8][row], colors[column], at, at, 0.0)
	_gm.camera_rig.snap_to_target()
	await _wait(0.8)
	await _shot("jelly/03_bits")

	# 吃：走進一堆果凍裡，拍吸進去的途中。
	_place(_player, Vector3(0, 0, -0.8))
	_gm.camera_rig.snap_to_target()
	await _frames(2)
	system.set_process(true)
	await _wait(0.07)
	await _shot("jelly/04_eating")

	# 被打噴出來：打中（還在飛、落地後）、打死。
	await _jelly_clear()
	await _jelly_hit(26, "05_spill", false)
	await _jelly_clear()
	await _jelly_hit(26, "06_death", true)

	# 王冠：自己戴、電腦戴。
	await _jelly_clear()
	await _jelly_line_up([33, 12, 21, 4], 1.0)
	_player.health.take_damage(30)
	await _wait(_cfg.jelly_crown_hold * 0.4)
	_check(system.crown_holder == _player, "搶果凍：湊滿的玩家戴王冠")
	await _shot("jelly/07_crown_player")
	# 戴著王冠走到上緣：倒數那行壓到自己，要淡掉。
	var crown_spot := _player.global_position
	_place(_player, Vector3(0, 0, -(_cfg.arena_half_size - _cfg.body_radius)))
	_gm.camera_rig.snap_to_target()
	await _wait(0.3)
	var crown_label := _hud_label("CrownLabel")
	_check(
		crown_label.is_visible_in_tree() and absf(_shown_alpha(crown_label) - 0.25) < 0.02,
		"搶果凍：戴王冠站在上緣，倒數那行淡掉（%.2f）" % _shown_alpha(crown_label),
	)
	await _shot("jelly/07b_crown_top_edge")
	_place(_player, crown_spot)
	_gm.camera_rig.snap_to_target()
	_player.jelly = 9
	_dummy.jelly = 34
	await _wait(_cfg.jelly_crown_hold * 0.4)
	_check(system.crown_holder == _dummy, "搶果凍：玩家掉到目標以下，王冠換給湊滿的電腦")
	await _shot("jelly/08_crown_ai")

	await _jelly_books()

	# 最大隻貼牆：上、左、右下。
	_dummy.jelly = 0
	system.set_process(false)
	var limit := _cfg.arena_half_size - _cfg.body_radius
	for character in _gm.characters:
		character.jelly = 45
	var spots: Array[Vector3] = [Vector3(-limit, 0, -limit), Vector3(-limit + 4.0, 0, -limit), Vector3(-limit, 0, -limit + 4.0), Vector3(limit, 0, limit)]
	for i in _gm.characters.size():
		_place(_gm.characters[i], spots[i])
	_gm.camera_rig.snap_to_target()
	await _wait(1.0)
	await _shot("jelly/09_wall_top_left")
	_place(_player, Vector3(limit, 0, limit - 4.0))
	_place(_dummy, Vector3(limit - 4.0, 0, limit))
	_gm.camera_rig.snap_to_target()
	await _wait(1.0)
	await _shot("jelly/10_wall_bottom_right")

	# 結算：戴王冠撐完的人贏，顆數比他多的人也排在他後面。
	var amounts: Array[int] = [31, 34, 12, 0]
	for i in _gm.characters.size():
		_gm.characters[i].jelly = amounts[i]
		_gm.characters[i].kills = [4, 6, 2, 1][i]
		_gm.characters[i].deaths = 5
	await _frames(3)
	await _shot("jelly/11_many_deaths_hud")
	_gm.match_manager.win_by_crown(_player)
	await _real_wait(3.0)
	await _shot("jelly/12_result")


## 四個人排成一排，各給幾顆；z 是排在哪一列。等身體長到那麼大。
func _jelly_line_up(amounts: Array[int], z: float) -> void:
	for i in _gm.characters.size():
		_ready_fighter(_gm.characters[i], Vector3(-4.8 + 3.2 * i, 0, z))
		_gm.characters[i].facing = Vector3.BACK
		_gm.characters[i].jelly = amounts[i]
	_gm.camera_rig.snap_to_target()
	await _wait(0.8)


## 玩家打中身上有 amount 顆的假人，拍噴出來的瞬間與落地後。
func _jelly_hit(amount: int, shot_name: String, lethal: bool) -> void:
	_ready_fighter(_player, Vector3(-3.0, 0, 0))
	_ready_fighter(_dummy, Vector3(0, 0, 0.3))
	_player.jelly = 6
	_dummy.jelly = amount
	if lethal:
		_dummy.health.take_damage(_dummy.health.hp - 1)
	_gm.camera_rig.snap_to_target()
	await _wait(0.7)
	_cast(_player, Vector3(-0.6, 0, 0.3))
	await _until(func() -> bool: return _dummy.jelly < amount, 3.0)
	await _wait(_cfg.jelly_spill_time * 0.45)
	await _shot("jelly/%s_a_flying" % shot_name)
	await _wait(_cfg.jelly_spill_time * 0.55 + 0.04)
	await _shot("jelly/%s_b_landing" % shot_name)
	await _wait(0.6)
	await _shot("jelly/%s_c_after" % shot_name)
	await _settle()


## 搶果凍的技能書：照搶果凍的節奏自己會出、走過去撿得到、HUD 看得到、電腦會去撿、死掉清空。
func _jelly_books() -> void:
	await _jelly_clear()
	_gm.jelly.set_process(false)
	var spawner := _gm.book_spawner
	_check(
		_cfg.books_enabled() and is_equal_approx(_cfg.book_spawn_interval, _cfg.jelly_book_interval)
		and _cfg.book_max_on_field == _cfg.jelly_book_max,
		"搶果凍：會出技能書，用的是搶果凍的節奏",
	)
	_ready_fighter(_player, Vector3(-3, 0, 2))
	_gm.camera_rig.snap_to_target()
	spawner._spawn_left = 0.0
	spawner.process_mode = Node.PROCESS_MODE_INHERIT
	_gm.match_manager.process_mode = Node.PROCESS_MODE_INHERIT
	await _frames(3)
	_check(get_tree().get_nodes_in_group(BookPickup.GROUP).size() == 1, "搶果凍：時間到地上自己出一本技能書")
	_set_match_clock_enabled(false)
	await _clear_pickups()

	var shock := SkillBook.Type.SHOCK
	spawner.spawn_at(shock, Vector3(0, 0, 2))
	spawner.spawn_at(SkillBook.Type.INSTANT, Vector3(2.5, 0, 0))
	spawner.spawn_at(SkillBook.Type.LETHAL, Vector3(-2.5, 0, -1.5))
	await _wait(0.5)
	await _shot("jelly/13_books")
	_key(KEY_D, true)
	await _until(func() -> bool: return _player.inventory.has_book(shock), 2.0)
	_key(KEY_D, false)
	await _wait(0.3)
	_check(_player.inventory.has_book(shock) and _hud_book_names().size() == 1, "搶果凍：走過去撿到技能書，HUD 看得到")
	await _shot("jelly/14_book_picked")
	await _clear_pickups()

	# 電腦：附近沒有果凍，只有一本技能書，要自己走過去撿。
	_ready_fighter(_dummy, Vector3(2, 0, -2))
	_place(_player, Vector3(-7, 0, 7))
	spawner.spawn_at(shock, Vector3(5, 0, -2))
	_set_ai_enabled_for(_dummy, true)
	await _until(func() -> bool: return _dummy.inventory.has_book(shock), 6.0)
	_set_ai_enabled_for(_dummy, false)
	_check(_dummy.inventory.has_book(shock), "搶果凍：電腦會走去撿技能書")

	_player.invuln_left = 0.0
	_player.receive_hit(_dummy, _cfg.max_hp, Vector3.LEFT)
	_check(not _player.is_alive() and _player.inventory.list().is_empty(), "搶果凍：死掉技能書清空")
	await _until(func() -> bool: return _player.is_alive(), _cfg.respawn_delay + 2.0)
	await _clear_pickups()
	await _jelly_clear()


## 地上的果凍全部清掉，大家身上歸零、電腦站到角落。
func _jelly_clear() -> void:
	for node in get_tree().get_nodes_in_group(JellyBit.GROUP):
		node.queue_free()
	for character in _gm.characters:
		character.jelly = 0
	_park_enemies()
	await _frames(2)


## 戰鬥表現力的固定鏡頭：同一個擺位，截蓄勢、起跳、空中、命中、擊殺停頓、擊殺爆開六張。
## 改前改後各跑一次（--showcase），拿來拼對照圖。
func _showcase_combat(prefix: String) -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-2.4, 0, 0.2))
	_ready_fighter(_dummy, Vector3(0.0, 0, 0.5))
	_gm.camera_rig.snap_to_target()
	await _wait(0.4)
	_cast(_player, Vector3(-0.8, 0, 0.5))
	await _wait(_cfg.slash_windup_time * 0.6)
	await _shot(prefix + "1_windup")
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.AIRBORNE, 1.0)
	await _wait(0.05)
	await _shot(prefix + "2_takeoff")
	await _until(func() -> bool: return _player.slash.air_progress() > 0.5, 1.0)
	await _shot(prefix + "3_airborne")
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	await _frames(1)
	await _shot(prefix + "4_hit")
	await _settle()
	_ready_fighter(_player, Vector3(-2.4, 0, 0.2))
	_place(_dummy, Vector3(0.0, 0, 0.5))
	_gm.camera_rig.snap_to_target()
	await _wait(0.4)
	_cast(_player, Vector3(-0.8, 0, 0.5))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	await _frames(1)
	await _shot(prefix + "5_kill")
	await _until(func() -> bool: return not _dummy.hit_stop.is_active(), 1.0)
	await _frames(3)
	await _shot(prefix + "6_kill_burst")
	await _until(func() -> bool: return _dummy.is_alive(), _cfg.respawn_delay + 2.0)
	await _settle()


func _test_keyboard_move() -> void:
	_park_enemies()
	_place(_player, Vector3(0, 0, 3))
	await _frames(3)
	var start := _player.global_position
	_key(KEY_D, true)
	await _wait(0.5)
	await _shot("01_keyboard_move")
	_key(KEY_D, false)
	await _wait(0.2)
	_check(_player.global_position.x - start.x > 2.0, "WASD 可以移動（往右走了 %.1f 公尺）" % (_player.global_position.x - start.x))
	_check(absf(_player.global_position.z - start.z) < 0.1, "只按 D 不會前後偏移")
	_key(KEY_W, true)
	await _wait(0.4)
	_key(KEY_W, false)
	_check(_player.global_position.z < start.z - 1.5, "按 W 往畫面上方（世界 -Z）走")

	# 撞牆：一直往右走不會走出場地。
	_place(_player, Vector3(_cfg.arena_half_size - 1.5, 0, 0))
	_key(KEY_D, true)
	await _wait(0.6)
	_key(KEY_D, false)
	_check(_player.global_position.x <= _cfg.arena_half_size - _cfg.body_radius + 0.01, "走到邊界會被擋住")


func _test_mouse_slash() -> void:
	_park_enemies()
	_place(_player, Vector3(-4, 0, 1))
	_player.slash.reset()
	await _frames(3)
	var target := Vector3(0, 0, -1)
	_mouse_button(true, _screen_of(target))
	await _hold_mouse(target, 4)
	_check(_player.slash.is_aiming, "按住右鍵進入瞄準")
	_check(_player.slash.aim_target.distance_to(target) < 0.25, "落點跟著滑鼠位置（誤差 %.2f）" % _player.slash.aim_target.distance_to(target))
	await _shot("02_aiming")

	# 射程限制：瞄很遠，落點被拉回最遠射程。
	await _hold_mouse(Vector3(10, 0, 1), 3)
	var reach := _player.flat_distance_to(_player.slash.aim_target)
	_check(absf(reach - _cfg.slash_max_range) < 0.05, "超過射程時落點限制在 %.1f 公尺" % reach)

	# 場地限制：站在邊邊往外瞄，落點不會出界。
	_place(_player, Vector3(-_cfg.arena_half_size + 2.0, 0, 1))
	await _hold_mouse(Vector3(-_cfg.arena_half_size - 3.0, 0, 1), 3)
	_check(_player.slash.aim_target.x >= -_cfg.arena_half_size + _cfg.body_radius - 0.01, "不能指定場地外的落點")

	_place(_player, Vector3(-4, 0, 1))
	var move_start := _player.global_position
	_key(KEY_S, true)
	var hold_until := _game_clock + 0.3
	while _game_clock < hold_until:
		await _hold_mouse(target, 1)
	_check(_player.global_position.z > move_start.z + 0.8 and _player.slash.is_aiming, "可以一邊移動一邊瞄準")
	_key(KEY_S, false)

	_mouse_button(false, _screen_of(target))
	await _frames(3)
	_check(_player.state == SlimeCharacter.State.WINDUP, "放開右鍵開始蓄勢")
	await _shot("03_windup")
	var locked := _player.slash.cast_target
	_mouse_move(_screen_of(Vector3(5, 0, 5)))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.AIRBORNE, 1.0)
	await _wait(0.22)
	_check(_player.visual_height > 1.0, "有跳起來（高度 %.1f）" % _player.visual_height)
	_check(_player.slash.cast_target == locked, "施放後落點鎖定，滑鼠再動也不會改")
	await _shot("04_airborne")
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	await _shot("05_landing")
	_check(_player.global_position.distance_to(locked) < 0.05, "落在鎖定的落點上")
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 1.0)
	_check(_player.state == SlimeCharacter.State.FREE, "落地硬直結束後恢復自由")


func _test_cooldown() -> void:
	# 接在上一項後面：剛放過一次跳斬。
	_check(_player.slash.cooldown_left > _cfg.slash_cooldown - 1.5, "施放後進入冷卻（剩 %.2f 秒）" % _player.slash.cooldown_left)
	var before := _player.global_position
	_mouse_button(true, _screen_of(before + Vector3(3, 0, 0)))
	await _frames(3)
	_mouse_button(false, _screen_of(before + Vector3(3, 0, 0)))
	await _frames(5)
	_check(_player.state == SlimeCharacter.State.FREE, "冷卻中放開不會施放")
	await _shot("06_cooldown_ui")

	_player.slash.reset()
	await _frames(2)
	var target := before + Vector3(2, 0, 0)
	_mouse_button(true, _screen_of(target))
	await _frames(3)
	_mouse_button(false, _screen_of(target))
	await _frames(2)
	var cast_at := _game_clock
	await _until(func() -> bool: return _player.slash.is_ready(), 8.0)
	var elapsed := _game_clock - cast_at
	_check(absf(elapsed - _cfg.slash_cooldown) < 0.15, "冷卻時間實測 %.2f 秒（設定 %.1f）" % [elapsed, _cfg.slash_cooldown])


func _test_two_hits_kill() -> void:
	_park_enemies()
	# 第一下打完剩半血，受傷倍率讓他飛 1.5 倍遠（約 10.5 公尺），所以起點放左邊一點，飛完不會撞到牆。
	_place(_player, Vector3(-6, 0, 0))
	_place(_dummy, Vector3(-2.5, 0, 0))
	_player.slash.reset()
	_player.kills = 0
	await _frames(3)

	# 第一下：落點在假人左邊一點，預期把他往右打飛。
	await _mouse_cast(Vector3(-3.4, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	_check(_dummy.health.hp == _cfg.max_hp - _cfg.slash_damage, "第一下命中：血量剩 %d" % _dummy.health.hp)
	_check(_dummy.hit_stop.is_active() and _player.hit_stop.is_active(), "命中時攻擊者與被打的人都定格（Hit Stop）")
	_check(is_equal_approx(Engine.time_scale, 1.0), "一般命中不動到全域時間")
	await _frames(1)
	var shaken := _gm.camera_rig.camera
	_check(
		_gm.camera_rig._trauma > 0.3
		and Vector2(shaken.h_offset, shaken.v_offset).length() + absf(shaken.rotation.z) > 0.001,
		"命中時畫面震動（震動量 %.2f）" % _gm.camera_rig._trauma,
	)
	await _shot("07_hit_stop")
	var hit_from := _dummy.global_position
	_check(
		_dummy.visual.wobble_tilt().length() < 0.001,
		"果凍晃：停頓期間還沒開始晃（晚一拍）",
	)
	await _until(func() -> bool: return not _dummy.hit_stop.is_active(), 1.0)
	var trail_before := _count_vfx(_gm.feedback)
	await _wait(0.06)
	var tilt := _dummy.visual.wobble_tilt()
	_check(tilt.x > 0.05, "果凍晃：停頓結束後往擊飛方向（右邊）歪（%.2f, %.2f）" % [tilt.x, tilt.y])
	await _wait(0.14)
	_check(_dummy.state == SlimeCharacter.State.KNOCKBACK, "停頓結束後進入擊飛")
	_check(
		_count_vfx(_gm.feedback) - trail_before >= 2,
		"擊飛煙尾：飛的路上冒煙（%d 團）" % (_count_vfx(_gm.feedback) - trail_before),
	)
	var tint := _dummy.visual.hurt_tint()
	_check(
		tint > 0.1 and _player.visual.hurt_tint() == 0.0,
		"殘血變紅：剩一半血的人變紅（%.2f），滿血的人不紅" % tint,
	)
	await _shot("08_knockback")
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.FREE, 2.0)
	var pushed := _dummy.global_position.x - hit_from.x
	_check(pushed > _cfg.knockback_distance * 0.8, "被往外擊飛 %.1f 公尺" % pushed)
	_check(absf(_dummy.global_position.z - hit_from.z) < 0.3, "擊飛方向往場地邊緣")
	await _wait(0.4)
	_check(
		_dummy.visual.wobble_tilt().length() < 0.03,
		"果凍晃：晃完回正（剩 %.3f）" % _dummy.visual.wobble_tilt().length(),
	)

	# 命中火花：主火花往擊飛方向偏，後面補一團小的；擊殺另外在反方向補一團大的。
	var sparks_before := _count_vfx(_gm.feedback)
	_gm.feedback._on_character_hit(_dummy, _player, 0, false)
	var hit_sparks := _new_vfx(_gm.feedback, sparks_before)
	_gm.feedback._on_character_hit(_dummy, _player, 0, true)
	var kill_sparks := _new_vfx(_gm.feedback, sparks_before + hit_sparks.size())
	var sparks_ok := hit_sparks.size() == 2 and kill_sparks.size() == 3
	if sparks_ok:
		# 玩家在假人左邊，擊飛往右：補的那團比主火花更右；擊殺的反方向那團在假人左邊。
		sparks_ok = (
			hit_sparks[0].global_position.x > hit_sparks[1].global_position.x
			and kill_sparks[2].global_position.x < _dummy.global_position.x
		)
	_check(
		sparks_ok,
		"命中火花沿擊飛方向排（命中 %d 團、擊殺 %d 團）" % [hit_sparks.size(), kill_sparks.size()],
	)
	_gm.feedback.kill_streak = 0

	# 第二下：打死。假人飛得比跳斬射程遠，玩家先走到他左邊。
	_place(_player, _dummy.global_position - Vector3(3, 0, 0))
	_player.slash.reset()
	await _frames(2)
	await _mouse_cast(_dummy.global_position - Vector3(0.8, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	_check(not _dummy.is_alive(), "第二下命中：敵人死亡")
	_check(_player.kills == 1, "擊殺數 +1")
	var zoom := _gm.camera_rig.zoom_factor()
	_check(zoom > 1.05, "玩家擊殺：鏡頭拉近（%.2f 倍）" % zoom)
	await _shot("09_kill_freeze")
	await _frames(2)
	_check(Engine.time_scale < 1.0, "擊殺觸發慢動作（time_scale %.2f）" % Engine.time_scale)
	_check(_gm.feedback.kill_streak == 1, "玩家擊殺：連殺數 1")
	var next_pitch := _gm.feedback._kill_pitch(_player, 1)
	_check(
		absf(next_pitch - pow(2.0, 1.0 / 12.0)) < 0.001 and _gm.feedback.kill_streak == 2,
		"連殺第二隻：擊殺音效升一個半音（音高 %.3f）" % next_pitch,
	)
	_gm.feedback.kill_streak = 0
	await _until(func() -> bool: return not _dummy.hit_stop.is_active(), 1.0)
	await _frames(4)
	_check(not _dummy.visual.foot_ring().is_visible_in_tree(), "敵人死掉（身體爆開）：腳下沒有圈")
	await _shot("10_kill_burst")
	await _until(func() -> bool: return is_equal_approx(Engine.time_scale, 1.0), 2.0)
	_check(is_equal_approx(Engine.time_scale, 1.0), "慢動作結束後時間恢復")
	await _wait(0.3)
	_check(
		absf(_gm.camera_rig.zoom_factor() - 1.0) < 0.001,
		"鏡頭拉近之後退回（%.3f 倍）" % _gm.camera_rig.zoom_factor(),
	)

	await _until(func() -> bool: return _dummy.is_alive(), _cfg.respawn_delay + 2.0)
	_check(_dummy.is_alive() and _dummy.health.hp == _cfg.max_hp, "敵人死後復活、血量回滿")
	_check(
		_dummy.is_invulnerable() and _dummy.visual.foot_ring() != null and not _dummy.visual.foot_ring().is_visible_in_tree(),
		"敵人復活（無敵中）：腳下的圈節點還在，但不顯示（敵人不畫腳下圈）",
	)
	await _wait(0.2)
	await _shot("11_enemy_respawned")


## 戰鬥表現力（只改畫面聲音）：起跳蹬地圈、滯空拖尾與殘影、命中閃白與身後亮圈、命中與落空的落地圈分得出來、
## 擊飛拖尾、玩家參與的擊殺閃畫面與紅圈；旁觀的擊殺不閃畫面、縮小；躲在草裡看不到的人不出起跳特效、拖尾、命中火花。
func _test_combat_juice() -> void:
	_park_enemies()
	await _settle()
	var feedback := _gm.feedback
	# 這項會讓玩家與假人各多一殺，跑完還原，後面的測試照原本的擊殺數算。
	var saved_kills := {}
	for character in _gm.characters:
		saved_kills[character] = character.kills
	var player_at := Vector3(-2.4, 0, 0.2)
	var dummy_at := Vector3(0.0, 0, 0.5)
	var strike_at := Vector3(-0.8, 0, 0.5)
	_ready_fighter(_player, player_at)
	_ready_fighter(_dummy, dummy_at)
	_gm.camera_rig.snap_to_target()
	await _wait(0.3)

	# 起跳：腳下蹬出一圈奶油白。
	var snapshot := _impact_rings()
	_cast(_player, strike_at)
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.AIRBORNE, 1.0)
	await _frames(2)
	var takeoff := _new_rings(snapshot)
	_check(
		takeoff.size() == 1 and takeoff[0].spec.color == FlatPalette.CREAM
		and takeoff[0].spec.facing == ImpactRing.Facing.GROUND,
		"起跳：腳下蹬出一圈奶油白（%d 圈）" % takeoff.size(),
	)
	await _shot("70_juice_takeoff")

	# 空中：身後拉一條光帶、留殘影。
	await _until(func() -> bool: return _player.slash.air_progress() > 0.45, 1.0)
	var trail := feedback.trail_of(_player)
	_check(
		trail != null and trail.is_active() and trail.point_count() >= 3 and trail.visible_ghosts() >= 2,
		"空中：跳斬拖尾（光帶 %d 點、殘影 %d 個）" % [
			trail.point_count() if trail != null else 0, trail.visible_ghosts() if trail != null else 0
		],
	)
	await _shot("71_juice_air_trail")

	# 命中：閃白、身後亮圈、粗的琥珀衝擊圈。
	snapshot = _impact_rings()
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	await _frames(1)
	_check(
		_dummy.hit_stop.is_active() and _dummy.visual.flash_amount() >= 0.99,
		"命中：被打的人閃白，停頓中保持全亮（%.2f）" % _dummy.visual.flash_amount(),
	)
	var hit_rings := _new_rings(snapshot)
	var halo := hit_rings.filter(func(ring: ImpactRing) -> bool: return ring.spec.facing == ImpactRing.Facing.CAMERA)
	var hit_reach := _widest_ground_ring(hit_rings)
	_check(
		halo.size() == 1 and hit_reach >= _player.slash.cast_radius() * _cfg.land_hit_ring_scale - 0.01,
		"命中：被打的人身後亮一圈，地上琥珀衝擊圈擴到 %.1f 公尺" % hit_reach,
	)
	await _shot("72_juice_hit_flash")

	# 擊飛：拖尾與殘影。
	await _until(func() -> bool: return not _dummy.hit_stop.is_active(), 1.0)
	await _wait(0.08)
	var knock_trail := feedback.trail_of(_dummy)
	_check(
		_dummy.state == SlimeCharacter.State.KNOCKBACK and knock_trail.is_active()
		and knock_trail.point_count() >= 2 and knock_trail.visible_ghosts() >= 1,
		"擊飛：拖尾（光帶 %d 點、殘影 %d 個）" % [knock_trail.point_count(), knock_trail.visible_ghosts()],
	)
	await _shot("73_juice_knockback_trail")
	await _settle()

	# 落空：只有一圈細的奶油白，比命中的小。
	_ready_fighter(_player, player_at)
	await _frames(2)
	var miss_at := player_at + Vector3(0, 0, -2.5)
	snapshot = _impact_rings()
	_cast(_player, miss_at)
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	await _frames(1)
	var miss_rings := _new_rings(snapshot).filter(
		func(ring: ImpactRing) -> bool: return ring.spec.radius_to > _cfg.takeoff_ring_radius + 0.01
	)
	var miss_reach := _widest_ground_ring(miss_rings)
	_check(
		miss_rings.size() == 1 and miss_rings[0].spec.color == FlatPalette.CREAM and miss_reach < hit_reach,
		"落空：只有一圈細的奶油白（%.1f 公尺，命中是 %.1f）" % [miss_reach, hit_reach],
	)
	await _shot("74_juice_miss")
	await _settle()

	# 玩家擊殺：畫面閃一下、地上一圈紅。
	_ready_fighter(_player, player_at)
	_place(_dummy, dummy_at)
	_dummy.health.hp = _cfg.max_hp - _cfg.slash_damage
	_gm.camera_rig.snap_to_target()
	await _wait(0.3)
	snapshot = _impact_rings()
	_cast(_player, strike_at)
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	await _frames(1)
	var flash_amounts := feedback.screen_flash.amounts()
	var kill_rings := _new_rings(snapshot).filter(
		func(ring: ImpactRing) -> bool: return ring.spec.color == FlatPalette.FX_RED and ring.spec.facing == ImpactRing.Facing.GROUND
	)
	var kill_reach := _widest_ground_ring(kill_rings)
	_check(
		not _dummy.is_alive() and feedback.screen_flash.is_active() and flash_amounts.x + flash_amounts.y > 0.1,
		"玩家擊殺：畫面閃一下（反相 %.2f、閃光 %.2f）" % [flash_amounts.x, flash_amounts.y],
	)
	_check(
		kill_rings.size() == 1 and absf(kill_reach - _player.slash.cast_radius() * _cfg.kill_ring_scale) < 0.01,
		"玩家擊殺：地上一圈紅擴到 %.1f 公尺" % kill_reach,
	)
	await _shot("75_juice_kill_flash")
	await _until(func() -> bool: return not _dummy.hit_stop.is_active(), 1.0)
	await _frames(3)
	await _shot("76_juice_kill_burst")
	await _until(func() -> bool: return not feedback.screen_flash.is_active(), 1.0)
	_check(not feedback.screen_flash.is_active(), "擊殺閃畫面很快就收掉")
	await _until(func() -> bool: return _dummy.is_alive(), _cfg.respawn_delay + 2.0)
	await _settle()

	# 旁觀的擊殺（AI 打 AI，玩家沒參與）：不閃畫面，紅圈縮小。
	var bystander := _gm.characters[2]
	_ready_fighter(_dummy, player_at)
	_ready_fighter(bystander, dummy_at)
	bystander.health.hp = _cfg.max_hp - _cfg.slash_damage
	_place(_player, Vector3(3.5, 0, 4.5))
	await _frames(3)
	snapshot = _impact_rings()
	_cast(_dummy, strike_at)
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.RECOVERY, 2.0)
	await _frames(1)
	var side_rings := _new_rings(snapshot).filter(
		func(ring: ImpactRing) -> bool: return ring.spec.color == FlatPalette.FX_RED and ring.spec.facing == ImpactRing.Facing.GROUND
	)
	var side_reach := _widest_ground_ring(side_rings)
	_check(
		not bystander.is_alive() and not feedback.screen_flash.is_active()
		and side_rings.size() == 1 and side_reach < kill_reach - 0.5,
		"旁觀的擊殺：不閃畫面，紅圈縮小（%.1f 公尺，玩家擊殺 %.1f）" % [side_reach, kill_reach],
	)
	await _until(func() -> bool: return bystander.is_alive(), _cfg.respawn_delay + 2.0)
	await _settle()

	# 躲在草裡、玩家看不到的人：起跳特效、命中火花與亮圈、拖尾殘影都不畫。
	var stealth := _gm.stealth
	var patch := _gm.arena.get_grass_patches()[0]
	await _until(patch.conceals, _cfg.grass_regrow_time + 2.0)
	var inside := patch.global_position
	_ready_fighter(_dummy, inside)
	_ready_fighter(bystander, player_at)
	_place(_player, Vector3(3.5, 0, 4.5))
	await _frames(3)
	_check(
		stealth.is_concealed(_dummy) and not stealth.can_see(_player, _dummy),
		"（前置）假人躲在草叢裡，玩家看不到",
	)
	var vfx_before := _count_vfx(feedback)
	snapshot = _impact_rings()
	feedback._on_slash_jumped(_dummy)
	_check(
		_count_vfx(feedback) == vfx_before and _new_rings(snapshot).is_empty(),
		"躲在草裡看不到的人：起跳不出塵土、不出蹬地圈",
	)
	feedback._on_character_hit(_dummy, _player, 0, false)
	_check(
		_count_vfx(feedback) == vfx_before and _new_rings(snapshot).is_empty(),
		"躲在草裡看不到的人：命中火花與身後亮圈都不畫",
	)
	_dummy.visual.flash()
	_check(not _dummy.visual.is_visible_in_tree(), "躲在草裡看不到的人：閃白在藏起來的外觀上，看不到")
	var hidden_trail := feedback.trail_of(_dummy)
	var shown_trail := feedback.trail_of(bystander)
	for character: SlimeCharacter in [_dummy, bystander]:
		character.process_mode = Node.PROCESS_MODE_DISABLED
		character.state = SlimeCharacter.State.KNOCKBACK
		character.velocity = Vector3(12, 0, 0)
	await _frames(4)
	_check(
		not hidden_trail.is_active() and hidden_trail.point_count() == 0 and hidden_trail.visible_ghosts() == 0
		and shown_trail.is_active() and shown_trail.visible_ghosts() >= 1,
		"躲在草裡看不到的人：擊飛拖尾、殘影都不畫（看得到的人照畫：殘影 %d 個）" % shown_trail.visible_ghosts(),
	)
	for character: SlimeCharacter in [_dummy, bystander]:
		character.state = SlimeCharacter.State.FREE
		character.velocity = Vector3.ZERO
		character.process_mode = Node.PROCESS_MODE_INHERIT
	feedback.kill_streak = 0
	for character in _gm.characters:
		character.kills = saved_kills[character]
	await _frames(3)
	await _settle()


## 打擊感的地上／身後圈（ImpactRing），照加入順序。
func _impact_rings() -> Array[ImpactRing]:
	var found: Array[ImpactRing] = []
	for child in _gm.feedback.get_children():
		if child is ImpactRing and not child.is_queued_for_deletion():
			found.append(child)
	return found


## snapshot 之後新出現的圈。
func _new_rings(snapshot: Array[ImpactRing]) -> Array[ImpactRing]:
	var found: Array[ImpactRing] = []
	for ring in _impact_rings():
		if not snapshot.has(ring):
			found.append(ring)
	return found


## 這些圈裡，貼地的最後會擴到多大（公尺）。
func _widest_ground_ring(rings: Array) -> float:
	var widest := 0.0
	for ring: ImpactRing in rings:
		if ring.spec.facing == ImpactRing.Facing.GROUND:
			widest = maxf(widest, ring.spec.radius_to)
	return widest


## 好幾隻跳同一點：先落地的人把還在空中的人一起打下來（原地跳躲不掉）；同一刻落地的互相都打到。
func _test_crowded_landing() -> void:
	_park_enemies()
	await _settle()
	var first := _gm.characters[2]
	var second := _gm.characters[3]
	var spot := Vector3(0, 0, -3)
	_ready_fighter(_player, Vector3(0, 0, 4))

	# first 跳到 spot；second 站在 spot 看到要被砸，晚一拍原地起跳：first 落地那一刻 second 還在空中。
	_ready_fighter(first, spot + Vector3(-3, 0, 0))
	_ready_fighter(second, spot)
	_gm.camera_rig.snap_to_target()
	_cast(first, spot)
	# 晚一拍＝second 蓄力完起跳時 first 已經在往下砸（還在頂端停頓就會算空中互撞）：
	# 剩下的滯空時間 < 蓄力時間＋八成的下砸時間。照設定值算，跳躍時間調整後不用改。
	await _until(func() -> bool:
		var late_jump_window := _cfg.slash_windup_time + first.slash._air_time * (1.0 - _cfg.slash_hang_end_ratio) * 0.8
		return first.state == SlimeCharacter.State.AIRBORNE and first.slash._air_time * (1.0 - first.slash.air_progress()) < late_jump_window, 2.0)
	_cast(second, spot)
	await _until(func() -> bool: return second.state == SlimeCharacter.State.AIRBORNE, 1.0)
	var second_jumped := second.state == SlimeCharacter.State.AIRBORNE
	await _until(func() -> bool: return second.health.hp < _cfg.max_hp, 2.0)
	_check(
		second_jumped and second.health.hp == _cfg.max_hp - _cfg.slash_damage
		and second.state != SlimeCharacter.State.AIRBORNE and second.state != SlimeCharacter.State.RECOVERY,
		"原地跳躲不掉：空中被先落地的人打下來，那一跳作廢（血量 %d）" % second.health.hp,
	)
	await _settle()
	_check(first.health.hp == _cfg.max_hp, "原地跳的人沒有反打到攻擊者（血量 %d）" % first.health.hp)

	# 兩隻從兩邊等距跳到同一點，同一刻落地：互相都打到。
	_ready_fighter(first, spot + Vector3(-3, 0, 0))
	_ready_fighter(second, spot + Vector3(3, 0, 0))
	_cast(first, spot)
	_cast(second, spot)
	await _until(func() -> bool: return first.health.hp < _cfg.max_hp or second.health.hp < _cfg.max_hp, 2.0)
	await _frames(2)
	_check(
		first.health.hp == _cfg.max_hp - _cfg.slash_damage and second.health.hp == _cfg.max_hp - _cfg.slash_damage,
		"同一刻落地的兩隻互相都打到（%d、%d）" % [first.health.hp, second.health.hp],
	)
	await _settle()
	_ready_fighter(first, spot + Vector3(-3, 0, 0))
	_ready_fighter(second, spot + Vector3(3, 0, 0))
	_park_enemies()
	await _settle()


## 空中互撞：兩隻都還在上升或頂端停頓時撞到。一樣大 → 都不扣血、都彈回起跳點、冷卻照扣；
## 一大一小（變大道具）→ 大的照飛照砸，小的被彈飛、不扣血。
## （往下砸的那段不算互撞：原地晚一拍跳、同一刻落地互相打到，上一項已經測過。）
func _test_air_clash() -> void:
	_park_enemies()
	await _settle()
	var first := _gm.characters[2]
	var second := _gm.characters[3]
	# 玩家站近一點，鏡頭才拍得到互撞；離大的落點 4.3 公尺，砸不到。
	_ready_fighter(_player, Vector3(0, 0, 2.5))
	GameEvents.air_clashed.connect(_count_air_clash)

	# 一樣大：兩隻對跳（互換位置），在半空中相遇。
	var first_start := Vector3(-3.5, 0, -2)
	var second_start := Vector3(3.5, 0, -2)
	_ready_fighter(first, first_start)
	_ready_fighter(second, second_start)
	_gm.camera_rig.snap_to_target()
	await _frames(2)
	_air_clashes = 0
	_cast(first, second_start)
	_cast(second, first_start)
	await _until(func() -> bool: return _air_clashes > 0, 2.0)
	var clash_frame_ok := first.state == SlimeCharacter.State.KNOCKBACK and second.state == SlimeCharacter.State.KNOCKBACK
	await _wait(0.1)
	await _shot("03b_air_clash")
	await _settle()
	_check(_air_clashes == 1 and clash_frame_ok, "空中互撞：對跳的兩隻在半空撞到，兩隻都被彈開（互撞 %d 次）" % _air_clashes)
	_check(
		first.health.hp == _cfg.max_hp and second.health.hp == _cfg.max_hp,
		"空中互撞：一樣大，兩隻都不扣血（%d、%d）" % [first.health.hp, second.health.hp],
	)
	var first_off := first.flat_distance_to(first_start)
	var second_off := second.flat_distance_to(second_start)
	_check(
		first_off < 0.3 and second_off < 0.3,
		"空中互撞：兩隻都彈回自己的起跳點（差 %.2f、%.2f 公尺）" % [first_off, second_off],
	)
	_check(
		first.slash.cooldown_left > 0.0 and second.slash.cooldown_left > 0.0
		and not first.slash.is_ready() and not second.slash.is_ready(),
		"空中互撞：這一下算用掉，冷卻照扣",
	)

	# 一大一小：十字交叉對跳，在路口上空撞到。大的照飛照砸到自己的落點，小的被彈飛、不扣血。
	var big_start := Vector3(-3.5, 0, 0)
	var big_target := Vector3(3.5, 0, 0)
	var small_start := Vector3(0, 0, -3.5)
	_ready_fighter(first, big_start)
	_ready_fighter(second, small_start)
	first.items.give(PowerItem.Type.GROW)
	first.items.use()
	await _wait(0.4)
	_air_clashes = 0
	_cast(first, big_target)
	_cast(second, Vector3(0, 0, 3.5))
	await _until(func() -> bool: return _air_clashes > 0, 2.0)
	var big_still_flying := first.state == SlimeCharacter.State.AIRBORNE
	var small_flung := second.state == SlimeCharacter.State.KNOCKBACK
	var small_at_clash := second.global_position
	await _until(func() -> bool: return first.state == SlimeCharacter.State.RECOVERY, 2.0)
	await _shot("03c_air_clash_big")
	_check(
		_air_clashes == 1 and big_still_flying and first.flat_distance_to(big_target) < 0.05,
		"空中互撞：大的不受影響，照飛到落點（離落點 %.2f 公尺）" % first.flat_distance_to(big_target),
	)
	await _settle()
	var flung := second.flat_distance_to(small_at_clash)
	_check(
		small_flung and flung > _cfg.air_clash_fling_distance * 0.8,
		"空中互撞：小的被大的彈飛 %.1f 公尺" % flung,
	)
	_check(
		first.health.hp == _cfg.max_hp and second.health.hp == _cfg.max_hp,
		"空中互撞：大撞小，兩隻都不扣血（%d、%d）" % [first.health.hp, second.health.hp],
	)
	GameEvents.air_clashed.disconnect(_count_air_clash)
	first.items.grow_left = 0.0
	await _wait(0.5)
	_park_enemies()
	await _settle()


func _count_air_clash(_first: SlimeCharacter, _second: SlimeCharacter, _at: Vector3) -> void:
	_air_clashes += 1


func _test_player_death() -> void:
	_park_enemies()
	_place(_player, Vector3(0, 0, 0))
	_place(_dummy, Vector3(3, 0, 0))
	# 假人上一項剛復活，還在無敵（放不出跳斬）；這一項要他馬上出手。
	_dummy.invuln_left = 0.0
	await _frames(3)
	var kills_before := _player.kills
	for i in 2:
		# 第一下之後玩家剩半血、被打飛得比跳斬射程遠，第二下前假人先走到他旁邊。
		_place(_dummy, _player.global_position + Vector3(3, 0, 0))
		_player.slash.cooldown_left = 2.0
		_dummy.slash.reset()
		_dummy.slash.begin_aim()
		_dummy.slash.update_aim(_player.global_position + Vector3(0.5, 0, 0))
		_dummy.slash.release()
		await _frames(6)
		if i == 0:
			await _shot("12_enemy_incoming")
		await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.FREE, 3.0)
		await _until(func() -> bool: return _player.state in [SlimeCharacter.State.FREE, SlimeCharacter.State.DEAD], 3.0)
	_check(not _player.is_alive(), "玩家被打兩下會死")
	_check(_dummy.kills == 1, "AI 的擊殺也有計數")
	await _wait(0.5)
	await _shot("13_player_dead")
	await _until(func() -> bool: return _player.is_alive(), _cfg.respawn_delay + 2.0)
	_check(_player.is_alive() and _player.health.hp == _cfg.max_hp, "玩家死後重新加入戰鬥、血量回滿")
	_check(_player.slash.is_ready(), "復活後跳斬可用")
	_check(_player.kills == kills_before, "死亡不會清掉擊殺數（仍是 %d）" % _player.kills)


## 操作靈敏度（2026-12-22 多米真機說很不靈敏）：按下去不偏、換方向快、出招不會被吃掉、點一下就打最近的人。
func _test_touch_response() -> void:
	await _settle()
	_park_enemies()
	_ready_fighter(_player, Vector3(-2, 0, 2))
	await _frames(3)
	var move := _gm.hud.move_stick
	var aim := _gm.hud.aim_stick
	var left := _stick_center(move)
	var right := _stick_center(aim)
	var to_window := get_viewport().get_final_transform().get_scale().x

	# 按在搖桿旁邊一點：不動手指就不會自己跑。
	_touch(0, left + Vector2(50, -40) * to_window, true)
	await _frames(2)
	_check(move.value == Vector2.ZERO, "按歪一點不會自己走（%s）" % move.value)
	# 一路推過頭再往回挪：挪不到半個底盤就轉向。
	var far := left + Vector2(50 + 200, -40) * to_window
	_drag(0, far)
	await _frames(2)
	_check(move.value.x > 0.99, "推過頭：往右全速")
	_drag(0, far - Vector2(move.travel * 1.5, 0) * to_window)
	await _frames(2)
	_check(move.value.x < -0.4, "往回挪 %d 就轉向左（%s）" % [roundi(move.travel * 1.5), move.value])
	_touch(0, far, false)
	await _frames(2)

	# 同一幀裡按下、拉、放開：這一下照樣跳。
	var from := _player.global_position
	_touch(1, right, true)
	_drag(1, right + Vector2(0, -aim.travel) * to_window)
	_touch(1, right + Vector2(0, -aim.travel) * to_window, false)
	await _frames(2)
	_check(_player.slash.is_casting(), "一幀內按下又放開：照樣跳出去")

	# 還在空中就先按好下一跳：落地能動了就接著跳。
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.AIRBORNE, 1.0)
	_player.slash.cooldown_left = 0.0
	_touch(1, right, true)
	_drag(1, right + Vector2(aim.travel * 0.6, 0) * to_window)
	_touch(1, right + Vector2(aim.travel * 0.6, 0) * to_window, false)
	await _frames(1)
	_check(_player.slash.has_buffered_cast(), "空中先按下一跳：記住了")
	await _until(func() -> bool: return _player.state in [SlimeCharacter.State.RECOVERY, SlimeCharacter.State.FREE], 2.0)
	_check(from.z - _player.global_position.z > 4.0, "第一跳往前跳到底（%.1f 公尺）" % (from.z - _player.global_position.z))
	var landed_x := _player.global_position.x
	await _until(func() -> bool: return _player.slash.is_casting(), 1.0)
	_check(_player.slash.is_casting(), "落地後自動接著跳")
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 3.0)
	_check(_player.global_position.x - landed_x > 3.0, "第二跳照按的方向（往右 %.1f 公尺）" % (_player.global_position.x - landed_x))

	# 點一下不拉：跳向射程內最近的敵人。
	_ready_fighter(_player, Vector3(-2, 0, 2))
	_ready_fighter(_dummy, Vector3(1.5, 0, 0.5))
	await _frames(2)
	_touch(1, right, true)
	await _wait(0.1)
	_touch(1, right, false)
	await _frames(2)
	_check(
		_player.slash.is_casting() and _player.slash.cast_target.distance_to(_dummy.global_position) < 0.5,
		"點一下：跳向最近的敵人（落點 %s）" % _player.slash.cast_target,
	)
	await _settle()

	# 拉出去又拉回中心放開：取消，不跳。
	_ready_fighter(_player, Vector3(-2, 0, 2))
	_touch(1, right, true)
	_drag(1, right + Vector2(0, -80) * to_window)
	await _wait(0.1)
	_drag(1, right)
	await _wait(0.1)
	_touch(1, right, false)
	await _wait(0.2)
	_check(_player.state == SlimeCharacter.State.FREE and _player.slash.is_ready(), "拉出去再拉回中心放開：取消")
	_park_enemies()


## 畫面中間（左右各讓三成、上面讓 22%：左上排名板到 22%）沒有任何 HUD 的字擋著（2026-12-22 多米：不要出現干擾對戰的畫面提示）。
func _check_middle_clear(when: String) -> void:
	var screen := _gm.hud.move_stick.get_viewport_rect().size
	var middle := Rect2(screen * Vector2(0.3, 0.22), screen * Vector2(0.4, 0.78))
	var found: Array[String] = []
	for node in _gm.hud.find_children("*", "Label", true, false):
		var label := node as Label
		# 只算字真的佔到的地方：靠右、置中的 label 左邊常有一大段空白。
		var box := label.get_global_rect()
		var text_width := label.get_minimum_size().x
		if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
			box.position.x = box.end.x - text_width
		elif label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
			box.position.x += (box.size.x - text_width) * 0.5
		box.size.x = text_width
		if label.is_visible_in_tree() and not label.text.is_empty() and box.intersects(middle):
			found.append("%s「%s」" % [label.name, label.text])
	_check(found.is_empty(), "%s：畫面中間沒有字擋著%s" % [when, "" if found.is_empty() else "（擋到的：%s）" % "、".join(found)])


func _test_touch_sticks() -> void:
	_park_enemies()
	_place(_player, Vector3(-2, 0, 2))
	_player.slash.reset()
	# 玩家上一項剛復活，還在無敵（放不出跳斬）；這一項要測搖桿施放。
	_player.invuln_left = 0.0
	await _frames(3)
	var left := _stick_center(_gm.hud.move_stick)
	var right := _stick_center(_gm.hud.aim_stick)

	# 左手：往右推。
	_touch(0, left, true)
	_drag(0, left + Vector2(90, 0))
	await _wait(0.3)
	var after_move := _player.global_position
	_check(after_move.x > -1.0, "左搖桿可以移動")

	# 右手同時：往上拉瞄準。左手不放。
	_touch(1, right, true)
	_drag(1, right + Vector2(0, -80))
	await _wait(0.25)
	_check(_player.slash.is_aiming, "右搖桿按住進入瞄準")
	_check(_player.slash.aim_target.z < _player.global_position.z - 4.0, "右搖桿往上 = 落點在角色前方（畫面上方）")
	_check(_player.global_position.x > after_move.x + 0.8, "兩支搖桿同時操作：瞄準時左搖桿照樣移動")
	_check(_gm.hud.move_stick.is_pressed and _gm.hud.aim_stick.is_pressed, "兩支搖桿各認各的手指，互不干擾")
	await _shot("14_two_sticks")

	_touch(1, right + Vector2(0, -80), false)
	await _frames(3)
	# 蓄力只有 slash_windup_time（0.136 秒）：上面截圖存檔那一格如果卡久一點，等完 3 格人已經跳起來了
	# （2026-12-20 偶發失敗的根因），所以蓄力中或已經在空中都算放出來了。
	_check(
		_player.state in [SlimeCharacter.State.WINDUP, SlimeCharacter.State.AIRBORNE],
		"放開右搖桿施放跳斬",
	)
	_check(_gm.hud.move_stick.is_pressed, "放開右手不影響左搖桿")
	var jump_from := _player.global_position
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 3.0)
	_check(jump_from.z - _player.global_position.z > 4.0, "跳到右搖桿指定的落點（往前 %.1f 公尺）" % (jump_from.z - _player.global_position.z))
	var landed_x := _player.global_position.x
	await _wait(0.3)
	_check(_player.global_position.x > landed_x + 0.8, "落地後左搖桿還按著，繼續移動")
	_touch(0, left + Vector2(90, 0), false)
	await _wait(0.3)
	_check(_player.velocity.length() < 0.1, "放開左搖桿停下")

	# 拉回中心放開 = 取消。
	_player.slash.reset()
	_touch(1, right, true)
	_drag(1, right + Vector2(0, -60))
	await _frames(4)
	_drag(1, right + Vector2(0, -8))
	await _frames(2)
	_touch(1, right + Vector2(0, -8), false)
	await _frames(4)
	_check(_player.state == SlimeCharacter.State.FREE and _player.slash.is_ready(), "右搖桿拉回中心放開會取消，不耗冷卻")


## 復活無敵：打不到、放不出跳斬、身體閃爍；時間到恢復。順便看隨機復活點。
func _test_respawn_invuln() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-3, 0, 0))
	_ready_fighter(_dummy, Vector3(1, 0, 0))
	await _frames(3)
	# 直接把假人打死，等他復活。
	_dummy.receive_hit(_player, _cfg.max_hp, Vector3.RIGHT)
	await _until(func() -> bool: return _dummy.is_alive(), _cfg.respawn_delay + 2.0)
	var respawned_at := _game_clock
	var spot := _dummy.global_position
	var edge := _cfg.arena_half_size - RespawnManager.EDGE_MARGIN + 0.01
	_check(_dummy.is_invulnerable(), "復活後進入無敵（剩 %.2f 秒）" % _dummy.invuln_left)
	_check(
		_gm.safe_zone.is_inside(spot) and absf(spot.x) <= edge and absf(spot.z) <= edge,
		"隨機復活點在安全區與場地內（%.1f, %.1f）" % [spot.x, spot.z],
	)
	_check(
		not _cast(_dummy, spot) and _dummy.state == SlimeCharacter.State.FREE,
		"無敵中自己放不出跳斬",
	)

	# 玩家趁他無敵跳過去砸他。站在他靠場地中心的那一側，才不會站到牆外。
	var side := Vector3.LEFT
	var toward_center := Vector3(-spot.x, 0.0, -spot.z)
	if toward_center.length() > 0.5:
		side = toward_center.normalized()
	_ready_fighter(_player, spot + side * 2.5)
	_gm.camera_rig.snap_to_target()
	_cast(_player, spot + side * 0.8)
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.AIRBORNE, 1.0)
	await _shot("18_invuln_slash")
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	_check(
		_dummy.is_invulnerable() and _dummy.health.hp == _cfg.max_hp and _dummy.state == SlimeCharacter.State.FREE,
		"無敵中被跳斬砸到：不扣血、不被擊飛（血量 %d）" % _dummy.health.hp,
	)

	# 等無敵結束，期間看身體有沒有在閃。
	var spin := _dummy.visual.get_node(SPIN_PATH) as Node3D
	var seen_hidden := false
	var guard := Time.get_ticks_msec() + 4000
	while _dummy.is_invulnerable() and Time.get_ticks_msec() < guard:
		seen_hidden = seen_hidden or not spin.visible
		await get_tree().process_frame
	var invuln_time := _game_clock - respawned_at
	_check(
		absf(invuln_time - _cfg.respawn_invuln_time) < 0.15,
		"無敵持續 %.2f 秒（設定 %.1f）" % [invuln_time, _cfg.respawn_invuln_time],
	)
	await _frames(2)
	_check(seen_hidden and spin.visible, "無敵時身體閃爍，結束後恢復顯示")

	await _settle()
	_ready_fighter(_player, _dummy.global_position + side * 2.5)
	var hp_before := _dummy.health.hp
	_cast(_player, _dummy.global_position + side * 0.8)
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	_check(
		_dummy.health.hp == hp_before - _cfg.slash_damage,
		"無敵結束後照常被打（血量 %d）" % _dummy.health.hp,
	)
	await _settle()
	_dummy.slash.reset()
	_check(_cast(_dummy, _dummy.global_position), "無敵結束後可以出手")
	await _settle()


## 瞬發跳斬：幾乎立刻到、不翻滾、跳得低。
func _test_book_instant() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-3, 0, 0))
	_gm.camera_rig.snap_to_target()
	_player.inventory.add(SkillBook.Type.INSTANT)
	await _frames(2)
	var target := Vector3(2, 0, 0)
	_cast(_player, target)
	var released_at := _game_clock
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	var flight := _game_clock - released_at
	_check(flight < 0.3, "瞬發跳斬：5 公尺從放開到落地 %.2f 秒（少於 0.3）" % flight)
	_check(_player.global_position.distance_to(target) < 0.05, "瞬發跳斬：照樣落在指定的落點")
	await _settle()

	# 再放一次，放慢時間看空中的樣子：不翻滾、跳得低。
	_player.slash.reset()
	_gm.feedback.base_time_scale = 0.15
	_cast(_player, Vector3(-4, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.AIRBORNE, 2.0)
	var spin := _player.visual.get_node(SPIN_PATH) as Node3D
	var was_instant := _player.slash.is_instant_cast()
	var max_spin := 0.0
	var max_height := 0.0
	var shot_taken := false
	var guard := Time.get_ticks_msec() + 5000
	while _player.state == SlimeCharacter.State.AIRBORNE and Time.get_ticks_msec() < guard:
		max_spin = maxf(max_spin, absf(spin.rotation.x))
		max_height = maxf(max_height, _player.visual_height)
		if not shot_taken and _player.slash.air_progress() > 0.4:
			shot_taken = true
			await _shot("19_instant_slash")
		await get_tree().process_frame
	_gm.feedback.base_time_scale = 1.0
	_check(
		was_instant and max_spin < 0.01 and max_height > 0.1 and max_height <= _cfg.instant_jump_height + 0.01,
		"瞬發跳斬：空中不翻滾、跳得低（最高 %.2f 公尺）" % max_height,
	)
	await _settle()
	_player.inventory.clear()


## 二段跳斬：一次冷卻內兩下，第二下不重置冷卻。
func _test_book_double() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-4, 0, 0))
	_gm.camera_rig.snap_to_target()
	_player.inventory.add(SkillBook.Type.DOUBLE)
	await _frames(2)
	_cast(_player, Vector3(-1, 0, 0))
	var first_at := _game_clock
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 3.0)
	var left_after_first := _player.slash.cooldown_left
	_check(
		_player.slash.has_followup() and _player.can_slash() and left_after_first > 2.0,
		"二段跳斬：第一下落地後還在冷卻（剩 %.2f 秒）也能立刻再放" % left_after_first,
	)
	await _frames(2)
	_check(is_zero_approx(_gm.hud.aim_stick.cooldown_ratio), "二段跳斬：瞄準搖桿顯示可用")
	await _shot("20_double_followup")
	left_after_first = _player.slash.cooldown_left
	_check(_cast(_player, Vector3(2, 0, 0)), "二段跳斬：第二下放得出來")
	await _frames(2)
	_check(_player.slash.cooldown_left < left_after_first, "二段跳斬：第二下不重置冷卻")
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 3.0)
	var expected := _cfg.slash_cooldown - (_game_clock - first_at)
	var left := _player.slash.cooldown_left
	_check(
		not _player.slash.is_ready() and absf(left - expected) < 0.1,
		"二段跳斬：第二下之後進冷卻，剩餘冷卻接續第一下（剩 %.2f，從第一下算應剩 %.2f）" % [left, expected],
	)
	_check(
		not _cast(_player, Vector3(0, 0, 2)) and _player.state == SlimeCharacter.State.FREE,
		"二段跳斬：第三下放不出來",
	)
	_player.inventory.clear()


## 實驗規則（連斬、存兩格）：測完把開關關回去，後面的測試照原本的規則跑。
## 舊規則（一格、打中不還格、沒有連鎖碰撞）開或關；關掉時回到設定檔的預設。
func _set_classic_rules(on: bool) -> void:
	if on:
		_default_rules = [_cfg.exp_chain_on_hit, _cfg.exp_slash_charges, _cfg.exp_crash]
		_cfg.exp_chain_on_hit = false
		_cfg.exp_slash_charges = 1
		_cfg.exp_crash = false
		return
	assert(_default_rules.size() == 3, "還沒切到舊規則就要切回來")
	_cfg.exp_chain_on_hit = _default_rules[0]
	_cfg.exp_slash_charges = _default_rules[1]
	_cfg.exp_crash = _default_rules[2]
	_default_rules = []


func _test_slash_experiments() -> void:
	var kept_chain := _cfg.exp_chain_on_hit
	var kept_charges := _cfg.exp_slash_charges
	# 連斬：打中還一格，打空照常冷卻。
	_cfg.exp_chain_on_hit = true
	_cfg.exp_slash_charges = 1
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-3, 0, 0))
	_ready_fighter(_dummy, Vector3(0.5, 0, 0))
	await _frames(2)
	_cast(_player, Vector3(-0.4, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 3.0)
	_check(
		_dummy.health.hp < _cfg.max_hp and is_zero_approx(_player.slash.cooldown_left) and _player.can_slash(),
		"連斬：打中人，落地後冷卻歸零、可以馬上再跳（冷卻剩 %.2f）" % _player.slash.cooldown_left,
	)
	await _settle()
	_ready_fighter(_player, Vector3(-3, 0, 0))
	_park_enemies()
	await _frames(2)
	_cast(_player, Vector3(0, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 3.0)
	_check(
		_player.slash.cooldown_left > _cfg.slash_cooldown - 1.0 and not _player.can_slash(),
		"連斬：打空照常冷卻（剩 %.2f 秒）" % _player.slash.cooldown_left,
	)
	# 存兩格：可以連跳兩下，第三下放不出來；一格一格回。
	_cfg.exp_chain_on_hit = false
	_cfg.exp_slash_charges = 2
	await _settle()
	_ready_fighter(_player, Vector3(-4, 0, 0))
	await _frames(2)
	_check(_player.slash.charges() == 2, "存兩格：一開始手上兩格")
	_cast(_player, Vector3(-2, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 3.0)
	_check(_player.slash.charges() == 1 and _player.can_slash(), "存兩格：跳一下剩一格，還能跳")
	await _frames(2)
	_check(
		is_zero_approx(_gm.hud.aim_stick.cooldown_ratio) and _gm.hud.aim_stick.charges == 1,
		"存兩格：剩一格時搖桿顯示可用、格子顯示 1",
	)
	_check(_cast(_player, Vector3(0, 0, 0)), "存兩格：第二下放得出來")
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 3.0)
	_check(
		_player.slash.charges() == 0 and not _cast(_player, Vector3(2, 0, 0)),
		"存兩格：兩格用完，第三下放不出來",
	)
	var wait_for_one := _player.slash.ready_in()
	_check(
		wait_for_one > 0.0 and wait_for_one < _cfg.exp_charge_time,
		"存兩格：先用的那一格先回來（再等 %.2f 秒，一格要 %.1f 秒）" % [wait_for_one, _cfg.exp_charge_time],
	)
	await _until(func() -> bool: return _player.slash.charges() == 1, _cfg.exp_charge_time + 1.0)
	_check(_player.can_slash() and _player.slash.charges() == 1, "存兩格：回來一格就能跳，另一格還在回")
	# 兩個都開：打中還一格（不是全滿）。
	_cfg.exp_chain_on_hit = true
	_ready_fighter(_player, Vector3(-3, 0, 0))
	_ready_fighter(_dummy, Vector3(0.5, 0, 0))
	await _frames(2)
	_cast(_player, Vector3(-3, 0, 2))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 3.0)
	_cast(_player, Vector3(-0.4, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 3.0)
	_check(
		_dummy.health.hp < _cfg.max_hp and _player.slash.charges() == 1,
		"連斬＋存兩格：空一下、中一下，打中還一格，手上剩 %d 格" % _player.slash.charges(),
	)
	_cfg.exp_chain_on_hit = kept_chain
	_cfg.exp_slash_charges = kept_charges
	await _settle()
	_ready_fighter(_player, Vector3(-4, 0, 0))
	_ready_fighter(_dummy, Vector3(0.5, 0, 0))
	_park_enemies()


## 實驗規則（連鎖碰撞、撞牆反彈）：測完把開關關回去。
func _test_crash_experiment() -> void:
	var kept := _cfg.exp_crash
	var third: SlimeCharacter = _gm.characters[2]
	# 關著：被打飛的人穿過路上的人，沒事。
	_cfg.exp_crash = false
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-4, 0, 0))
	_ready_fighter(_dummy, Vector3(-1, 0, 0))
	_ready_fighter(third, Vector3(2.5, 0, 0))
	await _frames(2)
	_cast(_player, Vector3(-2, 0, 0))
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.KNOCKBACK, 3.0)
	await _until(func() -> bool: return _dummy.state != SlimeCharacter.State.KNOCKBACK, 3.0)
	_check(third.health.hp == _cfg.max_hp, "連鎖碰撞關著：被打飛的人路上撞到人，對方沒事")
	# 開著：路上的人被撞飛、扣血，擊殺算出手的人。
	_cfg.exp_crash = true
	await _settle()
	_ready_fighter(_player, Vector3(-4, 0, 0))
	_ready_fighter(_dummy, Vector3(-1, 0, 0))
	_ready_fighter(third, Vector3(2.5, 0, 0))
	await _frames(2)
	var crashes := [0]
	var on_crash := func(_flyer: SlimeCharacter, _victim: SlimeCharacter, _attacker: SlimeCharacter, _lethal: bool) -> void:
		crashes[0] += 1
	GameEvents.crash_hit.connect(on_crash)
	_cast(_player, Vector3(-2, 0, 0))
	await _until(func() -> bool: return third.health.hp < _cfg.max_hp, 3.0)
	_check(
		third.health.hp == _cfg.max_hp - _cfg.exp_crash_damage and third.state == SlimeCharacter.State.KNOCKBACK,
		"連鎖碰撞：被打飛的人撞到路上的人，對方扣 %d 血、也被撞飛" % _cfg.exp_crash_damage,
	)
	_check(third.ring_out_killer() == _player, "連鎖碰撞：被撞飛的人出圈算最一開始出手的人")
	_check(_player.health.hp == _cfg.max_hp, "連鎖碰撞：出手的人自己不會被撞")
	await _settle()
	_check(crashes[0] == 1, "連鎖碰撞：一個人一趟只撞一次（共 %d 次）" % crashes[0])
	# 殘血的人被撞死：擊殺算出手的人。
	_ready_fighter(_player, Vector3(-4, 0, 0))
	_ready_fighter(_dummy, Vector3(-1, 0, 0))
	_ready_fighter(third, Vector3(2.5, 0, 0))
	third.health.take_damage(_cfg.max_hp - 10)
	var kills_before := _player.kills
	await _frames(2)
	_cast(_player, Vector3(-2, 0, 0))
	await _until(func() -> bool: return not third.is_alive(), 3.0)
	await _frames(2)
	_check(
		not third.is_alive() and _player.kills == kills_before + 1,
		"連鎖碰撞：殘血的人被撞死，擊殺算出手的人",
	)
	GameEvents.crash_hit.disconnect(on_crash)
	await _settle()
	# 撞牆反彈：靠牆的人被往牆打，彈回場內。
	var wall := _cfg.arena_half_size - _cfg.body_radius
	_park_enemies()
	_ready_fighter(_player, Vector3(wall - 5.0, 0, 0))
	_ready_fighter(_dummy, Vector3(wall - 1.5, 0, 0))
	await _frames(2)
	var bounces := [0]
	var on_bounce := func(_character: SlimeCharacter) -> void: bounces[0] += 1
	GameEvents.wall_bounced.connect(on_bounce)
	_cast(_player, Vector3(wall - 2.6, 0, 0))
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.KNOCKBACK, 3.0)
	await _until(func() -> bool: return _dummy.state != SlimeCharacter.State.KNOCKBACK, 3.0)
	GameEvents.wall_bounced.disconnect(on_bounce)
	_check(
		bounces[0] == 1 and _dummy.global_position.x < wall - 1.0,
		"撞牆反彈：往牆打的人彈回場內（彈 %d 次，停在離牆 %.1f 公尺）" % [bounces[0], wall - _dummy.global_position.x],
	)
	_cfg.exp_crash = kept
	await _settle()
	_park_enemies()


## 震盪跳斬：被打沒死的人，擊飛落地後暈比較久。
func _test_book_shock() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-3, 0, 0))
	_ready_fighter(_dummy, Vector3(0.5, 0, 0))
	_gm.camera_rig.snap_to_target()
	_player.inventory.add(SkillBook.Type.SHOCK)
	await _frames(2)
	_cast(_player, Vector3(-0.4, 0, 0))
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.STUNNED, 3.0)
	var stunned_at := _game_clock
	var stun := _dummy.stun_left()
	_check(
		_dummy.health.hp == _cfg.max_hp - _cfg.slash_damage and absf(stun - _cfg.shock_stun_time) < 0.1,
		"震盪跳斬：被打的人落地後眩暈 %.2f 秒（設定 %.1f）" % [stun, _cfg.shock_stun_time],
	)
	await _wait(0.3)
	await _shot("21_shock_stun")
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.FREE, 3.0)
	var stunned_for := _game_clock - stunned_at
	_check(
		absf(stunned_for - _cfg.shock_stun_time) < 0.15,
		"震盪跳斬：暈完恢復自由（實際暈了 %.2f 秒）" % stunned_for,
	)
	await _settle()
	_player.inventory.clear()


## 致命跳斬：滿血一擊必殺，打中一次書就用掉。
func _test_book_lethal() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-3, 0, 0))
	_ready_fighter(_dummy, Vector3(0.5, 0, 0))
	_gm.camera_rig.snap_to_target()
	_player.inventory.add(SkillBook.Type.LETHAL)
	await _frames(2)
	var kills_before := _player.kills
	_cast(_player, Vector3(-0.4, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	_check(
		not _dummy.is_alive() and _player.kills == kills_before + 1,
		"致命跳斬：滿血的人一擊死亡",
	)
	_check(
		_cfg.lethal_book_single_use and not _player.inventory.has_book(SkillBook.Type.LETHAL),
		"致命跳斬：打中一次後這本書用掉",
	)
	await _shot("22_lethal_kill")
	await _settle()
	_player.inventory.clear()


## 連鎖跳斬：這一下有擊殺，冷卻中立刻再得到一次出手。
func _test_book_chain() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-3, 0, 0))
	_ready_fighter(_dummy, Vector3(0.5, 0, 0))
	_dummy.health.take_damage(_cfg.max_hp - 10)
	_gm.camera_rig.snap_to_target()
	_player.inventory.add(SkillBook.Type.CHAIN)
	await _frames(2)
	_cast(_player, Vector3(-0.4, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	var killed := not _dummy.is_alive()
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 4.0)
	var slash := _player.slash
	_check(
		killed and slash.is_ready() and slash.has_followup() and slash.cooldown_left > 0.0,
		"連鎖跳斬：擊殺後還在冷卻（剩 %.2f 秒）就能再出手" % slash.cooldown_left,
	)
	await _shot("23_chain_ready")
	# 接著對空地放：這一下沒有擊殺，就不會再連下去。
	_check(_cast(_player, Vector3(-3, 0, 3)), "連鎖跳斬：擊殺後的那一下放得出來")
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 4.0)
	_check(
		not slash.is_ready() and not slash.has_followup(),
		"連鎖跳斬：那一下沒有擊殺就不再連鎖，回到冷卻（剩 %.2f 秒）" % slash.cooldown_left,
	)
	await _settle()
	_player.inventory.clear()


## 撿書：走過去撿到、書消失、HUD 列出；同一本不重複撿；死亡清空。
func _test_book_pickup() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-3, 0, 2))
	_gm.camera_rig.snap_to_target()
	var shock := SkillBook.Type.SHOCK
	var book := _gm.book_spawner.spawn_at(shock, Vector3(0, 0, 2))
	await _wait(0.5)
	_check(
		book.is_in_group(BookPickup.GROUP) and not _player.inventory.has_book(shock),
		"技能書出現在地上，還沒走到不會撿到",
	)
	await _shot("24_book_on_ground")
	_key(KEY_D, true)
	await _until(func() -> bool: return _player.inventory.has_book(shock), 2.0)
	_key(KEY_D, false)
	_check(_player.inventory.has_book(shock), "走過去撿到技能書")
	await _wait(0.3)
	_check(not is_instance_valid(book), "撿到後地上的書消失")
	var names := _hud_book_names()
	_check(names.size() == 1 and names[0] == SkillBook.display_name(shock), "HUD 列出持有的書：%s" % [names])
	var notice := _hud_label("Notice")
	_check(
		notice.visible and notice.text.begins_with(SkillBook.display_name(shock)),
		"撿到時時間下面的小字寫有什麼用：%s" % notice.text,
	)
	_check_middle_clear("撿到書")
	await _shot("25_book_picked_hud")

	# 同一本再出一本：走過去不會被撿走。
	var again := _gm.book_spawner.spawn_at(shock, _player.global_position + Vector3(2.5, 0, 0))
	var closest := INF
	_key(KEY_D, true)
	var walk_until := _game_clock + 0.8
	while _game_clock < walk_until and is_instance_valid(again):
		closest = minf(closest, _player.flat_distance_to(again.global_position))
		await get_tree().process_frame
	_key(KEY_D, false)
	await _frames(3)
	_check(
		is_instance_valid(again) and closest < _cfg.book_pickup_radius * 0.5,
		"已經有的書走過去不會被撿走（最近走到 %.2f 公尺）" % closest,
	)
	if is_instance_valid(again):
		again.queue_free()

	# 五本全拿：HUD 與頭上的色點排得下。致命的說明最長，留到最後拿，順便看橫幅排不排得下。
	for type in SkillBook.all_types():
		if type != SkillBook.Type.LETHAL:
			_player.inventory.add(type)
	_player.inventory.add(SkillBook.Type.LETHAL)
	await _wait(0.4)
	_check(_hud_book_names().size() == SkillBook.all_types().size(), "可以同時持有多本，HUD 全部列出")
	await _shot("26_hud_all_books")

	# 死亡清空。
	_dummy.invuln_left = 0.0
	_player.receive_hit(_dummy, _cfg.max_hp, Vector3.LEFT)
	_check(not _player.is_alive() and _player.inventory.list().is_empty(), "死亡後技能書清空")
	await _frames(3)
	_check(_hud_book_names().is_empty(), "死亡後 HUD 的持有書清單也清空")
	await _settle()


## 縮圈（像 Apex）：每圈圓心隨機但整圈落在上一圈裡與地板上、先預告再縮、半徑與圓心照時間表移動、
## 圈外即死（落地才判、圈不認無敵、被打出圈算擊殺、超過時窗不算、溶解演出、看不到的人不出演出）、
## 復活在圈內（縮圈途中挑在白線裡）、HUD 提示。
func _test_safe_zone() -> void:
	await _settle()
	var zone := _gm.safe_zone
	var rounds := zone.round_count()
	var full := _cfg.arena_half_size * 1.42 + 0.5
	var half := _cfg.arena_half_size

	# 多抽幾次圓心，每次都要合規矩。最後一次抽的就是這個測試用的。
	var nested := true
	var on_floor := true
	for plan in 50:
		zone.plan_rounds()
		var previous_center := Vector3.ZERO
		var previous_radius := full
		for k in rounds:
			var c := zone.round_center(k)
			var r := _cfg.zone_round_radius[k]
			nested = nested and c.distance_to(previous_center) + r <= previous_radius + 0.001
			on_floor = on_floor and absf(c.x) + r <= half + 0.001 and absf(c.z) + r <= half + 0.001
			previous_center = c
			previous_radius = r
	_check(nested, "抽 50 次圓心：每一圈都整圈落在上一圈裡")
	_check(on_floor, "抽 50 次圓心：每一圈都整圈落在場地地板上")
	# 後面第 6 項要一叢「整叢在圈外」的草（最晚在不再復活那一圈開始縮之前）。圓心是亂抽的，抽到靠場地中間時
	# 五叢草都還有一角在圈裡，那一項就找不到草（2026-12-20 偶發失敗的根因）。這裡多抽幾次，抽到有草整叢在圈外的才用。
	var hide_round := _cfg.no_respawn_from_round - 2
	assert(hide_round >= 0, "不再復活那一圈之前至少要有一圈，才有草會整叢落在圈外")
	var hide_plan_ok := false
	for attempt in 200:
		for patch in _gm.arena.get_grass_patches():
			var at := Vector3(patch.global_position.x, 0.0, patch.global_position.z)
			if zone.round_center(hide_round).distance_to(at) > _cfg.zone_round_radius[hide_round] + patch.reach() + 0.3:
				hide_plan_ok = true
		if hide_plan_ok:
			break
		zone.plan_rounds()
	_check(hide_plan_ok, "抽得到一組圓心：不再復活那一圈之前有草整叢在圈外")
	var centers: Array[Vector3] = []
	for k in rounds:
		centers.append(zone.round_center(k))
	var final_center: Vector3 = centers[rounds - 1]
	var last: float = _cfg.zone_round_radius[rounds - 1]
	var moved := false
	for k in rounds:
		moved = moved or centers[k].distance_to(Vector3.ZERO) > 0.5
	_check(moved, "圈不是一直以場地中心往內縮（最後一圈圓心在 %.1f, %.1f）" % [final_center.x, final_center.z])

	# 大家站在最後一圈的圓心附近：最後一圈在每一刻的圈裡面，整個測試都不會被圈外扣血。
	var home := final_center + Vector3(0, 0, 1.5)
	var inside_spots: Array[Vector3] = [final_center + Vector3(-1.5, 0, -1.2), final_center + Vector3(1.3, 0, -1.6)]
	var spot_index := 0
	for character in _gm.characters:
		if character.is_local_player or character == _dummy:
			continue
		_ready_fighter(character, inside_spots[spot_index % inside_spots.size()])
		spot_index += 1
	_ready_fighter(_player, home)
	_ready_fighter(_dummy, final_center + Vector3(0, 0, -1.2))
	_gm.camera_rig.snap_to_target()

	var started := [0]
	zone.shrink_started.connect(func() -> void: started[0] += 1)
	var announced := [0]
	zone.next_zone_announced.connect(func(_seconds: float) -> void: announced[0] += 1)
	var plane := zone.get_node(^"ZonePlane") as MeshInstance3D
	var notice := _hud_label("Notice")
	var first_announce: float = _cfg.zone_round_announce_at[0]
	var first_shrink: float = _cfg.zone_round_shrink_at[0]

	await _check_zone(0.0, full, Vector3.ZERO, "開場涵蓋全場、圓心在場地中心")
	var corner := half
	_check(zone.is_inside(Vector3(corner, 0, corner)), "開場時場地最角落也在安全區內")
	await _check_zone(first_announce - 1.0, full, Vector3.ZERO, "第一次預告之前不變")
	_check(not plane.visible and not zone.has_next, "第一次預告之前不畫圈、沒有下一圈")
	_check(announced[0] == 0 and started[0] == 0, "第一次預告之前不會跳提示")
	var corner_box := _gm.item_spawner.spawn_at(Vector3(corner - 1.0, 0, -(corner - 1.0)))

	await _set_match_elapsed(first_announce + 0.2)
	_check(
		plane.visible and zone.has_next and absf(zone.next_radius - _cfg.zone_round_radius[0]) < 0.01
		and zone.next_center.distance_to(centers[0]) < 0.01,
		"預告：地上畫出下一圈（半徑 %.1f）" % zone.next_radius,
	)
	_check(
		announced[0] == 1 and notice.visible and notice.text == GameHUD.ZONE_ANNOUNCE_TEXT % roundi(first_shrink - first_announce),
		"預告時時間下面的小字寫「%s」" % notice.text,
	)
	_check_middle_clear("縮圈預告")
	_check(started[0] == 0 and absf(zone.radius - full) < 0.01, "預告期間圈還沒開始縮")
	_check(
		is_instance_valid(corner_box) and not corner_box.is_queued_for_deletion(),
		"開始縮之前，角落的問號箱不會被收掉",
	)
	await _wait(0.3)
	await _shot("27_zone_announce")

	var previous_radius := full
	var previous_center := Vector3.ZERO
	for k in rounds:
		var shrink_at: float = _cfg.zone_round_shrink_at[k]
		var shrink_end: float = _cfg.zone_round_shrink_end_at[k]
		var r: float = _cfg.zone_round_radius[k]
		var label := "第 %d 圈" % (k + 1)
		if k > 0:
			await _check_zone(_cfg.zone_round_announce_at[k] - 0.5, previous_radius, previous_center, label + "預告前停在上一圈")
		await _check_zone(
			(shrink_at + shrink_end) * 0.5, (previous_radius + r) * 0.5, previous_center.lerp(centers[k], 0.5),
			label + "縮到一半（邊移動邊縮）",
		)
		_check(started[0] == k + 1, label + "開始縮時發出提示（共 %d 次）" % started[0])
		if k == 0:
			_check(notice.visible and notice.text == GameHUD.ZONE_SHRINK_TEXT, "開始縮圈時小字寫「%s」" % notice.text)
			await _wait(0.3)
			await _shot("28_zone_shrinking")
		await _check_zone(shrink_end, r, centers[k], label + "縮完")
		previous_radius = r
		previous_center = centers[k]
	_check(announced[0] == rounds, "每一圈都有預告（共 %d 次）" % announced[0])
	await _check_zone(_cfg.match_duration, last, final_center, "之後停在最後一圈")
	_check(not zone.has_next, "最後一圈縮完之後沒有下一圈")
	await _shot("29_zone_final")
	_check(not is_instance_valid(corner_box), "縮圈後，留在圈外的問號箱被收掉")

	# 第一圈開始縮之前圈都蓋住整個場地：場上不可能有人一開場就在圈外。
	_check(
		zone.radius_at(first_shrink - 0.01) >= half * sqrt(2.0) and zone.center_at(first_shrink - 0.01).length() < 0.01,
		"第一圈開始縮之前，圈蓋住整個場地（連角落）",
	)

	# 最後一圈：圈外的書和箱子要收掉，圈內的留著。
	var outside_points := _floor_points_outside(final_center, last + 2.0)
	_check(outside_points.size() >= 2, "最後一圈外面的地板上找得到兩個點放東西")
	var outside_book := _gm.book_spawner.spawn_at(SkillBook.Type.SHOCK, outside_points[0])
	var outside_box := _gm.item_spawner.spawn_at(outside_points[1])
	var inside_box := _gm.item_spawner.spawn_at(_point_away_from_slimes(last - 1.5, final_center))
	await _frames(3)
	_check(
		not is_instance_valid(outside_book) and not is_instance_valid(outside_box),
		"最後一圈：圈外的技能書與問號箱會被收掉",
	)
	_check(
		is_instance_valid(inside_box) and not inside_box.is_queued_for_deletion(),
		"最後一圈：圈內的問號箱留著",
	)
	if is_instance_valid(inside_box):
		inside_box.queue_free()

	# 最後一圈：隨機復活點全部要在圈內。
	var farthest := 0.0
	for i in 40:
		var point := _gm.respawn_manager._pick_spawn_point(_dummy)
		farthest = maxf(farthest, Vector2(point.x - final_center.x, point.z - final_center.z).length())
	_check(
		farthest <= last - RespawnManager.EDGE_MARGIN + 0.01,
		"最後一圈：隨機復活 40 次都在安全區內（最遠離圓心 %.1f，半徑 %.1f）" % [farthest, last],
	)

	# 縮圈途中：復活點挑在下一圈（白線）裡、離白線至少 EDGE_MARGIN，縮完之前都不會被圈邊掃到。
	var last_round := rounds - 1
	await _set_match_elapsed((_cfg.zone_round_shrink_at[last_round] + _cfg.zone_round_shrink_end_at[last_round]) * 0.5)
	var worst := 0.0
	for i in 40:
		var point := _gm.respawn_manager._pick_spawn_point(_dummy)
		worst = maxf(worst, Vector2(point.x - zone.next_center.x, point.z - zone.next_center.z).length())
	_check(
		zone.has_next and worst <= zone.next_radius - RespawnManager.EDGE_MARGIN + 0.01,
		"縮圈途中：隨機復活 40 次都在白線裡（最遠離白線圓心 %.1f，白線半徑 %.1f，至少留 %.1f）" % [
			worst, zone.next_radius, RespawnManager.EDGE_MARGIN,
		],
	)

	# ---- 圈外即死 ----（回到第一圈縮完、第二圈預告之前）
	zone.lethal = true
	var hold_middle: float = (
		(_cfg.zone_round_shrink_end_at[0] + _cfg.zone_round_announce_at[1]) * 0.5 if rounds > 1
		else _cfg.zone_round_shrink_end_at[0] + 1.0
	)
	await _set_match_elapsed(hold_middle)
	var out_dir := _roomiest_outward()
	var outside := _outside_spot(out_dir)
	var rim := zone.center + out_dir * (zone.radius - 0.8)
	var respawn_label := _hud_label("RespawnLabel")
	var kills_before := _total_kills()
	var zone_kills: Array = []
	var on_zone_killed := func(victim: SlimeCharacter, killer: SlimeCharacter) -> void:
		zone_kills.append([victim, killer])
	GameEvents.zone_killed.connect(on_zone_killed)

	# 1. 站在圈外（落地）：立刻死一次，不是慢慢扣血；自己走出去不算任何人的擊殺；有專屬的溶解演出。
	await _until(func() -> bool: return _count_feedback_fx() == 0, 3.0)
	var fx_before := _count_feedback_fx()
	_ready_fighter(_dummy, outside)
	await _frames(2)
	_check(not _dummy.is_alive() and _dummy.zone_death, "站在圈外：落地的人立刻死一次（不是慢慢扣血）")
	_check(
		zone_kills.size() == 1 and zone_kills[0][0] == _dummy and zone_kills[0][1] == null and _total_kills() == kills_before,
		"自己站到圈外死掉不算任何人的擊殺",
	)
	await _frames(3)
	_check(
		_count_feedback_fx() > fx_before and _has_vfx_named("respawn_shimmer") and not _has_vfx_named("death_poof"),
		"死在圈外：放溶解演出（多了 %d 個特效），不放被打死的爆開煙霧" % (_count_feedback_fx() - fx_before),
	)
	await _wait(0.15)
	await _shot("77_zone_death_dissolve")
	await _until(func() -> bool: return _dummy.is_alive(), _cfg.respawn_delay + 2.0)
	var from_center := _dummy.flat_distance_to(zone.center)
	_check(
		_dummy.is_alive() and not _dummy.zone_death and from_center <= zone.radius - RespawnManager.EDGE_MARGIN + 0.01,
		"死在圈外後復活在安全區內（離圓心 %.1f，半徑 %.1f）" % [from_center, zone.radius],
	)

	# 2. 圈不認無敵：復活無敵中站到圈外一樣死。
	_ready_fighter(_dummy, outside)
	_dummy.invuln_left = 5.0
	await _frames(2)
	_check(not _dummy.is_alive(), "復活無敵中站到圈外一樣死（圈不認無敵）")

	# 3. 人在空中出圈不判、落地才死：玩家從圈邊被推出去（推開沒有攻擊者，不算擊殺）。
	_ready_fighter(_player, rim)
	await _frames(2)
	_player.push_away(out_dir, 2.2)
	var alive_out_in_air := false
	for i in 120:
		await _frames(1)
		if _player.state != SlimeCharacter.State.KNOCKBACK:
			break
		if not zone.is_inside(_player.global_position):
			alive_out_in_air = _player.is_alive()
	await _frames(2)
	_check(alive_out_in_air, "被推出圈、人還在空中的那段：不判死")
	_check(not _player.is_alive() and _player.zone_death, "落地還在圈外：立刻死")
	_check(
		respawn_label.visible and respawn_label.text.begins_with(GameHUD.ZONE_DEATH_TEXT),
		"玩家死在圈外，等復活的小字寫「%s」" % respawn_label.text,
	)
	_check_middle_clear("等復活")
	_check(_total_kills() == kills_before, "被推出圈（沒有攻擊者）不算任何人的擊殺")
	await _until(func() -> bool: return _player.is_alive() and _dummy.is_alive(), _cfg.respawn_delay + 2.0)
	_check(zone.is_inside(_player.global_position), "玩家復活在安全區內")
	await _settle()

	# 4. 被打飛出圈：落地死在圈外，算打飛他的人的擊殺（擊殺數 +1、HUD 寫打出圈）。
	# 旁觀的兩隻擺到圈的另一頭（圈內、離出手點最遠）：圈外即死開著時他們會隨機復活在圈裡，
	# 剛好復活在出手點旁邊就會被同一下跳斬一起打出圈，擊殺數多算一個。
	var across := Vector3(-out_dir.z, 0.0, out_dir.x)
	var bystander_index := 0
	for character in _gm.characters:
		if character == _player or character == _dummy:
			continue
		var sideways := 1.2 if bystander_index == 0 else -1.2
		_place(character, zone.center - out_dir * (zone.radius - 1.5) + across * sideways)
		bystander_index += 1
	_ready_fighter(_dummy, rim)
	_ready_fighter(_player, rim - out_dir * 3.0)
	_gm.camera_rig.snap_to_target()
	await _frames(2)
	var player_kills := _player.kills
	zone_kills.clear()
	_cast(_player, rim - out_dir * 0.6)
	await _until(func() -> bool: return not _dummy.is_alive(), 4.0)
	await _frames(2)
	_check(
		not _dummy.is_alive() and _dummy.zone_death and zone_kills.size() == 1 and zone_kills[0][1] == _player,
		"被打飛出圈、落地死在圈外：算打飛他的人的擊殺",
	)
	_check(_player.kills == player_kills + 1, "打出圈的人擊殺數 +1（%d → %d）" % [player_kills, _player.kills])
	_check_middle_clear("把人打出圈")
	_check(_player.is_alive() and zone.is_inside(_player.global_position), "出手的人落在圈內沒事")
	await _wait(0.1)
	await _shot("78_zone_ring_out_kill")
	await _until(func() -> bool: return _dummy.is_alive(), _cfg.respawn_delay + 2.0)
	await _settle()

	# 5. 被打飛、落地沒死（這段先關掉圈外判死，場地小、落點在哪都一樣）：落地後時窗內才走出圈還算擊殺；
	#    超過時窗（自己走出去）就不算。
	var side := Vector3(-out_dir.z, 0.0, out_dir.x)
	var inner := zone.center + out_dir * (zone.radius - 2.0)
	for late: bool in [false, true]:
		zone.lethal = false
		_ready_fighter(_dummy, inner)
		_ready_fighter(_player, inner + side * 3.0)
		await _frames(2)
		player_kills = _player.kills
		zone_kills.clear()
		# 落點在假人外側：把他往圈內打飛，落地還在圈內。
		_cast(_player, inner + out_dir * 0.6)
		await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.KNOCKBACK, 3.0)
		await _until(func() -> bool: return _dummy.state != SlimeCharacter.State.KNOCKBACK, 3.0)
		var landed_inside: bool = _dummy.is_alive() and _dummy.is_grounded()
		var label: String = "超過時窗" if late else "時窗內"
		if late:
			await _wait(_cfg.zone_kill_credit_window + 0.3)
			_check(landed_inside and _dummy.ring_out_killer() == null, "被打飛落地超過 %.1f 秒：不再記得是誰打飛的" % _cfg.zone_kill_credit_window)
		else:
			_check(landed_inside and _dummy.ring_out_killer() == _player, "被打飛、剛落地：還記得是誰打飛的")
		_place(_dummy, outside)
		zone.lethal = true
		await _frames(2)
		var credited: bool = zone_kills.size() == 1 and zone_kills[0][1] == _player
		if late:
			_check(
				not _dummy.is_alive() and not credited and _player.kills == player_kills,
				"%s才自己走出圈死掉：不算任何人的擊殺（擊殺數 %d）" % [label, _player.kills],
			)
		else:
			_check(
				not _dummy.is_alive() and credited and _player.kills == player_kills + 1,
				"落地後%s走出圈死掉：照樣算打飛他的人的擊殺（擊殺數 %d → %d）" % [label, player_kills, _player.kills],
			)
		await _until(func() -> bool: return _dummy.is_alive(), _cfg.respawn_delay + 2.0)
		await _settle()

	# 6. 躲在草裡、玩家看不到的人死在圈外：不出溶解演出、也不爆開（不露餡）。
	zone.lethal = false
	var hide_patch := _patch_outside_zone()
	if hide_patch == null:
		# 圈再小一點才有整叢在圈外的草。不能跳過「不再復活」那一圈：那之後死了就出局，
		# 圈外的人一起死光會整場結束、鎖住操作，後面的測試全部放不出招。停在那一圈開始縮的前一秒。
		await _set_match_elapsed(_cfg.zone_round_shrink_at[_cfg.no_respawn_from_round - 1] - 1.0)
		hide_patch = _patch_outside_zone()
	_check(hide_patch != null, "找得到一叢在圈外的草")
	if hide_patch != null:
		await _until(hide_patch.conceals, _cfg.grass_regrow_time + 2.0)
		await _until(func() -> bool: return _count_feedback_fx() == 0, 3.0)
		_ready_fighter(_dummy, Vector3(hide_patch.global_position.x, 0.0, hide_patch.global_position.z))
		await _frames(3)
		_check(
			_gm.stealth.is_concealed(_dummy) and not _gm.stealth.visible_to_local(_dummy),
			"假人躲在圈外的草裡，玩家看不到",
		)
		var seen_at_death := [true]
		var on_hidden_death := func(victim: SlimeCharacter, _killer: SlimeCharacter) -> void:
			if victim == _dummy:
				seen_at_death[0] = _gm.stealth.visible_to_local(victim)
		GameEvents.zone_killed.connect(on_hidden_death)
		# 別人也可能站在圈外（打開判死會一起死、放自己的演出）：只看假人身邊有沒有特效。
		var hidden_at := _dummy.global_position
		# 其他人先搬到圈心附近，打開判死時只有假人在圈外。
		var safe_spots: Array[Vector3] = [Vector3(-1.0, 0, 0), Vector3(1.0, 0, 0), Vector3(0, 0, 1.0)]
		var spot := 0
		for character in _gm.characters:
			if character == _dummy:
				continue
			_place(character, zone.center + safe_spots[spot % safe_spots.size()])
			spot += 1
		zone.lethal = true
		await _frames(2)
		GameEvents.zone_killed.disconnect(on_hidden_death)
		var near := _feedback_fx_near(hidden_at, 1.5)
		_check(
			not _dummy.is_alive() and _dummy.zone_death and not seen_at_death[0] and near == 0,
			"躲在草裡玩家看不到的人死在圈外：不出溶解演出、也不爆開（死的那一刻看得到=%s，身邊特效 %d 個；全部：%s）" % [
				seen_at_death[0], near, _feedback_fx_names(),
			],
		)
		await _until(func() -> bool: return _dummy.is_alive(), _cfg.respawn_delay + 2.0)

	zone.lethal = false
	GameEvents.zone_killed.disconnect(on_zone_killed)
	_check(
		_gm.match_manager.is_running() and not _player.controls_locked,
		"縮圈測試沒把對戰打完（還在進行、玩家沒被鎖住），後面的測試才放得出招",
	)
	await _check_zone(0.0, full, Vector3.ZERO, "時間調回開場，安全區恢復全場")
	for character in _gm.characters:
		character.health.reset()
		character.invuln_left = 0.0
	await _settle()


## 草叢與隱身：躲進去看不到、同一叢看得到、出手或被打現形、被跳斬壓平、之後長回來；AI 也看不到。
func _test_grass_stealth() -> void:
	_park_enemies()
	await _settle()
	var stealth := _gm.stealth
	var patches := _gm.arena.get_grass_patches()
	_check(patches.size() == 5, "場上有五叢草（實際 %d 叢）" % patches.size())
	var patch := patches[0]
	var center := patch.global_position
	var blades := patch.get_node(^"Blades") as Node3D
	# 前面的測試可能砸過這叢草，先等它長好。
	await _until(patch.conceals, _cfg.grass_regrow_time + 2.0)
	await _wait(0.6)
	# 旁觀的 AI：站在草叢外，離假人比離玩家近。用來看 AI 選目標，也當「草叢外的人」。
	var watcher := _gm.characters[2]
	var watcher_ai := _gm._find_ai_controller(watcher)
	var inside := center + Vector3(-0.5, 0, 0.5)
	var player_outside := center + Vector3(4.0, 0, 1.5)
	_ready_fighter(_player, player_outside)
	_ready_fighter(_dummy, center + Vector3(0, 0, 2.8))
	_ready_fighter(watcher, center + Vector3(-2.5, 0, -1.5))
	_gm.camera_rig.snap_to_target()
	await _frames(3)
	_check(
		stealth.can_see(_player, _dummy) and _dummy.visual.visible and not stealth.is_concealed(_dummy),
		"站在草叢外的人看得到",
	)
	watcher_ai._update_target(10.0)
	_check(watcher_ai._target == _dummy, "AI 把草叢外最近的人當目標")
	await _shot("32_grass_overview")

	# 草叢的範圍：裡面算在草裡，邊界外一點點就不算。圓形草叢半徑 grass_radius；
	# 平塗舊場景這叢佔 3x2 塊地板磚（左右各 1.85、前後各 1.23 公尺），下面這兩點一樣一個在裡面、一個在外面。
	var radius := _cfg.grass_radius
	var rim_inside := center + Vector3(-radius * 0.9, 0, 0)
	var rim_outside := center + Vector3(0, 0, radius + 0.3)
	_check(
		patch.contains(rim_inside) and not patch.contains(rim_outside),
		"草叢範圍：往左 %.2f 公尺算在草裡、往前 %.2f 公尺不算" % [radius * 0.9, radius + 0.3],
	)
	_place(_dummy, rim_outside)
	await _frames(3)
	_check(not stealth.is_concealed(_dummy), "站在草叢圓外一點點：不算隱身")
	_place(_dummy, rim_inside)
	await _frames(3)
	_check(stealth.is_concealed(_dummy) and not stealth.can_see(_player, _dummy), "站在草叢圓內靠邊的地方：隱身")
	_ready_fighter(_dummy, center + Vector3(0, 0, 2.8))
	await _frames(3)

	# 假人站進草叢。
	_place(_dummy, inside)
	await _frames(3)
	_check(
		patch.contains(_dummy.global_position) and stealth.is_concealed(_dummy) and not stealth.can_see(_player, _dummy),
		"假人站進草叢：隱身，玩家看不到（can_see 為 false）",
	)
	_check(not _dummy.visual.visible, "躲在草叢裡的人外觀藏起來")
	_check(
		not _dummy.visual.foot_ring().is_visible_in_tree() and not watcher.visual.foot_ring().is_visible_in_tree(),
		"躲在草裡看不到的敵人：腳下沒有圈（草叢外的敵人也不畫腳下圈）",
	)
	# 電腦關著的時候牠的時鐘不走，前面測試「玩家剛被別人打過」的紀錄不會過期，分散目標會讓牠改挑別人，所以先清掉。
	watcher_ai._attacked_by.clear()
	watcher_ai._last_slash_at.clear()
	watcher_ai._update_target(0.0)
	_check(watcher_ai._target == _player, "AI 的目標躲進草叢就放掉，改追看得到的人")
	# 玩家剛被兩個人打過：可以改挑別人（分散目標），但不准挑躲著的那個。
	var bystander := _gm.characters[3]
	watcher_ai._attacked_by[_player] = {_dummy: watcher_ai._clock, bystander: watcher_ai._clock}
	watcher_ai._target = _dummy
	watcher_ai._update_target(0.0)
	_check(
		watcher_ai._target == bystander,
		"AI 的目標躲進草叢、玩家又剛被兩個人打過：改挑旁邊那個，還是不追躲著的",
	)
	watcher_ai._attacked_by.clear()
	watcher_ai._update_target(10.0)
	_check(watcher_ai._target == _player, "AI 重新挑目標時跳過躲在草叢裡的人")
	await _wait(0.2)
	await _shot("33_grass_enemy_hidden")

	# 躲在草裡的人：撿書不爆星星，才不會洩漏位置。看得到的人照常。（死在圈外不出演出在縮圈測試裡驗）
	# 先等前面留下的特效播完，不然它中途消失會被算成少一個。
	await _until(func() -> bool: return _count_vfx(_gm.feedback) == 0, 3.0)
	var stars_before := _count_vfx(_gm.feedback)
	_gm.book_spawner.spawn_at(SkillBook.Type.SHOCK, _dummy.global_position)
	await _until(func() -> bool: return _dummy.inventory.has_book(SkillBook.Type.SHOCK), 2.0)
	var hidden_stars := _count_vfx(_gm.feedback) - stars_before
	_gm.book_spawner.spawn_at(SkillBook.Type.SHOCK, watcher.global_position)
	await _until(func() -> bool: return watcher.inventory.has_book(SkillBook.Type.SHOCK), 2.0)
	var shown_stars := _count_vfx(_gm.feedback) - stars_before - hidden_stars
	_check(
		_dummy.inventory.has_book(SkillBook.Type.SHOCK) and hidden_stars == 0 and shown_stars == 1,
		"撿書：躲在草裡的人撿到不爆星星，看得到的人照爆（%d／%d）" % [hidden_stars, shown_stars],
	)
	_dummy.inventory.clear()
	watcher.inventory.clear()
	_dummy.health.reset()
	watcher.health.reset()

	# 玩家用鍵盤從右邊走進同一叢。
	_place(_player, center + Vector3(2.8, 0, -0.3))
	await _frames(3)
	_key(KEY_A, true)
	await _until(func() -> bool: return stealth.can_see(_player, _dummy), 2.0)
	_key(KEY_A, false)
	await _wait(0.3)
	_check(
		patch.contains(_player.global_position) and stealth.can_see(_player, _dummy) and _dummy.visual.visible,
		"玩家走進同一叢草：看得到裡面的人",
	)
	_check(
		stealth.is_concealed(_player) and _player.visual.visible and not stealth.can_see(watcher, _player),
		"玩家自己在草裡：算隱身（草叢外的人看不到他），自己照樣看得到自己",
	)
	_check(
		_player.visual.foot_ring().is_visible_in_tree() and not _dummy.visual.foot_ring().is_visible_in_tree(),
		"自己躲草：自己腳下的標記照樣看得到，同一叢草裡的敵人不畫腳下圈",
	)
	_check(
		stealth.is_concealed(_dummy) and not stealth.can_see(watcher, _dummy),
		"同一叢草裡互相看得到，草叢外的人還是看不到",
	)
	_check(
		is_equal_approx(_player.visual.ghost_amount(), 1.0) and is_equal_approx(_dummy.visual.ghost_amount(), 1.0)
		and is_zero_approx(watcher.visual.ghost_amount()),
		"躲在草裡：自己與同一叢草裡的人身體變半透明，草叢外的人照舊實心",
	)
	await _shot("34_grass_same_patch")

	# 假人在草裡出手 → 現形。落點選在遠處，不壓到任何草叢。
	_place(_player, player_outside)
	await _frames(3)
	_check(not stealth.can_see(_player, _dummy), "玩家走出草叢：又看不到裡面的人")
	var cast_at := _game_clock
	_cast(_dummy, inside + Vector3(0, 0, 6.5))
	await _frames(2)
	_check(
		_dummy.state == SlimeCharacter.State.WINDUP and patch.contains(_dummy.global_position)
		and stealth.can_see(_player, _dummy) and _dummy.visual.visible,
		"在草裡出手：一放開就現形",
	)
	await _shot("35_grass_reveal_on_cast")
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.FREE, 3.0)
	_place(_dummy, inside)
	await _frames(3)
	_check(patch.conceals() and stealth.can_see(_player, _dummy), "現形期間回到草裡也藏不住")
	await _until(func() -> bool: return not stealth.can_see(_player, _dummy), _cfg.grass_reveal_time + 1.5)
	var revealed_for := _game_clock - cast_at
	_check(
		absf(revealed_for - _cfg.grass_reveal_time) < 0.15,
		"出手後現形 %.2f 秒（設定 %.1f），時間到又隱身" % [revealed_for, _cfg.grass_reveal_time],
	)

	# 被打 → 現形。假人站在草叢靠邊的地方，玩家砸在草叢外面，落點圈掃到他但不壓到草叢。
	_ready_fighter(_dummy, center + Vector3(1.6, 0, 0))
	_ready_fighter(_player, center + Vector3(6.0, 0, -1.0))
	_gm.camera_rig.snap_to_target()
	await _frames(3)
	var hidden_before_hit := not stealth.can_see(_player, _dummy)
	_cast(_player, center + Vector3(1.6 + _cfg.slash_radius, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	await _frames(2)
	_check(
		hidden_before_hit and _dummy.health.hp == _cfg.max_hp - _cfg.slash_damage
		and patch.conceals() and patch.contains(_dummy.global_position)
		and stealth.can_see(_player, _dummy) and _dummy.visual.visible,
		"在草裡被打：現形（草叢沒被壓平，血量 %d）" % _dummy.health.hp,
	)
	await _shot("36_grass_reveal_on_hit")
	await _settle()

	# 跳斬落在草叢上 → 壓平。假人站在草叢另一側打不到的地方，確認是「草被壓平」讓他藏不住。
	var regrow_setting := _cfg.grass_regrow_time
	var quick_regrow := 2.0
	_cfg.grass_regrow_time = quick_regrow
	_ready_fighter(_dummy, center + Vector3(-1.5, 0, 0))
	_ready_fighter(_player, center + Vector3(6.5, 0, 1.0))
	_gm.camera_rig.snap_to_target()
	await _until(func() -> bool: return not stealth.can_see(_player, _dummy), _cfg.grass_reveal_time + 1.0)
	_check(
		not stealth.can_see(_player, _dummy) and is_equal_approx(blades.scale.y, 1.0),
		"壓平之前：草是立著的，裡面的人看不到",
	)
	_cast(_player, center + Vector3(2.2, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	var flattened_at := _game_clock
	await _frames(2)
	_check(
		not patch.conceals() and blades.scale.y < 0.2,
		"跳斬落在草叢上：草被壓平（高度剩 %.2f）" % blades.scale.y,
	)
	_check(
		_dummy.health.hp == _cfg.max_hp and patch.contains(_dummy.global_position)
		and not stealth.is_concealed(_dummy) and stealth.can_see(_player, _dummy) and _dummy.visual.visible,
		"草叢被壓平：裡面的人沒被打到也藏不住",
	)
	await _wait(0.25)
	await _shot("37_grass_flattened")
	await _until(patch.conceals, quick_regrow + 2.0)
	var flat_for := _game_clock - flattened_at
	_cfg.grass_regrow_time = regrow_setting
	_check(
		patch.conceals() and absf(flat_for - quick_regrow) < 0.15,
		"草叢被壓平 %.2f 秒後長回來（暫時設成 %.1f 秒）" % [flat_for, quick_regrow],
	)
	await _wait(0.6)
	_check(
		is_equal_approx(blades.scale.y, 1.0) and not stealth.can_see(_player, _dummy) and not _dummy.visual.visible,
		"草長回來之後又能藏人",
	)
	await _shot("38_grass_regrown")

	for character in _gm.characters:
		character.health.reset()
	await _settle()


## 可破壞木箱（第四版）：擋路、跳斬落點圈打到就碎、碎了原地浮出問號箱、過一陣子長回來、AI 會繞。
## 在「書和道具都有」模式下跑（木箱碎了才會出問號箱）。
func _test_crates() -> void:
	_park_enemies()
	await _settle()
	var crates := _gm.arena.get_crates()
	# 場上沒有木箱（Arena.CRATE_CELLS 是空的）：這組測不了，只確認真的一個都沒有。把格子填回去，下面的測試就自動恢復。
	if Arena.CRATE_CELLS.is_empty():
		_check(
			crates.is_empty() and get_tree().get_nodes_in_group(Crate.GROUP).is_empty(),
			"場上沒有木箱（多米 2026-12-20 拿掉）",
		)
		return
	_check(crates.size() >= 6 and crates.size() <= 10, "場上有 6～10 個木箱（實際 %d 個）" % crates.size())
	var spawn_clear := true
	for point in _gm.arena.get_spawn_points():
		if Crate.blocks(get_tree(), point, _cfg.body_radius + 0.3):
			spawn_clear = false
	_check(spawn_clear, "木箱不擋出生點")
	# 左邊中段那個單獨的木箱：右邊是空地。16 公尺場地上前面幾項的跳斬會順手把它打碎（碎箱上的問號箱還擋著它長回來），先全部還原。
	await _reset_crates()
	var crate := crates[0]
	var at := crate.global_position
	_player.items.clear()

	# 擋路：玩家從右邊往左走，撞到箱子就停住。
	_ready_fighter(_player, at + Vector3(2.2, 0, 0))
	_gm.camera_rig.snap_to_target()
	await _frames(3)
	_key(KEY_A, true)
	await _wait(1.0)
	_key(KEY_A, false)
	var stop_x := _player.global_position.x - at.x
	_check(
		stop_x >= crate.half_extent() + _cfg.body_radius - 0.08,
		"木箱擋路：玩家往木箱走被擋在外面（離箱子中心 %.2f 公尺）" % stop_x,
	)
	await _shot("63_crate_blocks")

	# AI 繞路：往木箱正中間走的方向會被改成往側邊繞。
	var ai := _gm._find_ai_controller(_gm.characters[1])
	_place(_gm.characters[1], at + Vector3(-2.0, 0, 0.05))
	var steered: Vector3 = ai._steer_around_crates(Vector3.RIGHT)
	_check(
		steered.length() > 0.9 and steered.dot(Vector3.RIGHT) < 0.6,
		"AI 繞木箱：正對著木箱走會往側邊繞（方向 %s）" % steered,
	)
	_park_enemies()

	# 跳斬：落點在箱子旁邊（圈碰到箱子），箱子碎掉、原地浮出問號箱。
	var respawn_setting := _cfg.crate_respawn_time
	_cfg.crate_respawn_time = 1.5
	# 右邊兩格外還有一個木箱，從右前方的空地出手。
	var side_spot := at + Vector3(2.4, 0, 1.6)
	_ready_fighter(_player, side_spot)
	_gm.camera_rig.snap_to_target()
	await _frames(3)
	_cast(_player, at + Vector3(1.8, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	await _frames(2)
	var dropped: ItemBox = null
	for box in get_tree().get_nodes_in_group(ItemBox.GROUP):
		if (box as ItemBox).global_position.distance_to(at) < 0.3:
			dropped = box
	_check(not crate.is_standing(), "跳斬落點圈打到木箱：木箱碎掉")
	_check(dropped != null, "木箱碎掉後原地浮出問號箱")
	await _wait(0.3)
	await _shot("64_crate_smashed")

	# 碎掉後走得過去（碰撞關掉）。身上先塞一個道具，走過問號箱才不會把它撿走（後面要測長回來）。
	_player.items.give(PowerItem.Type.SHIELD)
	_place(_player, at + Vector3(1.8, 0, 0))
	await _frames(2)
	_key(KEY_A, true)
	await _until(func() -> bool: return _player.global_position.x < at.x - 0.5, 1.5)
	_key(KEY_A, false)
	_check(_player.global_position.x < at.x - 0.5, "木箱碎掉後原地走得過去")
	_player.items.clear()

	# 長回來：原地有問號箱就先不長，問號箱拿走才長。
	_place(_player, side_spot)
	await _wait(_cfg.crate_respawn_time + 0.3)
	_check(not crate.is_standing(), "原地還有問號箱：木箱先不長回來")
	if dropped != null and is_instance_valid(dropped):
		dropped.queue_free()
	await _until(crate.is_standing, 2.0)
	_check(crate.is_standing(), "問號箱拿走後木箱長回來")
	_cfg.crate_respawn_time = respawn_setting
	await _wait(0.4)
	await _shot("65_crate_respawned")
	for box in get_tree().get_nodes_in_group(ItemBox.GROUP):
		box.queue_free()
	_player.items.clear()
	await _settle()


## 瞄準圈的顏色：放得出來是奶油白；復活無敵中放不出來，要跟冷卻中一樣換冷卻色（卡通灰、平塗牆的亮面米灰）。
func _test_aim_color_invulnerable() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-4, 0, 1))
	_gm.camera_rig.snap_to_target()
	await _frames(3)
	var ring := _gm.get_node(^"AimIndicator/TargetRing") as GroundRing
	var target := Vector3(0, 0, -1)
	_mouse_button(true, _screen_of(target))
	await _hold_mouse(target, 4)
	var ready_color: Color = ring.material.get_shader_parameter(&"ring_color")
	_player.invuln_left = 5.0
	await _hold_mouse(target, 4)
	var blocked_color: Color = ring.material.get_shader_parameter(&"ring_color")
	_check(
		_player.slash.is_aiming and _player.slash.is_ready()
		and ready_color.is_equal_approx(Color(AimIndicator.ready_color(), ready_color.a))
		and blocked_color.is_equal_approx(Color(AimIndicator.cooldown_color(), blocked_color.a)),
		"瞄準圈：放得出來是奶油白，復活無敵中（冷卻已好）換冷卻色",
	)
	await _shot("39_aim_invulnerable")
	# 無敵中放開不會跳出去，順便把瞄準收掉。
	_mouse_button(false, _screen_of(target))
	await _frames(3)
	_player.invuln_left = 0.0
	await _settle()


## 預備跳（瞄準、蓄勢）：自己和敵人的身體都維持原本形狀，不拉長、不壓扁、不往後退；臉朝著要跳的方向；離地才開始拉長，中間不跳格。
## 地上只有落點圈，半徑等於攻擊圈；冷卻中圈變虛線。敵人砸過來：地上整片紅、中間影子越來越大。
func _test_aim_keeps_shape() -> void:
	_park_enemies()
	await _settle()
	# 等上一項的落地震波散掉，截圖才乾淨。
	await _wait(0.6)
	_ready_fighter(_player, Vector3(-3, 0, 1.5))
	_gm.camera_rig.snap_to_target()
	await _frames(3)
	var indicator := _gm.get_node(^"AimIndicator") as AimIndicator
	var ring := indicator.get_node(^"TargetRing") as GroundRing
	var start := _player.global_position

	_mouse_button(true, _screen_of(start + Vector3(2.5, 0, 0)))
	var near := await _watch_aim_shape(start + Vector3(2.5, 0, 0), 0.3)
	await _shot("60_aim_near")
	var far := await _watch_aim_shape(start + Vector3(12, 0, 0), 0.35)
	_check(
		_player.slash.is_aiming and maxf(near.x, far.x) < SHAPE_TOLERANCE and maxf(near.y, far.y) < SHAPE_SHIFT_TOLERANCE,
		"瞄準時身體形狀不變：近的落點差 %.2f、拉到底差 %.2f，身體偏離腳下 %.2f 公尺" % [near.x, far.x, maxf(near.y, far.y)],
	)
	var body_forward := (_player.visual.get_node(YAW_PATH) as Node3D).global_basis.z.normalized()
	_check(body_forward.dot(Vector3.RIGHT) > 0.98, "瞄準時史萊姆朝著落點的方向（%.2f）" % body_forward.dot(Vector3.RIGHT))
	_check(
		absf(ring.global_position.x - (start.x + _cfg.slash_max_range)) < 0.05,
		"落點圈跟著手指，拉到底停在最遠射程（離自己 %.2f 公尺）" % (ring.global_position.x - start.x),
	)
	_check(
		ring.is_visible_in_tree() and is_equal_approx(ring.scale.x, _player.slash_radius()),
		"落點圈半徑 %.2f 等於攻擊圈 %.2f" % [ring.scale.x, _player.slash_radius()],
	)
	await _shot("61_aim_far")

	# 頭上的名字：每一隻都在畫面裡（假人有停在場地最上緣的）。
	var overlay := _gm.hud.find_child("WorldOverlay", true, false) as WorldOverlay
	var name_top := INF
	for character in _gm.characters:
		name_top = minf(name_top, overlay.bar_anchor(character).y - WorldOverlay.BAR_SIZE.y - 6.0 - WorldOverlay.NAME_FONT_SIZE)
	_check(name_top >= 0.0, "頭上的名字都沒被畫面上緣切掉（最高的離上緣 %.0f 像素）" % name_top)

	# 冷卻中：圈變虛線，身體一樣不變形。
	_player.slash.cooldown_left = 2.0
	var cooling := await _watch_aim_shape(start + Vector3(12, 0, 0), 0.2)
	var dashes: float = ring.material.get_shader_parameter(&"dash_count")
	_check(cooling.x < SHAPE_TOLERANCE and dashes > 0.0, "冷卻中：身體形狀不變，落點圈變虛線")
	await _shot("61b_aim_cooldown")
	_player.slash.cooldown_left = 0.0

	# 放開：蓄勢那一下也不變形，離地後才拉長；地上只留自己的落點圈。
	await _hold_mouse(start + Vector3(5, 0, 0), 2)
	_mouse_button(false, _screen_of(start + Vector3(5, 0, 0)))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.WINDUP, 1.0)
	_check_cast_shape("自己", await _watch_cast_shape(_player))
	_check(not indicator.visible, "放開後瞄準提示收掉")
	await _settle()

	# 敵人砸過來：影子先到。
	_ready_fighter(_player, Vector3(-3, 0, 1.5))
	_ready_fighter(_dummy, Vector3(1.5, 0, 0))
	_player.invuln_left = 100.0
	_gm.camera_rig.snap_to_target()
	await _frames(2)
	_cast(_dummy, Vector3(-3, 0, 0.5))
	await _frames(2)
	var marker: LandingMarker = null
	for node in _gm.find_children("*", "LandingMarker", true, false):
		marker = node as LandingMarker
	_check(marker != null, "敵人出招：地上有落點警告")
	if marker != null:
		var shadow := marker.get_node(^"Shadow") as GroundRing
		var area := marker.get_node(^"Area") as GroundRing
		var small := shadow.scale.x
		_check_cast_shape("敵人", await _watch_cast_shape(_dummy))
		await _until(func() -> bool: return not is_instance_valid(marker) or _dummy.slash.cast_progress() > 0.6, 1.0)
		_check(
			is_instance_valid(marker) and is_equal_approx(area.scale.x, _dummy.slash.cast_radius()) and shadow.scale.x > small * 1.5,
			"敵人的影子越來越大（%.2f → %.2f），紅色範圍等於攻擊圈" % [small, shadow.scale.x if is_instance_valid(marker) else 0.0],
		)
		await _shot("62a_enemy_shadow")
	await _settle()
	_player.invuln_left = 0.0


## 身體現在離原形多遠：x 是長寬高跟 1 倍差最多的那一個，y 是身體中心離腳下的水平距離（公尺）。
func _shape_off(character: SlimeCharacter) -> Vector2:
	var size := (character.visual.get_node(SQUASH_PATH) as Node3D).global_basis.get_scale()
	var off := (size - Vector3.ONE).abs()
	var shift := (character.visual.get_node(SPIN_PATH) as Node3D).global_position - character.global_position
	return Vector2(maxf(off.x, maxf(off.y, off.z)), Vector2(shift.x, shift.z).length())


## 滑鼠按著 world_point 幾秒，逐幀看自己的身體，回傳離原形最遠的時候（見 _shape_off）。
func _watch_aim_shape(world_point: Vector3, seconds: float) -> Vector2:
	var worst := Vector2.ZERO
	var until := _game_clock + seconds
	while _game_clock < until:
		await _hold_mouse(world_point, 1)
		worst = worst.max(_shape_off(_player))
	return worst


## 從蓄勢看到離地沒多久，逐幀記身體形狀。回傳：off 蓄勢時離原形最遠的時候（見 _shape_off）、frames 蓄勢看了幾幀、
## rate 高矮變最快的時候（每秒幾倍）、tallest 離地後拉到多長。
func _watch_cast_shape(character: SlimeCharacter) -> Dictionary:
	var squash := character.visual.get_node(SQUASH_PATH) as Node3D
	var result := {"off": Vector2.ZERO, "frames": 0, "rate": 0.0, "tallest": 0.0}
	var last_tall := squash.global_basis.get_scale().y
	var last_clock := _game_clock
	while character.slash.is_casting() and (character.state == SlimeCharacter.State.WINDUP or character.slash.air_progress() < 0.4):
		await get_tree().process_frame
		var tall := squash.global_basis.get_scale().y
		if _game_clock > last_clock:
			result["rate"] = maxf(result["rate"], absf(tall - last_tall) / (_game_clock - last_clock))
		last_tall = tall
		last_clock = _game_clock
		if character.state == SlimeCharacter.State.WINDUP:
			result["off"] = (result["off"] as Vector2).max(_shape_off(character))
			result["frames"] += 1
		else:
			result["tallest"] = maxf(result["tallest"], tall)
	return result


func _check_cast_shape(who: String, shape: Dictionary) -> void:
	var off: Vector2 = shape["off"]
	_check(
		shape["frames"] > 0 and off.x < SHAPE_TOLERANCE and off.y < SHAPE_SHIFT_TOLERANCE,
		"%s蓄勢時身體形狀不變（看了 %d 幀，最多差 %.2f、偏 %.2f 公尺）" % [who, shape["frames"], off.x, off.y],
	)
	_check(
		shape["tallest"] > 1.25 and shape["rate"] < SHAPE_MAX_RATE,
		"%s離地後才拉長（%.2f 倍），中間沒有跳格（最快每秒變 %.1f 倍）" % [who, shape["tallest"], shape["rate"]],
	)


## 鏡頭稍微跟著自己：場中央附近小碎步不動；站到四個角偏到上限、自己整隻都在畫面裡；
## 換位置（走路、復活）是滑過去不是跳過去；決勝特寫從現在的位置推出去，也不會跳一下。
func _test_camera_follow() -> void:
	_park_enemies()
	await _settle()
	var rig := _gm.camera_rig
	_ready_fighter(_player, Vector3.ZERO)
	rig.snap_to_target()
	var rest := rig.position
	var drift := 0.0
	for step: Vector3 in [Vector3(0.8, 0, 0), Vector3(-0.8, 0, 0.8), Vector3(0, 0, -0.8), Vector3.ZERO]:
		_place(_player, step)
		await _wait(0.15)
		drift = maxf(drift, rig.position.distance_to(rest))
	_check(drift < 0.01, "場中央附近小碎步：鏡頭不動（最多動 %.3f 公尺）" % drift)

	var wall := _cfg.arena_half_size - _cfg.body_radius
	var view := get_viewport().get_visible_rect()
	var reaches_limit := true
	var in_view := true
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_place(_player, Vector3(corner.x * wall, 0, corner.y * wall))
		await _wait(1.0)
		var depth := _cfg.camera_follow_down if corner.y > 0.0 else _cfg.camera_follow_up
		var wanted := rest + Vector3(corner.x * _cfg.camera_follow_side, 0, corner.y * depth)
		reaches_limit = reaches_limit and rig.position.distance_to(wanted) < 0.05
		var middle := _player.global_position + Vector3.UP * _cfg.body_radius
		for offset: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN]:
			in_view = in_view and view.has_point(rig.camera.unproject_position(middle + rig.camera.global_basis * offset * _cfg.body_radius))
	_check(reaches_limit, "走到四個角：鏡頭偏到上限（左右 %.1f、上 %.1f、下 %.1f 公尺）" % [_cfg.camera_follow_side, _cfg.camera_follow_up, _cfg.camera_follow_down])
	_check(in_view, "站在四個角：自己整隻都在畫面裡")

	# 從右下角一下子換到左上角（復活就是這樣），鏡頭滑過去，不超過最快速度。
	var from := rig.position
	_place(_player, Vector3(-wall, 0, -wall))
	var fastest := 0.0
	var last := from
	var last_clock := _game_clock
	var until := _game_clock + 1.5
	while _game_clock < until:
		await get_tree().process_frame
		if _game_clock > last_clock:
			fastest = maxf(fastest, rig.position.distance_to(last) / (_game_clock - last_clock))
		last = rig.position
		last_clock = _game_clock
	var whole := from.distance_to(rig.position)
	_check(
		whole > 5.0 and fastest < _cfg.camera_follow_max_speed * 1.1,
		"換到對面角落：鏡頭滑過去，沒有瞬間跳（全程 %.1f 公尺，最快每秒 %.1f 公尺）" % [whole, fastest],
	)

	# 鏡頭還在半路上就開始決勝特寫。
	_place(_player, Vector3(wall, 0, wall))
	await _wait(0.1)
	last = rig.position
	last_clock = _game_clock
	rig.set_finale_focus(Vector3.ZERO, 0.001, _cfg.finale_zoom)
	await _frames(2)
	var speed := rig.position.distance_to(last) / maxf(_game_clock - last_clock, 0.0001)
	_check(speed < _cfg.camera_follow_max_speed * 1.1, "鏡頭還在移動時開始決勝特寫：從現在的位置推出去（每秒 %.1f 公尺）" % speed)
	rig.set_finale_focus(Vector3.ZERO, 0.0, 1.0)
	await _settle()


## 時間下面那行提示蓋到自己時淡掉、離開淡回來；只有敵人在那裡不淡；時間牌一直是實心的。
func _test_notice_fade() -> void:
	_park_enemies()
	await _settle()
	var top := -(_cfg.arena_half_size - _cfg.body_radius)
	var goal := GameHUD.JELLY_GOAL_TEXT % [_cfg.jelly_crown_target, roundi(_cfg.jelly_crown_hold)]
	_gm.hud._show_notice(goal, UiStyle.TEXT_LIGHT, 30.0)
	_ready_fighter(_player, Vector3(0, 0, 3))
	_place(_dummy, Vector3(0, 0, top))
	_gm.camera_rig.snap_to_target()
	await _wait(0.4)
	_check(_notice_alpha() > 0.99, "提示那行：只有敵人在下面時不淡（%.2f）" % _notice_alpha())

	_place(_dummy, Vector3(6, 0, 6))
	for spot: Array in [["上緣中間", 0.0], ["左上角", top], ["右上角", -top]]:
		_place(_player, Vector3(spot[1], 0, top))
		_gm.camera_rig.snap_to_target()
		await _frames(2)
		var first := _notice_alpha()
		await _wait(0.3)
		_check(
			first > 0.3 and absf(_notice_alpha() - 0.25) < 0.02 and is_equal_approx(_hud_timer_alpha(), 1.0),
			"自己站在%s：提示那行平順淡到四分之一（%.2f → %.2f），時間牌不變" % [spot[0], first, _notice_alpha()],
		)
		_place(_player, Vector3(0, 0, 3))
		_gm.camera_rig.snap_to_target()
		await _wait(0.3)
		_check(_notice_alpha() > 0.99, "離開%s：提示淡回來（%.2f）" % [spot[0], _notice_alpha()])
	_gm.hud._notice_left = 0.0
	await _settle()


## 時間下面那行提示在畫面上實際多不透明（一路乘上去）。
func _notice_alpha() -> float:
	return _shown_alpha(_hud_label("Notice"))


func _hud_timer_alpha() -> float:
	return _shown_alpha(_gm.hud._timer_label)


func _shown_alpha(item: CanvasItem) -> float:
	var alpha := item.self_modulate.a
	var node: Node = item
	while node is CanvasItem:
		alpha *= (node as CanvasItem).modulate.a
		node = node.get_parent()
	return alpha


## 腳下的圈：只有自己有（奶油白圓盤加外環、深色描邊，不是四個角色色），貼在地上、比身體大一圈；跳起來時留在地上跟著走。
## 敵人的圈節點還在但不顯示（2026-12-22 多米：顯示再精簡、自己要找得到）。
func _test_foot_rings() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-2, 0, 1))
	_ready_fighter(_dummy, Vector3(1.5, 0, 0.5))
	_gm.camera_rig.snap_to_target()
	await _frames(3)
	var own := _player.visual.foot_ring()
	var own_color: Color = own.material.get_shader_parameter(&"ring_color")
	var own_fill: Color = own.material.get_shader_parameter(&"fill_color")
	var own_outline := own.get_node_or_null(^"Outline") as GroundRing
	var outline_color: Color = own_outline.material.get_shader_parameter(&"ring_color") if own_outline != null else Color.TRANSPARENT
	var not_body_color := true
	for tones: Array in FlatPalette.SLIME_TONES:
		not_body_color = not_body_color and not tones.has(own_color)
	var own_ok := (
		own.is_visible_in_tree() and own_color == FlatPalette.CREAM and not_body_color
		and own_fill.a > 0.2 and own_fill.a < 0.5
		and own_outline != null and own_outline.is_visible_in_tree() and outline_color == FlatPalette.INK
	)
	var enemies_ok := true
	for character in _gm.characters:
		if character == _player:
			continue
		var ring := character.visual.foot_ring()
		enemies_ok = enemies_ok and ring != null and not ring.is_visible_in_tree()
	_check(own_ok and enemies_ok, "腳下的圈：只有自己有（奶油白外環與圓盤、深色描邊，不是角色色），敵人的圈節點在但不顯示")
	_check(
		own.global_position.y < 0.1 and own.scale.x > _cfg.body_radius,
		"腳下的圈貼在地上（離地 %.2f）、比身體大一圈（半徑 %.2f）" % [own.global_position.y, own.scale.x],
	)
	await _shot("62_foot_rings")

	# 跳起來：圈留在地上，跟著人水平移動。
	_cast(_player, Vector3(-2, 0, -3))
	await _until(func() -> bool: return _player.visual_height > 1.5, 1.5)
	var flat_offset := Vector2(own.global_position.x - _player.global_position.x, own.global_position.z - _player.global_position.z)
	_check(
		own.is_visible_in_tree() and own.global_position.y < 0.1 and flat_offset.length() < 0.01,
		"跳起來時腳下的圈留在地上、跟著人走",
	)
	await _settle()


## 擊飛方向偏向場地邊緣：不管落點在被打的人哪一側，主要都往場地外側彈（可以把人打出安全區）。
func _test_knockback_toward_edge() -> void:
	# 預設是 0（從落點往外推）。這裡暫時開到 0.8 驗證這個選項本身還能用，結尾還原。
	var saved_edge_bias := _cfg.knockback_edge_bias
	_cfg.knockback_edge_bias = 0.8
	# 這項只看方向：關掉受傷倍率，飛的距離固定，才不會撞牆後沿牆滑走。
	var saved_hurt_bonus := _cfg.knockback_hurt_bonus
	_cfg.knockback_hurt_bonus = 0.0
	_park_enemies()
	await _settle()
	var stand := Vector3(_cfg.arena_half_size * 0.4, 0, 0)
	# 16 公尺場地：站點離牆不到一次擊飛的距離，撞牆後會沿牆滑走、方向就看不準。
	# 這項只看方向，擊飛距離暫時縮到撞不到牆（站點到牆邊的 8 成），結尾還原。
	var saved_kb_distance := _cfg.knockback_distance
	_cfg.knockback_distance = minf(saved_kb_distance, (_cfg.arena_half_size - _cfg.body_radius - stand.x) * 0.8)

	# 落點在假人正北：舊做法會往 +Z 推，現在主要往 +X（場地邊緣）。
	_ready_fighter(_player, Vector3(0, 0, 1))
	_ready_fighter(_dummy, stand)
	_gm.camera_rig.snap_to_target()
	await _frames(3)
	_cast(_player, stand + Vector3(0, 0, -0.8))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	var hit_first := _dummy.health.hp == _cfg.max_hp - _cfg.slash_damage
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.KNOCKBACK, 1.0)
	await _wait(0.15)
	await _shot("40_knockback_toward_edge")
	await _settle()
	var side_push := _dummy.global_position - stand
	_check(
		hit_first and side_push.x > absf(side_push.z) * 2.0,
		"擊飛偏向場地邊緣：落點在正北，人主要往外側彈（位移 x %.1f、z %.1f）" % [side_push.x, side_push.z],
	)

	# 落點在假人外側：舊做法會往場地中心推，現在照樣往 +X。
	_ready_fighter(_player, Vector3(0, 0, 1))
	_ready_fighter(_dummy, stand)
	await _frames(3)
	_cast(_player, stand + Vector3(0.8, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	var hit_second := _dummy.health.hp == _cfg.max_hp - _cfg.slash_damage
	await _settle()
	var outer_push := _dummy.global_position - stand
	_check(
		hit_second and outer_push.x > 0.0,
		"擊飛偏向場地邊緣：落點在人的外側，還是往外彈不往中心（位移 x %.1f、z %.1f）" % [outer_push.x, outer_push.z],
	)
	for character in _gm.characters:
		character.health.reset()
	await _settle()
	_cfg.knockback_edge_bias = saved_edge_bias
	_cfg.knockback_hurt_bonus = saved_hurt_bonus
	_cfg.knockback_distance = saved_kb_distance


## 受傷越重擊飛越遠：同一招（跳斬，傷害暫時調成 0，被打前後血量才一樣）打滿血與半血的人，
## 半血的人飛的距離約是滿血的 1.5 倍（加成 1.0 時）。擊飛路線（z = 0 往 +X）上沒有木箱。
func _test_knockback_hurt_scaling() -> void:
	var saved_damage := _cfg.slash_damage
	_cfg.slash_damage = 0
	_park_enemies()
	await _settle()
	var full := await _knockback_travel(_cfg.max_hp, "")
	var half := await _knockback_travel(_cfg.max_hp / 2, "63_knockback_half_hp")
	_cfg.slash_damage = saved_damage
	var expected := Knockback.hurt_multiplier(0.5)
	var ratio := half / maxf(full, 0.001)
	_check(
		absf(full - _cfg.knockback_distance) < 0.5,
		"受傷越重飛越遠：滿血被打飛 %.1f 公尺（設定 %.1f）" % [full, _cfg.knockback_distance],
	)
	_check(
		absf(ratio - expected) < 0.12,
		"受傷越重飛越遠：半血被打飛 %.1f 公尺，是滿血的 %.2f 倍（應為 %.2f）" % [half, ratio, expected],
	)
	var bonus := _cfg.knockback_hurt_bonus
	_check(
		is_equal_approx(Knockback.hurt_multiplier(1.0), 1.0)
		and is_equal_approx(Knockback.hurt_multiplier(0.5), 1.0 + bonus * 0.5)
		and is_equal_approx(Knockback.hurt_multiplier(0.0), 1.0 + bonus),
		"受傷倍率公式：滿血 %.2f、半血 %.2f、沒血 %.2f 倍" % [
			Knockback.hurt_multiplier(1.0), Knockback.hurt_multiplier(0.5), Knockback.hurt_multiplier(0.0),
		],
	)
	for character in _gm.characters:
		character.health.reset()
	await _settle()


## 玩家從左邊跳斬，把站在場地左邊（離左牆 1.2 公尺）的假人往 +X 打飛，回傳假人飛了幾公尺。hp：被打前的血。
## shot_name 不是空的就在飛到一半時截圖。
func _knockback_travel(hp: int, shot_name: String) -> float:
	var stand := Vector3(-(_cfg.arena_half_size - 1.2), 0, 0)
	_ready_fighter(_player, stand + Vector3(-0.5, 0, 2.0))
	_ready_fighter(_dummy, stand)
	_dummy.health.hp = hp
	_gm.camera_rig.snap_to_target()
	await _frames(3)
	_cast(_player, stand - Vector3(0.8, 0, 0))
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.KNOCKBACK, 2.0)
	if not shot_name.is_empty():
		await _until(func() -> bool: return not _dummy.hit_stop.is_active(), 1.0)
		await _wait(0.2)
		await _shot(shot_name)
	await _until(func() -> bool: return _dummy.state != SlimeCharacter.State.KNOCKBACK, 3.0)
	return _dummy.global_position.x - stand.x


## 撿取模式：三種模式各自出不出技能書、問號箱，道具鈕顯不顯示。
func _test_pickup_modes() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(0, 0, 0))
	_gm.camera_rig.snap_to_target()
	var saved_mode := _cfg.pickup_mode
	var saved_book_interval := _cfg.book_spawn_interval
	var saved_item_interval := _cfg.item_spawn_interval
	# 出書、出箱的間隔暫時調很短，等一下下就看得出來會不會出。
	_cfg.book_spawn_interval = 0.15
	_cfg.item_spawn_interval = 0.15
	_gm.book_spawner.process_mode = Node.PROCESS_MODE_INHERIT
	_gm.item_spawner.process_mode = Node.PROCESS_MODE_INHERIT
	var modes := {
		GameConfig.PickupMode.BOOKS_ONLY: "只有技能書",
		GameConfig.PickupMode.BOTH: "書和道具都有",
		GameConfig.PickupMode.ITEMS_ONLY: "只有道具",
	}
	var shot_index := 41
	for mode: GameConfig.PickupMode in modes:
		await _clear_pickups()
		_cfg.pickup_mode = mode
		# 出書機、出箱機的倒數直接歸零（測試才不用等開場的第一次延遲）。
		_gm.book_spawner._spawn_left = 0.0
		_gm.item_spawner._spawn_left = 0.0
		await _wait(0.8)
		var books := get_tree().get_nodes_in_group(BookPickup.GROUP).size()
		var boxes := get_tree().get_nodes_in_group(ItemBox.GROUP).size()
		var label: String = modes[mode]
		_check(
			(books > 0) == _cfg.books_enabled() and (boxes > 0) == _cfg.items_enabled(),
			"撿取模式「%s」：技能書 %d 本、問號箱 %d 個" % [label, books, boxes],
		)
		_check(
			_gm.hud.item_button.visible == _cfg.items_enabled(),
			"撿取模式「%s」：道具鈕%s" % [label, "顯示" if _cfg.items_enabled() else "不顯示"],
		)
		await _shot("%d_pickup_mode_%d" % [shot_index, mode])
		shot_index += 1
	_set_match_clock_enabled(false)
	_cfg.book_spawn_interval = saved_book_interval
	_cfg.item_spawn_interval = saved_item_interval
	_cfg.pickup_mode = saved_mode
	await _clear_pickups()


## 抽道具：排名分檔正確，落後的人比較容易抽到強的（變大、彈簧）。
func _test_item_roll_weights() -> void:
	var saved_kills: Array[int] = []
	for character in _gm.characters:
		saved_kills.append(character.kills)
		character.kills = 1
	_check(PowerItem.band_for(_player) == PowerItem.Band.MIDDLE, "抽道具：大家同分時都算中段")
	_player.kills = 3
	_dummy.kills = 0
	_check(
		PowerItem.band_for(_player) == PowerItem.Band.LEADING
		and PowerItem.band_for(_dummy) == PowerItem.Band.TRAILING
		and PowerItem.band_for(_gm.characters[2]) == PowerItem.Band.MIDDLE,
		"抽道具：擊殺最多＝領先、最少＝落後、其他＝中段",
	)
	var rolls := 3000
	var strong := {PowerItem.Band.LEADING: 0, PowerItem.Band.TRAILING: 0}
	for band: PowerItem.Band in strong:
		for i in rolls:
			var type := PowerItem.roll(band)
			if type == PowerItem.Type.GROW or type == PowerItem.Type.SPRING:
				strong[band] += 1
	_check(
		strong[PowerItem.Band.TRAILING] > strong[PowerItem.Band.LEADING] * 2,
		"抽道具：落後的人抽到變大或彈簧 %d 次，領先的人 %d 次（各抽 %d 次）" % [
			strong[PowerItem.Band.TRAILING], strong[PowerItem.Band.LEADING], rolls,
		],
	)
	for i in _gm.characters.size():
		_gm.characters[i].kills = saved_kills[i]


## 撿問號箱：走過去撿到、箱子消失、道具鈕與橫幅顯示；身上有道具時走過去不撿，箱子留著。
func _test_item_box_pickup() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-3, 0, 2))
	_player.items.clear()
	_gm.camera_rig.snap_to_target()
	var box := _gm.item_spawner.spawn_at(Vector3(0, 0, 2))
	await _wait(0.5)
	_check(
		box.is_in_group(ItemBox.GROUP) and not _player.items.has_item(),
		"問號箱出現在地上，還沒走到不會撿到",
	)
	await _shot("44_item_box_on_ground")
	_key(KEY_D, true)
	await _until(func() -> bool: return _player.items.has_item(), 2.0)
	_key(KEY_D, false)
	_check(_player.items.has_item(), "走過去撿到問號箱，抽到道具")
	await _wait(0.3)
	_check(not is_instance_valid(box), "撿到後地上的問號箱消失")
	var held := _player.items.held as PowerItem.Type
	var notice := _hud_label("Notice")
	_check(
		_gm.hud.item_button.item_type == held
		and notice.visible and notice.text.begins_with(PowerItem.display_name(held)),
		"撿到時道具鈕顯示道具、小字寫有什麼用：%s" % notice.text,
	)
	_check_middle_clear("撿到道具")
	await _shot("45_item_picked_hud")

	# 身上有道具：再走過一個箱子，不會撿、箱子留著、道具沒變。
	var again := _gm.item_spawner.spawn_at(_player.global_position + Vector3(2.5, 0, 0))
	var closest := INF
	_key(KEY_D, true)
	var walk_until := _game_clock + 0.8
	while _game_clock < walk_until and is_instance_valid(again):
		closest = minf(closest, _player.flat_distance_to(again.global_position))
		await get_tree().process_frame
	_key(KEY_D, false)
	await _frames(3)
	_check(
		is_instance_valid(again) and closest < _cfg.item_pickup_radius * 0.5 and _player.items.held == held,
		"身上有道具時走過問號箱不會撿，箱子留著（最近走到 %.2f 公尺）" % closest,
	)
	_player.items.clear()
	await _clear_pickups()


## 果凍護盾：擋下一次跳斬（不扣血、不被擊飛），攻擊者被彈開；下一下照常被打；時間到消失；擋不住圈外即死。
func _test_item_shield() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(0, 0, 0))
	_ready_fighter(_dummy, Vector3(-3, 0, 0))
	_gm.camera_rig.snap_to_target()
	_player.items.give(PowerItem.Type.SHIELD)
	_check(_player.items.use() and _player.items.has_shield() and not _player.items.has_item(), "果凍護盾：用掉後開護盾、道具欄空了")
	await _frames(3)
	await _shot("46_shield_on")
	var land_at := _player.global_position + Vector3(-0.4, 0, 0)
	_cast(_dummy, land_at)
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.KNOCKBACK, 2.0)
	_check(
		_player.health.hp == _cfg.max_hp and not _player.items.has_shield()
		and _player.state == SlimeCharacter.State.FREE,
		"果凍護盾：擋下跳斬，不扣血、不被擊飛，護盾破掉（血量 %d）" % _player.health.hp,
	)
	await _wait(0.15)
	await _shot("47_shield_blocked")
	await _settle()
	var bounced := land_at.x - _dummy.global_position.x
	_check(
		bounced > _cfg.shield_bounce_distance * 0.8 and _dummy.health.hp == _cfg.max_hp,
		"果凍護盾：攻擊者被彈開 %.1f 公尺、自己不扣血" % bounced,
	)

	_ready_fighter(_dummy, Vector3(-3, 0, 0))
	_cast(_dummy, _player.global_position + Vector3(-0.4, 0, 0))
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.RECOVERY, 2.0)
	_check(_player.health.hp == _cfg.max_hp - _cfg.slash_damage, "果凍護盾：破掉之後下一下照常被打（血量 %d）" % _player.health.hp)
	await _settle()

	_ready_fighter(_player, Vector3(0, 0, 0))
	_player.items.give(PowerItem.Type.SHIELD)
	_player.items.use()
	_player.items.shield_left = 0.3
	await _wait(0.5)
	_check(not _player.items.has_shield(), "果凍護盾：時間到自己消失")
	_player.items.give(PowerItem.Type.SHIELD)
	_player.items.use()
	_player.die_in_zone()
	_check(not _player.is_alive() and _player.zone_death, "果凍護盾：擋不住圈外即死")
	await _until(func() -> bool: return _player.is_alive(), _cfg.respawn_delay + 2.0)
	_player.health.reset()
	await _settle()


## 彈簧：跳斬冷卻立刻歸零。
func _test_item_spring() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-3, 0, 0))
	_gm.camera_rig.snap_to_target()
	_cast(_player, Vector3(-1, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 3.0)
	var before := _player.slash.cooldown_left
	_player.items.give(PowerItem.Type.SPRING)
	_check(
		before > 2.0 and _player.items.use() and is_zero_approx(_player.slash.cooldown_left) and _player.can_slash(),
		"彈簧：冷卻剩 %.2f 秒時用掉，冷卻立刻歸零" % before,
	)
	_check(_cast(_player, Vector3(-3, 0, 0)), "彈簧：用完馬上放得出跳斬")
	await _settle()


## 黏液地雷：放在腳下，自己踩不會觸發；敵人踩到被黏住（定身）；沒人踩時間到消失。
func _test_item_mine() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-2, 0, 2))
	_ready_fighter(_dummy, Vector3(3, 0, 2))
	_gm.camera_rig.snap_to_target()
	_player.items.give(PowerItem.Type.MINE)
	_player.items.use()
	await _frames(2)
	var mines := get_tree().get_nodes_in_group(SlimeMine.GROUP)
	_check(mines.size() == 1 and (mines[0] as SlimeMine).placer == _player, "黏液地雷：放在腳下")
	await _wait(0.5)
	_check(
		_player.state == SlimeCharacter.State.FREE and is_instance_valid(mines[0]),
		"黏液地雷：放的人自己站在上面不會觸發",
	)
	await _shot("48_mine_placed")
	_place(_player, Vector3(-2, 0, -1.5))
	_dummy.move_input = Vector2(-1, 0)
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.STUNNED, 2.5)
	_dummy.move_input = Vector2.ZERO
	var stuck_at := _game_clock
	var stun := _dummy.stun_left()
	_check(
		_dummy.state == SlimeCharacter.State.STUNNED and absf(stun - _cfg.mine_root_time) < 0.1,
		"黏液地雷：敵人踩到被黏住 %.2f 秒（設定 %.1f）" % [stun, _cfg.mine_root_time],
	)
	await _frames(2)
	_check(get_tree().get_nodes_in_group(SlimeMine.GROUP).is_empty(), "黏液地雷：被踩到之後消失")
	await _wait(0.3)
	await _shot("49_mine_rooted")
	_dummy.move_input = Vector2(-1, 0)
	await _wait(0.3)
	var stuck_spot := _dummy.global_position
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.FREE, 3.0)
	var stuck_for := _game_clock - stuck_at
	_dummy.move_input = Vector2.ZERO
	_check(
		absf(stuck_for - _cfg.mine_root_time) < 0.15 and stuck_spot.distance_to(_dummy.global_position) < 0.3,
		"黏液地雷：黏住期間一直推也走不動，%.2f 秒後恢復" % stuck_for,
	)

	var saved_lifetime := _cfg.mine_lifetime
	_cfg.mine_lifetime = 0.5
	_player.items.give(PowerItem.Type.MINE)
	_player.items.use()
	await _frames(2)
	var placed := get_tree().get_nodes_in_group(SlimeMine.GROUP).size()
	await _wait(0.8)
	_check(
		placed == 1 and get_tree().get_nodes_in_group(SlimeMine.GROUP).is_empty(),
		"黏液地雷：沒人踩，時間到自己消失",
	)
	_cfg.mine_lifetime = saved_lifetime
	await _settle()


## 震地：半徑內站在地上的人被往外推開、不扣血；半徑外的人不受影響；自己不動。
func _test_item_quake() -> void:
	_park_enemies()
	await _settle()
	var far := _gm.characters[2]
	_ready_fighter(_player, Vector3(0, 0, 0))
	_ready_fighter(_dummy, Vector3(2.5, 0, 0))
	_ready_fighter(far, Vector3(0, 0, -(_cfg.quake_radius + 1.5)))
	_gm.camera_rig.snap_to_target()
	await _frames(2)
	var far_start := far.global_position
	_player.items.give(PowerItem.Type.QUAKE)
	_player.items.use()
	await _frames(2)
	_check(
		_dummy.state == SlimeCharacter.State.KNOCKBACK and far.state == SlimeCharacter.State.FREE,
		"震地：半徑內的人被推、半徑外的人不受影響",
	)
	await _wait(0.15)
	await _shot("50_quake")
	await _settle()
	var pushed := _dummy.global_position.x - 2.5
	_check(
		pushed > _cfg.quake_push_distance * 0.8 and _dummy.health.hp == _cfg.max_hp,
		"震地：往外推了 %.1f 公尺、不扣血" % pushed,
	)
	_check(
		_player.global_position.length() < 0.05 and far.global_position.distance_to(far_start) < 0.05,
		"震地：自己原地不動、半徑外的人沒被推",
	)


## 變大：身體變大、跳斬攻擊圈變大（原本打不到的距離打得到）；時間到恢復。
func _test_item_grow() -> void:
	_park_enemies()
	await _settle()
	var center := Vector3(0, 0, 0)
	var normal_reach := _cfg.slash_radius + _cfg.slash_hit_leniency
	var dummy_spot := center + Vector3(normal_reach + 0.5, 0, 0)
	_ready_fighter(_player, Vector3(-4, 0, 0))
	_ready_fighter(_dummy, dummy_spot)
	_gm.camera_rig.snap_to_target()
	await _frames(2)
	_cast(_player, center)
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	_check(_dummy.health.hp == _cfg.max_hp, "變大前：落點圈外 %.2f 公尺的人打不到" % (normal_reach + 0.5))
	await _settle()

	_ready_fighter(_player, Vector3(-4, 0, 0))
	_ready_fighter(_dummy, dummy_spot)
	_player.items.give(PowerItem.Type.GROW)
	_player.items.use()
	await _wait(0.4)
	var grown_radius := _cfg.slash_radius * _cfg.grow_slash_radius_scale
	_check(
		_player.visual.grow_scale() > _cfg.grow_body_scale - 0.05 and absf(_player.slash_radius() - grown_radius) < 0.01,
		"變大：身體放大 %.2f 倍、攻擊圈半徑 %.2f" % [_player.visual.grow_scale(), _player.slash_radius()],
	)
	_cast(_player, center)
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.AIRBORNE, 1.0)
	await _wait(0.2)
	await _shot("51_grow_slash")
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	_check(_dummy.health.hp == _cfg.max_hp - _cfg.slash_damage, "變大：同一個距離現在打得到（血量 %d）" % _dummy.health.hp)
	await _settle()
	_player.items.grow_left = 0.2
	await _wait(0.8)
	_check(
		is_equal_approx(_player.slash_radius(), _cfg.slash_radius) and _player.visual.grow_scale() < 1.01,
		"變大：時間到恢復原本大小與攻擊圈",
	)
	for character in _gm.characters:
		character.health.reset()


## 道具鈕：沒道具灰掉、有道具顯示是哪個；點一下就用；可以跟移動搖桿同時按；鍵盤 Q 也能用。
func _test_item_button() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-3, 0, 2))
	_player.items.clear()
	_gm.camera_rig.snap_to_target()
	await _frames(2)
	var button := _gm.hud.item_button
	_check(button.visible and button.item_type == ItemSlot.NONE, "道具鈕：沒道具時灰掉")
	await _shot("52_item_button_empty")
	_player.items.give(PowerItem.Type.SPRING)
	_player.slash.cooldown_left = 3.0
	await _frames(2)
	_check(button.item_type == PowerItem.Type.SPRING, "道具鈕：有道具時顯示道具")
	await _shot("53_item_button_ready")

	var left := _stick_center(_gm.hud.move_stick)
	var center := _control_center(button)
	_touch(0, left, true)
	_drag(0, left + Vector2(90, 0))
	await _wait(0.2)
	_touch(1, center, true)
	await _frames(2)
	_check(
		not _player.items.has_item() and is_zero_approx(_player.slash.cooldown_left),
		"道具鈕：點一下就用掉道具（彈簧讓冷卻歸零）",
	)
	_check(
		_gm.hud.move_stick.is_pressed and button.is_pressed and _player.velocity.x > 1.0,
		"道具鈕：可以一邊推移動搖桿一邊按，互不干擾",
	)
	_touch(1, center, false)
	await _frames(2)
	_check(_gm.hud.move_stick.is_pressed and not button.is_pressed, "放開道具鈕不影響移動搖桿")
	_touch(0, left + Vector2(90, 0), false)
	await _wait(0.2)

	_player.items.give(PowerItem.Type.SHIELD)
	_key(KEY_Q, true)
	await _frames(2)
	_key(KEY_Q, false)
	_check(not _player.items.has_item() and _player.items.has_shield(), "鍵盤 Q 用掉道具（開了護盾）")
	_player.items.clear()
	await _settle()


## AI 會走去撿問號箱，有道具會照規則用（震地、落點圈罩到開護盾、出手前變大）。
func _test_ai_items() -> void:
	_park_enemies()
	await _settle()
	# 16 公尺場地：前面幾項的跳斬會順手打碎附近的木箱，碎箱掉的問號箱比測試放的近，AI 會先去撿那個。先全部還原。
	await _reset_crates()
	var ai := _dummy
	# 其他人都先開長時間無敵，AI 沒有目標，只會去撿東西。
	for character in _gm.characters:
		character.items.clear()
		if character != ai:
			character.invuln_left = 30.0
	_ready_fighter(ai, Vector3(-4, 0, 3))
	_place(_player, Vector3(5, 0, -5))
	_gm.camera_rig.snap_to_target()
	var box := _gm.item_spawner.spawn_at(ai.global_position + Vector3(3.5, 0, 0))
	_set_ai_enabled_for(ai, true)
	await _until(func() -> bool: return ai.items.has_item(), 6.0)
	_check(ai.items.has_item() and not is_instance_valid(box), "AI 會走去撿問號箱")
	_set_ai_enabled_for(ai, false)
	await _settle()

	_item_uses.clear()
	GameEvents.item_used.connect(_record_item_use)

	# 震地：玩家站在旁邊。
	ai.items.clear()
	ai.items.give(PowerItem.Type.QUAKE)
	_ready_fighter(ai, Vector3(-3, 0, 2))
	_ready_fighter(_player, Vector3(-1, 0, 2))
	_gm.camera_rig.snap_to_target()
	_set_ai_enabled_for(ai, true)
	await _until(func() -> bool: return not ai.items.has_item(), 2.0)
	_set_ai_enabled_for(ai, false)
	_check(_ai_used(ai, PowerItem.Type.QUAKE), "AI 身邊有敵人會用震地")
	await _shot("54_ai_quake")
	await _settle()

	# 果凍護盾：玩家只是瞄準（畫面上看不到別人在瞄哪裡）不會開，真的跳過來、地上出現落點圈才開。
	# 玩家站的地方不能在草叢裡（16 公尺場地 (-3, -3) 在左上草叢裡）。
	ai.items.give(PowerItem.Type.SHIELD)
	_ready_fighter(ai, Vector3(-3, 0, 2))
	_ready_fighter(_player, Vector3(-1.5, 0, -3))
	ai.slash.cooldown_left = _cfg.slash_cooldown
	ai.move_input = Vector2.ZERO
	_player.slash.begin_aim()
	_player.slash.update_aim(ai.global_position)
	_set_ai_enabled_for(ai, true)
	await _wait(0.25)
	_check(ai.items.has_item(), "AI 不知道別人正在瞄他：只是瞄準不會開果凍護盾")
	_player.slash.update_aim(ai.global_position)
	_player.slash.release()
	await _until(func() -> bool: return not ai.items.has_item(), 1.0)
	_set_ai_enabled_for(ai, false)
	_check(_ai_used(ai, PowerItem.Type.SHIELD), "AI 看到落點圈罩到自己會開果凍護盾")
	ai.items.clear()
	await _settle()

	# 變大：要出手前。
	ai.items.give(PowerItem.Type.GROW)
	_ready_fighter(ai, Vector3(-3, 0, 2))
	_ready_fighter(_player, Vector3(1, 0, 2))
	_set_ai_enabled_for(ai, true)
	await _until(func() -> bool: return not ai.items.has_item(), 2.0)
	_set_ai_enabled_for(ai, false)
	_check(_ai_used(ai, PowerItem.Type.GROW), "AI 要出手前會變大")
	GameEvents.item_used.disconnect(_record_item_use)
	for character in _gm.characters:
		character.items.clear()
		character.invuln_left = 0.0
		character.health.reset()
	await _settle()
	await _clear_pickups()


## 電腦的打法與難度：參數檔都合法、每場抽到的打法不重複、簡單到困難一級比一級強、反應快不過下限。
func _test_ai_profiles() -> void:
	var problems: Array[String] = []
	for style: AIProfile.Style in AIProfile.Style.values():
		var base := AIProfile.load_style(style)
		var previous: AIProfile = null
		for difficulty: MatchSetup.Difficulty in [MatchSetup.Difficulty.EASY, MatchSetup.Difficulty.NORMAL, MatchSetup.Difficulty.HARD]:
			var tuned := base.tuned(AIProfile.DIFFICULTY_TUNING[difficulty])
			var title := "%s（%s）" % [AIProfile.STYLE_NAMES[style], MatchSetup.DIFFICULTY_NAMES[difficulty]]
			if tuned.find_problem() != "":
				problems.append(title + tuned.find_problem())
			if tuned.dodge_reaction < 0.18 or tuned.bomb_dodge_reaction < 0.18 or tuned.aim_time_min < 0.2:
				problems.append(title + "反應快過下限")
			if previous != null and not (
				tuned.aim_time_max < previous.aim_time_max and tuned.aim_error < previous.aim_error
				and tuned.dodge_chance > previous.dodge_chance and tuned.dodge_reaction < previous.dodge_reaction
			):
				problems.append(title + "沒有比前一級強")
			previous = tuned
	_check(problems.is_empty(), "電腦難度：四種打法從簡單到困難都更準更快更會閃，反應不低於下限%s" % _joined(problems))
	var seen := {}
	var repeated := false
	for i in 40:
		var picked := {}
		for profile in AIProfile.pick_for_match(_cfg.ai_count, MatchSetup.Difficulty.NORMAL):
			picked[profile.style] = true
			seen[profile.style] = true
		repeated = repeated or picked.size() != _cfg.ai_count
	_check(not repeated and seen.size() == AIProfile.Style.size(), "電腦打法：每場 %d 隻不重複，抽 40 場四種都出現過" % _cfg.ai_count)


func _joined(problems: Array[String]) -> String:
	return "" if problems.is_empty() else "：" + "；".join(problems)


## 四種打法各看一個招牌動作：獵人挑殘血、埋伏躲進草叢而且有人靠近才出手、搶寶先去拿書、穩健守圈心不先動手；
## 再看分散目標：已經有別人在打的人不優先。
func _test_ai_styles() -> void:
	await _settle()
	await _clear_pickups()
	var ai := _dummy
	var controller := _gm._find_ai_controller(ai)
	var near := _gm.characters[2]
	var far := _gm.characters[3]
	var casts := [0]
	var count_cast := func(character: SlimeCharacter, _at: Vector3) -> void:
		if character == ai:
			casts[0] += 1
	GameEvents.slash_started.connect(count_cast)
	for character in _gm.characters:
		character.items.clear()
		character.inventory.clear()
		character.health.reset()

	# 獵人：近的滿血、遠的殘血 → 挑殘血；普通電腦挑近的。
	_ready_fighter(ai, Vector3(0, 0, 1))
	_ready_fighter(near, Vector3(2.5, 0, 1))
	_ready_fighter(far, Vector3(-6, 0, 1))
	_ready_fighter(_player, Vector3(7, 0, -7))
	far.health.take_damage(_cfg.slash_damage)
	await _frames(3)
	controller._attacked_by.clear()
	controller._last_slash_at.clear()
	_use_style(ai, AIProfile.Style.HUNTER)
	controller._target = null
	controller._update_target(0.0)
	_check(controller._target == far, "獵人：不打近的滿血，去追遠的殘血")
	controller._profile = AIProfile.new()
	controller._target = null
	controller._update_target(0.0)
	_check(controller._target == near, "普通電腦：一樣的場面挑最近的人")
	# 分散目標：兩個別人剛朝近的那個出手，就換別人。
	controller._attacked_by[near] = {_player: controller._clock, far: controller._clock}
	controller._target = null
	controller._update_target(0.0)
	_check(controller._target != near, "分散目標：已經有兩個人在打的人不優先挑")
	controller._attacked_by.clear()

	# 埋伏：會走進草叢躲好；沒人靠近不出手，有人走進射程才跳出來。
	for character in _gm.characters:
		character.health.reset()
	var patch := _gm.arena.get_grass_patches()[0]
	await _until(patch.conceals, _cfg.grass_regrow_time + 2.0)
	var grass := patch.global_position
	_ready_fighter(ai, grass + Vector3(0, 0, 3.2))
	for character in [_player, near, far]:
		_ready_fighter(character, Vector3(7, 0, 7))
	_use_style(ai, AIProfile.Style.AMBUSHER)
	controller._ambush_rest_left = 0.0
	casts[0] = 0
	_set_ai_enabled_for(ai, true)
	await _until(func() -> bool: return _gm.stealth.is_concealed(ai), 4.0)
	await _wait(0.5)
	_check(_gm.stealth.is_concealed(ai) and casts[0] == 0, "埋伏：躲進草叢，遠處有人也先不出手")
	_ready_fighter(near, ai.global_position + Vector3(3.5, 0, 0.8))
	await _until(func() -> bool: return casts[0] > 0, 3.0)
	_check(casts[0] > 0, "埋伏：有人走近就從草裡跳出來打")
	_set_ai_enabled_for(ai, false)
	await _settle()

	# 搶寶：放得出跳斬、也看得到人，還是先去拿書。
	_ready_fighter(ai, Vector3(0, 0, 3))
	for character in [_player, near, far]:
		_ready_fighter(character, Vector3(7, 0, 7))
	var book := _gm.book_spawner.spawn_at(SkillBook.Type.CHAIN, Vector3(-6, 0, 3))
	_use_style(ai, AIProfile.Style.COLLECTOR)
	casts[0] = 0
	_set_ai_enabled_for(ai, true)
	await _until(func() -> bool: return ai.inventory.has_book(SkillBook.Type.CHAIN), 4.0)
	_check(
		ai.inventory.has_book(SkillBook.Type.CHAIN) and not is_instance_valid(book) and casts[0] == 0,
		"搶寶：場上有書就先去拿，路上不出手（出手 %d 次）" % casts[0],
	)
	_set_ai_enabled_for(ai, false)
	ai.inventory.clear()
	await _settle()

	# 穩健：離圈心遠會走回來；對手沒破綻時先不動手，對手剛跳完（冷卻中）才反擊。
	for character in _gm.characters:
		character.health.reset()
	_ready_fighter(ai, Vector3(0, 0, 6))
	_ready_fighter(near, Vector3(6, 0, 0))
	_ready_fighter(far, Vector3(7, 0, 7))
	_ready_fighter(_player, Vector3(7, 0, -7))
	await _until(func() -> bool: return controller._clock - float(controller._last_slash_at.get(near, -INF)) > _cfg.slash_cooldown, 0.1)
	controller._last_slash_at.clear()
	_use_style(ai, AIProfile.Style.STEADY)
	# 等多久才主動出手先調到很久，只看「等破綻」這件事。
	controller._profile.engage_patience = 6.0
	controller._ready_time = 0.0
	casts[0] = 0
	_set_ai_enabled_for(ai, true)
	await _wait(2.0)
	var home_gap := ai.flat_distance_to(controller._safe_center)
	_check(
		casts[0] == 0 and home_gap < controller._profile.home_radius + 1.0,
		"穩健：對手沒破綻就守在圈心附近不出手（離圈心 %.1f 公尺，出手 %d 次）" % [home_gap, casts[0]],
	)
	_cast(near, near.global_position + Vector3(0, 0, 1.5))
	await _until(func() -> bool: return casts[0] > 0, 2.5)
	_check(casts[0] > 0, "穩健：對手跳斬落空、還在冷卻就反擊")
	_set_ai_enabled_for(ai, false)
	GameEvents.slash_started.disconnect(count_cast)
	_use_plain_ai()
	for character in _gm.characters:
		character.health.reset()
	await _settle()
	await _clear_pickups()


## 這隻電腦換成某種打法（練出來的原版，也就是困難）。
func _use_style(character: SlimeCharacter, style: AIProfile.Style) -> void:
	_gm._find_ai_controller(character)._profile = AIProfile.load_style(style)


## 所有電腦換成沒有特色的普通電腦（AIProfile 的預設值）。
func _use_plain_ai() -> void:
	var profiles: Array[AIProfile] = []
	for character in _gm.characters:
		profiles.append(AIProfile.new())
	_give_profiles(profiles)


func _give_profiles(profiles: Array[AIProfile]) -> void:
	for i in _gm.characters.size():
		var controller := _gm._find_ai_controller(_gm.characters[i])
		if controller != null:
			controller._profile = profiles[i]


## 死亡清空：身上的道具、還在生效的護盾與變大都沒了，道具鈕變回灰的。
func _test_item_death_clear() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(0, 0, 0))
	_player.items.give(PowerItem.Type.MINE)
	_player.items.shield_left = 5.0
	_player.items.grow_left = 5.0
	_dummy.invuln_left = 0.0
	_player.receive_hit(_dummy, _cfg.max_hp, Vector3.LEFT)
	_check(
		not _player.is_alive() and not _player.items.has_item()
		and not _player.items.has_shield() and not _player.items.is_grown(),
		"死亡後道具、護盾、變大都清空",
	)
	await _frames(3)
	_check(_gm.hud.item_button.item_type == ItemSlot.NONE, "死亡後道具鈕變回灰的")
	await _settle()


## 命數與出局：命用完出局不再復活、排名與 HUD 標出局、最後一圈開始縮之後死了直接出局、玩家出局進觀戰。
func _test_lives_and_elimination() -> void:
	await _settle()
	var mm := _gm.match_manager
	var saved_lives := _cfg.lives
	var notice := _hud_label("Notice")
	var lives_label := _hud_label("LivesLabel")
	var respawn_label := _hud_label("RespawnLabel")
	var home := Vector3(0, 0, 1.5)
	_ready_fighter(_player, home)

	# 兩條命：死第一次會復活，死第二次出局。
	_cfg.lives = 2
	_dummy.deaths = 0
	_ready_fighter(_dummy, Vector3(-3, 0, -2))
	_kill_by_zone(_dummy)
	_check(mm.lives_left(_dummy) == 1 and not mm.is_eliminated(_dummy), "兩條命：死一次還剩 1 條、沒出局")
	await _until(func() -> bool: return _dummy.is_alive(), _cfg.respawn_delay + 2.0)
	_check(_dummy.is_alive(), "還有命就會復活")
	var dummy_rank := _rank_label_of(_dummy)
	_check(dummy_rank != null and dummy_rank.text == "1", "排名欄顯示剩幾條命（%s）" % (dummy_rank.text if dummy_rank else "找不到"))
	_ready_fighter(_dummy, Vector3(-3, 0, -2))
	_kill_by_zone(_dummy)
	_check(mm.is_eliminated(_dummy), "命用完就出局")
	_check_middle_clear("別人出局")
	await _wait(_cfg.respawn_delay + 1.0)
	_check(not _dummy.is_alive(), "出局的人不會復活")
	var ranking := mm.get_ranking()
	_check(ranking[ranking.size() - 1] == _dummy, "出局的人排名掉到最後")
	dummy_rank = _rank_label_of(_dummy)
	_check(dummy_rank != null and dummy_rank.text == "出局", "排名欄標出局（%s）" % (dummy_rank.text if dummy_rank else "找不到"))
	_check(mm.is_running(), "還有好幾個人沒出局，比賽繼續")
	_revive(_dummy, Vector3(-3, 0, -2))

	# 玩家只剩一條命：被圈扣死就出局，時間下面的小字寫觀戰中。
	_cfg.lives = 1
	_player.deaths = 0
	_ready_fighter(_player, home)
	_kill_by_zone(_player)
	await _frames(2)
	_check(
		mm.is_eliminated(_player) and respawn_label.visible and respawn_label.text == GameHUD.SPECTATE_TEXT,
		"玩家出局，小字馬上寫「%s」" % respawn_label.text,
	)
	_check_middle_clear("玩家出局")
	await _wait(_cfg.respawn_delay + 0.5)
	_check(
		not _player.is_alive() and respawn_label.visible and respawn_label.text == GameHUD.SPECTATE_TEXT,
		"玩家出局後不復活，畫面寫「%s」" % respawn_label.text,
	)
	_check(lives_label.text == "0", "右上角命數寫 0（%s）" % lives_label.text)
	_revive(_player, home)

	# 最後一圈開始縮的那一刻起，命再多死了也直接出局。
	_cfg.lives = 999
	var cutoff: float = _cfg.zone_round_shrink_at[_cfg.no_respawn_from_round - 1]
	var closed := [0]
	var on_closed := func() -> void: closed[0] += 1
	mm.respawn_closed.connect(on_closed)
	# 單項測試期間對戰時鐘是關的，這段要開著，跨過那一刻才會發訊號。
	mm.process_mode = Node.PROCESS_MODE_INHERIT
	# 跳到後期圈很小，其他人可能站在圈外；先讓大家無敵，免得被圈扣死。
	for character in _gm.characters:
		character.invuln_left = 100.0
	await _set_match_elapsed(cutoff - 1.0)
	# 時鐘一開、時間又跳到後期，這場排好的場地事件（一場一次，三選一隨機）會在這裡被預告、3 秒後真的開始，
	# 一路拖到下一項必殺球測試：排到地板塌陷、坑又剛好開在場中央那一排時，必殺球測試把假人擺上去就掉洞死，
	# 後面 14 項連鎖失敗（2026-12-20 偶發失敗的原因）。預告一出來就取消；排程已經用掉，不會再發。
	_gm.stage_events.clear_all()
	_check(mm.respawn_open() and closed[0] == 0, "第 %d 圈開始縮之前還能復活" % _cfg.no_respawn_from_round)
	_check(lives_label.text == str(mm.lives_left(_player)), "右上角寫剩幾條命（%s）" % lives_label.text)
	await _set_match_elapsed(cutoff + 0.5)
	_check(not mm.respawn_open() and closed[0] == 1, "第 %d 圈開始縮之後不能復活" % _cfg.no_respawn_from_round)
	_check(
		notice.visible and notice.text == GameHUD.RESPAWN_CLOSED_TEXT,
		"不再復活時小字寫「%s」" % notice.text,
	)
	_check(lives_label.text == "1", "不能再復活：右上角只剩 1 條命（%s）" % lives_label.text)
	var late := _gm.characters[2]
	late.deaths = 0
	_ready_fighter(late, _gm.safe_zone.center + Vector3(2, 0, 0))
	_kill_by_zone(late)
	_check(mm.is_eliminated(late), "不再復活之後，命再多死了也直接出局")
	await _wait(_cfg.respawn_delay + 1.0)
	_check(not late.is_alive(), "不再復活之後死掉的人沒有復活")
	mm.respawn_closed.disconnect(on_closed)
	mm.process_mode = Node.PROCESS_MODE_DISABLED
	_check(
		not _gm.stage_events.is_announcing() and not _gm.stage_events.is_active(),
		"測試準備：這段沒有留下場地事件給後面的測試",
	)
	await _set_match_elapsed(0.0)
	_revive(late, Vector3(3, 0, -2))

	_cfg.lives = saved_lives
	for character in _gm.characters:
		character.deaths = 0
		character.invuln_left = 0.0
	_ready_fighter(_player, home)
	await _settle()


## 讓角色死在圈外（沒有擊殺者），等同被圈掃到。
func _kill_by_zone(character: SlimeCharacter) -> void:
	character.invuln_left = 0.0
	character.die_in_zone()


## ImpactFeedback 底下現在有幾個像素特效與碎屑粒子（數圈外死亡演出用）。
func _count_feedback_fx() -> int:
	var count := 0
	for child in _gm.feedback.get_children():
		if (child is SpriteVfx or child is CPUParticles3D) and not child.is_queued_for_deletion():
			count += 1
	return count


## ImpactFeedback 底下現在的像素特效與碎屑粒子的名字與位置（失敗時印出來查）。
func _feedback_fx_names() -> String:
	var names: Array[String] = []
	for child in _gm.feedback.get_children():
		if (child is SpriteVfx or child is CPUParticles3D) and not child.is_queued_for_deletion():
			var at := (child as Node3D).global_position
			names.append("%s(%.1f,%.1f)" % [child.name, at.x, at.z])
	return ", ".join(names)


## ImpactFeedback 底下離 at 不到 reach 公尺（水平）的像素特效與碎屑粒子有幾個。
func _feedback_fx_near(at: Vector3, reach: float) -> int:
	var count := 0
	for child in _gm.feedback.get_children():
		if (child is SpriteVfx or child is CPUParticles3D) and not child.is_queued_for_deletion():
			var offset := (child as Node3D).global_position - at
			if Vector2(offset.x, offset.z).length() < reach:
				count += 1
	return count


## ImpactFeedback 底下有沒有正在播的某種像素特效（key 是素材資料夾名把 - 換成 _，例如 "death_poof"）。
func _has_vfx_named(key: String) -> bool:
	for child in _gm.feedback.get_children():
		if child is SpriteVfx and not child.is_queued_for_deletion() and String(child.name).contains(key):
			return true
	return false


## 從安全區圓心往外、離牆最遠（圈邊到牆空間最大）的方向，被打出圈的人才不會撞牆滑回圈內。
func _roomiest_outward() -> Vector3:
	var zone := _gm.safe_zone
	var limit := _cfg.arena_half_size - 0.8
	var best := Vector3.RIGHT
	var best_room := -INF
	for i in 16:
		var angle := TAU * i / 16.0
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var reach := INF
		if absf(direction.x) > 0.001:
			reach = minf(reach, (limit - zone.center.x * signf(direction.x)) / absf(direction.x))
		if absf(direction.z) > 0.001:
			reach = minf(reach, (limit - zone.center.z * signf(direction.z)) / absf(direction.z))
		if reach - zone.radius > best_room:
			best_room = reach - zone.radius
			best = direction
	return best


## 圈外、地板上、不在任何草叢裡的一點（站在這裡的人玩家看得到），盡量靠 out_dir 那一側。
func _outside_spot(out_dir: Vector3) -> Vector3:
	var zone := _gm.safe_zone
	var limit := _cfg.arena_half_size - 0.8
	for step in 16:
		var angle := floorf((step + 1) / 2.0) * 0.3 * (1.0 if step % 2 == 0 else -1.0)
		var direction := out_dir.rotated(Vector3.UP, angle)
		for extra: float in [1.4, 1.0, 1.8]:
			var point := zone.center + direction * (zone.radius + extra)
			if absf(point.x) > limit or absf(point.z) > limit:
				continue
			var in_grass := false
			for patch in _gm.arena.get_grass_patches():
				in_grass = in_grass or patch.contains(point)
			if not in_grass:
				return point
	return zone.center + out_dir * (zone.radius + 1.4)


## 整叢都在安全區外的一叢草（沒有就回傳 null）。
func _patch_outside_zone() -> GrassPatch:
	var zone := _gm.safe_zone
	for patch in _gm.arena.get_grass_patches():
		var at := Vector3(patch.global_position.x, 0.0, patch.global_position.z)
		if zone.center.distance_to(at) > zone.radius + patch.reach() + 0.3:
			return patch
	return null


## 測試用：把出局的人放回場上（正式遊戲裡出局不能撤銷）。
func _revive(character: SlimeCharacter, point: Vector3) -> void:
	_gm.match_manager._eliminated.erase(character)
	character.deaths = 0
	if not character.is_alive():
		character.respawn(point)
	_ready_fighter(character, point)


## HUD 左上角排名板裡，這個角色那一行寫剩幾條命（或「出局」）的字。
func _rank_label_of(character: SlimeCharacter) -> Label:
	for i in _gm.characters.size():
		var row := _gm.hud.find_child("Rank%d" % (i + 1), true, false) as GameHUD.RankRow
		assert(row != null, "HUD 裡找不到第 %d 行排名" % (i + 1))
		if row.visible and row.name_label.text == character.display_name:
			return row.lives_label
	return null


## 必殺球（單項測試的最後一項，在完整對戰前跑；這段自己控制對戰時間，跑完把時鐘打開還原）：
## 預告（地上圈＋HUD）→ 出現（安全區內、不在木箱上、浮在跳斬頂點高度、會飄）→ 跳斬打三下破（落點太遠不算、
## 誰打都累積、每下閃白並被打偏）→ 打破的人拿到三連斬（光環、HUD）→ 三連斬三下不進冷卻、攻擊圈 1.6 倍、
## 落地多一圈震波，用完照常冷卻 → 10 秒沒用完消失 → 死掉失去 → 縮圈把球留在圈外會往圈內飄
## → AI 會去搶（最多兩隻同時搶）、拿到三連斬會出手。
func _test_finisher_orb() -> void:
	var mm := _gm.match_manager
	var director := _gm.finisher_director
	var zone := _gm.safe_zone
	var art := "flat" if Art.is_flat() else "cartoon"
	var saved_drift := _cfg.finisher_orb_drift_speed
	_set_match_clock_enabled(false)
	_set_ai_enabled(false)
	await _clear_finisher_field()
	_park_enemies()
	await _settle()
	# 這段會把對戰時間往後調（安全區變小），先讓大家無敵，免得站在圈外被收掉；要出手的人用 _ready_fighter 解掉。
	for character in _gm.characters:
		character.health.reset()
		character.invuln_left = 100.0
	var ended_reasons: Array[int] = []
	var on_ended := func(_character: SlimeCharacter, reason: int) -> void: ended_reasons.append(reason)
	director.finisher_ended.connect(on_ended)

	# ---- 1. 預告與出現（照時刻表：時間調到第一顆的預告前一點，讓對戰時鐘走過去）----
	var warned: Array[Vector3] = []
	var on_warned := func(point: Vector3) -> void: warned.append(point)
	director.orb_warned.connect(on_warned)
	var first_at: float = _cfg.finisher_orb_spawn_at[0]
	await _set_match_elapsed(first_at - _cfg.finisher_orb_warning_time - 0.4)
	_check(get_tree().get_nodes_in_group(FinisherOrbDirector.WARNING_GROUP).is_empty(), "必殺球：預告時間還沒到不會預告")
	mm.process_mode = Node.PROCESS_MODE_INHERIT
	await _until(func() -> bool: return not warned.is_empty(), 3.0)
	mm.process_mode = Node.PROCESS_MODE_DISABLED
	var warned_at := _game_clock
	director.orb_warned.disconnect(on_warned)
	_check(warned.size() == 1, "必殺球：第 %.0f 秒前 %.0f 秒預告（預告了 %d 次）" % [first_at, _cfg.finisher_orb_warning_time, warned.size()])
	if warned.is_empty():
		director.finisher_ended.disconnect(on_ended)
		await _finish_finisher_test(saved_drift)
		return
	var point := warned[0]
	_check(
		zone.is_inside(point) and not Crate.blocks(get_tree(), point, 0.9),
		"必殺球：出在安全區內、不在木箱上（%.1f, %.1f）" % [point.x, point.z],
	)
	var notice := _hud_label("Notice")
	_check(notice.visible and notice.text == GameHUD.ORB_WARNING_TEXT, "必殺球預告：小字寫「%s」" % notice.text)
	_check(
		not get_tree().get_nodes_in_group(FinisherOrbDirector.WARNING_GROUP).is_empty() and director.current_orb() == null,
		"必殺球預告：地上有預告圈，球還沒出現",
	)
	var toward_middle := -point.normalized() if point.length() > 0.5 else Vector3.BACK
	_place(_player, point + toward_middle * 3.0)
	_gm.camera_rig.snap_to_target()
	await _wait(1.0)
	await _shot("orb_1_warning_" + art)
	await _until(func() -> bool: return director.current_orb() != null, _cfg.finisher_orb_warning_time + 2.0)
	var orb := director.current_orb()
	var waited := _game_clock - warned_at
	_check(
		orb != null and absf(waited - _cfg.finisher_orb_warning_time) < 0.4,
		"必殺球：預告 %.1f 秒後出現（等了 %.1f 秒）" % [_cfg.finisher_orb_warning_time, waited],
	)
	if orb == null:
		director.finisher_ended.disconnect(on_ended)
		await _finish_finisher_test(saved_drift)
		return
	_check(
		_flat_gap(orb.ground_position(), point) < 0.6 and absf(orb.ball_position().y - _cfg.finisher_orb_float_height) < 0.3,
		"必殺球：出在預告的位置，浮在離地 %.1f 公尺（約跳斬頂點）" % orb.ball_position().y,
	)
	await _wait(0.6)
	await _shot("orb_2_orb_" + art)
	# 量 1.5 秒裡走過的路，不是頭尾兩點的直線距離：球飄到目的地會換下一個目的地，
	# 剛好在這 1.5 秒裡掉頭的話，頭尾直線距離會很短（2026-12-20 偶發失敗：只有 0.3 公尺）。
	var drifted := 0.0
	var drift_last := orb.ground_position()
	var drift_until := _game_clock + 1.5
	while _game_clock < drift_until and is_instance_valid(orb):
		await get_tree().process_frame
		drifted += (orb.ground_position() - drift_last).length()
		drift_last = orb.ground_position()
	_check(drifted > 0.5 and zone.is_inside(orb.ground_position()), "必殺球：在安全區裡慢慢飄（1.5 秒飄了 %.1f 公尺）" % drifted)

	# ---- 2. 打三下破（球先停住不飄，擺到空地上）----
	await _set_match_elapsed(0.0)
	_cfg.finisher_orb_drift_speed = 0.0
	var center := Vector3(-2.5, 0, 0)
	orb.global_position = center
	var strikes: Array[SlimeCharacter] = []
	var on_struck := func(_orb: FinisherOrb, attacker: SlimeCharacter, _left: int) -> void: strikes.append(attacker)
	director.orb_struck.connect(on_struck)
	_ready_fighter(_player, center + Vector3(-4, 0, 0))
	_gm.camera_rig.snap_to_target()
	await _frames(2)
	_cast(_player, center + Vector3(0, 0, 3.0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	await _frames(3)
	_check(orb.hits_left == _cfg.finisher_orb_hits and strikes.is_empty(), "必殺球：落點離球 3 公尺（圈外）不算打中")
	await _settle()

	_ready_fighter(_player, orb.ground_position() + Vector3(-4, 0, 0))
	var before := orb.ground_position()
	_cast(_player, before)
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	await _frames(2)
	var flash: float = orb._ball_material.get_shader_parameter(&"flash")
	_check(orb.hits_left == _cfg.finisher_orb_hits - 1 and strikes.size() == 1, "必殺球：跳斬落在球下面打中一下（還要 %d 下）" % orb.hits_left)
	_check(flash > 0.3, "必殺球：打中時閃白（%.2f）" % flash)
	await _frames(4)
	await _shot("orb_3_hit_" + art)
	await _wait(0.6)
	var pushed := (orb.ground_position() - before).length()
	_check(pushed > _cfg.finisher_orb_hit_push * 0.7, "必殺球：打中時被打偏 %.2f 公尺" % pushed)
	await _settle()

	# 別人打也算：假人打第二下。
	_place(_player, center + Vector3(-6, 0, 3))
	_ready_fighter(_dummy, orb.ground_position() + Vector3(4, 0, 0))
	_cast(_dummy, orb.ground_position())
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.RECOVERY, 2.0)
	await _frames(2)
	_check(
		orb.hits_left == _cfg.finisher_orb_hits - 2 and strikes.size() == 2 and strikes[1] == _dummy,
		"必殺球：別人打的也累積（假人打第二下，還要 %d 下）" % orb.hits_left,
	)
	await _settle()

	# 第三下：玩家打破，玩家拿到三連斬。
	_place(_dummy, Vector3(_cfg.arena_half_size - 1.5, 0, _cfg.arena_half_size - 1.5))
	orb.global_position = center
	_ready_fighter(_player, center + Vector3(-4, 0, 0))
	_gm.camera_rig.snap_to_target()
	await _frames(2)
	_cast(_player, center)
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	await _frames(3)
	var finisher := _player.slash.finisher
	_check(not is_instance_valid(orb) or orb.is_broken(), "必殺球：打滿 %d 下破掉" % _cfg.finisher_orb_hits)
	_check(
		finisher.is_active() and finisher.strikes_left == _cfg.finisher_strikes
		and absf(finisher.time_left - _cfg.finisher_duration) < 0.3 and not _dummy.slash.finisher.is_active(),
		"必殺球：打破那一下的人拿到三連斬（剩 %d 斬、%.1f 秒），別人沒有" % [finisher.strikes_left, finisher.time_left],
	)
	_check_middle_clear("拿到三連斬")
	var aura := _player.visual.find_child("FinisherAura", false, false) as Node3D
	_check(aura != null and aura.visible, "拿到三連斬：角色身上有光環")
	var finisher_label := _hud_label("FinisherLabel")
	await _frames(2)
	_check(
		finisher_label.visible and finisher_label.text.contains("剩 %d 斬" % _cfg.finisher_strikes) and finisher_label.text.contains("秒"),
		"拿到三連斬：HUD 顯示剩幾斬、剩幾秒（%s）" % finisher_label.text,
	)
	director.orb_struck.disconnect(on_struck)
	await _settle()

	# ---- 3. 三連斬：不進冷卻、攻擊圈 1.6 倍、落地多一圈震波 ----
	var big_radius := _player.slash_radius() * _cfg.finisher_radius_scale
	_check(
		absf(_player.slash.next_cast_radius() - big_radius) < 0.01,
		"三連斬：下一下攻擊圈 %.2f 公尺（%.1f 倍）" % [_player.slash.next_cast_radius(), _cfg.finisher_radius_scale],
	)
	var normal_reach := _cfg.slash_radius + _cfg.slash_hit_leniency
	var dummy_spot := center + Vector3(normal_reach + 0.75, 0, 0)
	_place(_player, center + Vector3(-4, 0, 0))
	_ready_fighter(_dummy, dummy_spot)
	_gm.camera_rig.snap_to_target()
	_player.slash.begin_aim()
	_player.slash.update_aim(center)
	await _frames(4)
	await _shot("orb_4_finisher_glow_" + art)
	_player.slash.cancel_aim()
	var waves_before := get_tree().get_nodes_in_group(FinisherOrbDirector.FINISHER_WAVE_GROUP).size()
	# 上一下（打破球那一下）的冷卻還在倒數：三連斬照樣放得出來，而且不會把冷卻重設。
	var cooldown_before := _player.slash.cooldown_left
	var first_cast := _cast(_player, center)
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	await _frames(3)
	await _shot("orb_5_finisher_wave_" + art)
	var waves := get_tree().get_nodes_in_group(FinisherOrbDirector.FINISHER_WAVE_GROUP).size() - waves_before
	_check(
		_dummy.health.hp == _cfg.max_hp - _cfg.slash_damage,
		"三連斬：落點外 %.2f 公尺（一般打不到）的人打得到（血量 %d）" % [normal_reach + 0.75, _dummy.health.hp],
	)
	_check(
		first_cast and cooldown_before > 0.0 and _player.slash.cooldown_left <= cooldown_before
		and finisher.strikes_left == _cfg.finisher_strikes - 1,
		"三連斬：冷卻中照樣出手、不進冷卻（出手前冷卻 %.1f 秒、落地時 %.1f 秒、剩 %d 斬）" % [
			cooldown_before, _player.slash.cooldown_left, finisher.strikes_left,
		],
	)
	_check(waves > 0, "三連斬：落地多一圈震波")
	await _settle()
	_place(_dummy, Vector3(_cfg.arena_half_size - 1.5, 0, _cfg.arena_half_size - 1.5))
	var second := _cast(_player, _player.global_position + Vector3(3, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 1.0)
	var third := _cast(_player, _player.global_position + Vector3(-3, 0, 0))
	_check(second and third, "三連斬：第二、三下馬上就能出手（不用等冷卻）")
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	await _frames(2)
	_check(
		not finisher.is_active() and ended_reasons.back() == Finisher.EndReason.USED and not aura.visible,
		"三連斬：三下用完就沒了，光環消失",
	)
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 1.0)
	_player.slash.cooldown_left = 0.0
	var fourth := _cast(_player, _player.global_position + Vector3(3, 0, 0))
	var fourth_cooldown := _player.slash.cooldown_left
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 2.0)
	var fifth := _cast(_player, _player.global_position + Vector3(-3, 0, 0))
	_check(
		fourth and fourth_cooldown > _cfg.slash_cooldown - 0.2 and not fifth,
		"三連斬用完：下一下照常進冷卻（%.1f 秒），冷卻中放不出來" % fourth_cooldown,
	)
	await _frames(2)
	_check(not finisher_label.visible, "三連斬用完：HUD 的三連斬狀態收起來")
	await _settle()

	# ---- 4. 10 秒沒用完就消失 ----
	finisher.grant()
	var granted_time := finisher.time_left
	await _wait(1.0)
	var ticked := granted_time - finisher.time_left
	_check(
		is_equal_approx(granted_time, _cfg.finisher_duration) and ticked > 0.8 and ticked < 1.2,
		"三連斬：拿到時有 %.0f 秒，會一直倒數（1 秒少了 %.2f 秒）" % [granted_time, ticked],
	)
	finisher.time_left = 0.3
	await _wait(0.6)
	await _frames(2)
	_check(
		not finisher.is_active() and ended_reasons.back() == Finisher.EndReason.TIMEOUT and not finisher_label.visible,
		"三連斬：時間到沒用完就消失（HUD 也收起來）",
	)

	# ---- 5. 死掉就失去 ----
	_ready_fighter(_dummy, center + Vector3(3, 0, 0))
	_dummy.slash.finisher.grant()
	_dummy.receive_hit(_player, _cfg.max_hp, Vector3.RIGHT)
	_check(
		not _dummy.slash.finisher.is_active() and ended_reasons.back() == Finisher.EndReason.DEATH,
		"三連斬：死掉就失去",
	)
	await _until(func() -> bool: return _dummy.is_alive(), _cfg.respawn_delay + 3.0)
	_check(_dummy.is_alive() and not _dummy.slash.finisher.is_active(), "三連斬：復活後也沒有")
	await _settle()

	# ---- 6. 縮圈把球留在圈外：往圈內飄 ----
	_cfg.finisher_orb_drift_speed = saved_drift
	for character in _gm.characters:
		character.invuln_left = 100.0
	await _set_match_elapsed(_cfg.zone_round_shrink_end_at[1])
	var outside_points := _floor_points_outside(zone.center, zone.radius + 2.0)
	_check(not outside_points.is_empty(), "測試準備：找得到安全區外的地板")
	if not outside_points.is_empty():
		var outside_orb := director.spawn_at(outside_points[0])
		var start_gap := _flat_gap(outside_orb.ground_position(), zone.center) - zone.radius
		await _wait(1.0)
		var gap_after := _flat_gap(outside_orb.ground_position(), zone.center) - zone.radius
		await _until(func() -> bool: return zone.is_inside(outside_orb.ground_position()), 5.0)
		_check(
			gap_after < start_gap - 1.0 and zone.is_inside(outside_orb.ground_position()),
			"必殺球：被縮圈留在圈外會往圈內飄（圈外 %.1f → 1 秒後 %.1f 公尺，之後飄進圈內）" % [start_gap, gap_after],
		)
	await _clear_finisher_field()
	await _set_match_elapsed(0.0)

	# ---- 7. AI 會去搶，最多兩隻同時搶，有 AI 打中 ----
	for character in _gm.characters:
		character.health.reset()
	_place(_player, Vector3(-_cfg.arena_half_size + 1.5, 0, -_cfg.arena_half_size + 1.5))
	var ai_orb := director.spawn_at(center)
	var ai_spots: Array[Vector3] = [center + Vector3(6, 0, 0), center + Vector3(0, 0, 6), center + Vector3(0, 0, -6)]
	var spot_index := 0
	var ai_controllers: Array[AIController] = []
	for character in _gm.characters:
		if character.is_local_player:
			continue
		_ready_fighter(character, ai_spots[spot_index % ai_spots.size()])
		spot_index += 1
		for child in character.get_children():
			if child is AIController:
				ai_controllers.append(child)
	var ai_hits: Array[SlimeCharacter] = []
	var on_ai_struck := func(_orb: FinisherOrb, attacker: SlimeCharacter, _left: int) -> void: ai_hits.append(attacker)
	director.orb_struck.connect(on_ai_struck)
	_set_ai_enabled(true)
	var most_chasers := 0
	var deadline := Time.get_ticks_msec() + 20000
	while is_instance_valid(ai_orb) and not ai_orb.is_broken() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		# 有人躲進草叢時，別人只記得最後看到他的位置，可能暫時多一隻去搶：那幾格不算。
		if _gm.characters.any(func(c: SlimeCharacter) -> bool: return _gm.stealth.is_concealed(c)):
			continue
		var chasing := 0
		for controller in ai_controllers:
			if controller._orb_to_chase() != null:
				chasing += 1
		most_chasers = maxi(most_chasers, chasing)
	_set_ai_enabled(false)
	director.orb_struck.disconnect(on_ai_struck)
	var ai_hit_count := 0
	for attacker in ai_hits:
		if not attacker.is_local_player:
			ai_hit_count += 1
	_check(ai_hit_count > 0, "AI 會去打必殺球（打中 %d 下，%s）" % [ai_hit_count, "打破了" if not is_instance_valid(ai_orb) or ai_orb.is_broken() else "還沒破"])
	_check(most_chasers >= 1 and most_chasers <= 2, "AI 不會全部只顧打球：同時最多 %d 隻去搶" % most_chasers)
	await _clear_finisher_field()
	await _settle()

	# ---- 8. AI 拿到三連斬會積極出手 ----
	var holder := _gm.characters[2]
	for character in _gm.characters:
		character.health.reset()
	_park_enemies()
	_ready_fighter(_player, center)
	_ready_fighter(holder, center + Vector3(5, 0, 0))
	holder.slash.finisher.grant()
	var holder_strikes := [0]
	var on_strike := func(_left: int) -> void: holder_strikes[0] += 1
	holder.slash.finisher.strike_used.connect(on_strike)
	_set_ai_enabled_for(holder, true)
	await _until(func() -> bool: return holder_strikes[0] >= 2 or not holder.slash.finisher.is_active(), 6.0)
	_set_ai_enabled_for(holder, false)
	holder.slash.finisher.strike_used.disconnect(on_strike)
	_check(holder_strikes[0] >= 2, "AI 拿到三連斬會積極出手（6 秒內出手 %d 次）" % holder_strikes[0])

	director.finisher_ended.disconnect(on_ended)
	await _finish_finisher_test(saved_drift)


## 必殺球測試收尾：清場、還原設定與時間、大家補血復活，對戰時鐘打開（接下來是完整對戰）。
func _finish_finisher_test(saved_drift: float) -> void:
	_set_ai_enabled(false)
	_cfg.finisher_orb_drift_speed = saved_drift
	await _clear_finisher_field()
	await _settle()
	for character in _gm.characters:
		if not character.is_alive():
			character.respawn(Vector3.ZERO)
		character.health.reset()
		character.slash.reset()
		character.invuln_left = 0.0
	_park_enemies()
	_place(_player, Vector3(0, 0, 3))
	await _set_match_elapsed(0.0)
	_set_match_clock_enabled(true)
	await _settle()


## 場上的必殺球、預告圈都收掉，所有人的三連斬清掉。
func _clear_finisher_field() -> void:
	for group: StringName in [FinisherOrb.GROUP, FinisherOrbDirector.WARNING_GROUP]:
		for node in get_tree().get_nodes_in_group(group):
			node.remove_from_group(group)
			node.queue_free()
	for character in _gm.characters:
		character.slash.finisher.clear(Finisher.EndReason.DEATH)
	await _frames(2)


## 兩點在地面上的距離（不看高度）。
func _flat_gap(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## AI 全開、時間快轉，玩家掛機，打到分出勝負（最後活著的人，或時間到活著的人裡擊殺最多）。
## 這場用「書和道具都有」模式，順便看 AI 撿箱子、用道具。每次死亡都檢查出局規則。
func _test_full_match() -> void:
	var saved_mode := _cfg.pickup_mode
	_cfg.pickup_mode = GameConfig.PickupMode.BOTH
	# 趣味獎的統計從這場開始算（前面單項測試的紀錄清掉）。
	_gm.match_stats.reset()
	for character in _gm.characters:
		character.kills = 0
		character.deaths = 0
	# 整場照正式規則打：圈外即死打開（單項測試期間關著）。
	_gm.safe_zone.lethal = true
	var mm := _gm.match_manager
	var cutoff: float = _cfg.zone_round_shrink_at[_cfg.no_respawn_from_round - 1]
	var rule_broken: Array[String] = []
	var eliminations := [0]
	var on_death := func(victim: SlimeCharacter, _killer: SlimeCharacter, eliminated: bool) -> void:
		var should := victim.deaths >= _cfg.lives or mm.elapsed() >= cutoff
		if eliminated != should:
			rule_broken.append("%s 第 %d 次死（第 %.0f 秒）出局=%s" % [victim.display_name, victim.deaths, mm.elapsed(), eliminated])
		if eliminated:
			eliminations[0] += 1
	mm.death_resolved.connect(on_death)
	# 單項測試用的普通電腦換回正式的打法（普通難度，不看玩家的存檔，結果才可比）。
	_give_profiles(AIProfile.pick_for_match(_gm.characters.size(), MatchSetup.Difficulty.NORMAL))
	_set_ai_enabled(true)
	_gm.feedback.base_time_scale = FAST_FORWARD
	var hits := [0]
	GameEvents.character_hit.connect(func(_v: SlimeCharacter, _a: SlimeCharacter, _d: int, _l: bool) -> void:
		hits[0] += 1)
	var books_taken := [0]
	GameEvents.book_acquired.connect(func(_c: SlimeCharacter, _t: int) -> void: books_taken[0] += 1)
	var items_taken := [0]
	GameEvents.item_acquired.connect(func(_c: SlimeCharacter, _t: int) -> void: items_taken[0] += 1)
	_item_uses.clear()
	GameEvents.item_used.connect(_record_item_use)
	var saw_shrink := [false]
	_gm.safe_zone.shrink_started.connect(func() -> void: saw_shrink[0] = true)
	var zone_shot_at: float = _cfg.zone_round_shrink_end_at[0] + 2.0
	var zone_shot_taken := false
	var shot_taken := false
	var saw_concealed := false
	var saw_flattened := false
	var deadline := Time.get_ticks_msec() + 150000
	while _gm.match_manager.is_running() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		for character in _gm.characters:
			saw_concealed = saw_concealed or _gm.stealth.is_concealed(character)
		for patch in _gm.arena.get_grass_patches():
			saw_flattened = saw_flattened or not patch.conceals()
		if not shot_taken and _gm.match_manager.time_left < _cfg.match_duration - 20.0:
			shot_taken = true
			await _mid_match_shot("15_ai_battle")
		if not zone_shot_taken and _gm.match_manager.time_left < _cfg.match_duration - zone_shot_at:
			zone_shot_taken = true
			await _mid_match_shot("31_full_match_zone")
	_gm.feedback.base_time_scale = 1.0
	mm.death_resolved.disconnect(on_death)
	var winner := _gm.match_manager.winner
	_check(not _gm.match_manager.is_running(), "對戰會結束")
	_check(rule_broken.is_empty(), "完整對戰：每次死亡都照規則出局（命用完或第 %d 圈之後）%s" % [
		_cfg.no_respawn_from_round, "" if rule_broken.is_empty() else "：" + "；".join(rule_broken),
	])
	_check(eliminations[0] > 0, "完整對戰：有人出局（共 %d 人）" % eliminations[0])
	var eliminated_alive := false
	for character in _gm.characters:
		eliminated_alive = eliminated_alive or (mm.is_eliminated(character) and character.is_alive())
	_check(not eliminated_alive, "完整對戰：出局的人到最後都沒有復活")
	_check(hits[0] > 0, "AI 會主動攻擊並命中（共命中 %d 次）" % hits[0])
	_check(books_taken[0] > 0, "完整對戰：會出技能書而且有人撿（共撿走 %d 本）" % books_taken[0])
	_check(items_taken[0] > 0, "完整對戰（書和道具都有）：會出問號箱而且有人撿（共撿 %d 個）" % items_taken[0])
	var used_names: Array[String] = []
	for use in _item_uses:
		var type: int = use["type"]
		var item_name := PowerItem.display_name(type as PowerItem.Type)
		if not (use["character"] as SlimeCharacter).is_local_player and not used_names.has(item_name):
			used_names.append(item_name)
	_check(not used_names.is_empty(), "完整對戰：AI 會用道具（用過：%s）" % "、".join(used_names))
	_check(saw_shrink[0], "完整對戰：安全區有開始縮小（結束時半徑 %.1f）" % _gm.safe_zone.radius)
	_check(saw_concealed, "完整對戰：有人躲進草叢隱身過")
	_check(saw_flattened, "完整對戰：有草叢被跳斬壓平過")
	var survivors := mm.survivors()
	var by_kills := winner != null and winner.kills >= _cfg.kill_target
	var last_one := winner != null and survivors.size() == 1 and survivors[0] == winner
	var by_time := (
		winner != null and is_zero_approx(mm.time_left) and not mm.is_eliminated(winner)
		and winner == mm.get_ranking()[0]
	)
	var how := "先拿到 %d 殺" % _cfg.kill_target if by_kills else ("最後活著的人" if last_one else "時間到，活著的人裡擊殺最多")
	_check(by_kills or last_one or by_time, "勝負判定正確：%s 獲勝（%d 殺，剩 %.0f 秒，%s）" % [
		winner.display_name if winner else "沒有人", winner.kills if winner else 0, mm.time_left, how,
	])
	_check(mm.get_ranking()[0] == winner, "結算排名第一是贏家")
	_check(_player.controls_locked, "結束後鎖住操作")
	_cfg.pickup_mode = saved_mode
	if mm.ended_by_finale:
		await _check_finale("63_decisive_finale")
	else:
		# 最後一個人是被圈扣死的（沒有擊殺者）或時間到：不放特寫，照舊直接結算。
		_check(not _gm.finale.is_playing(), "完整對戰：不是被人打死分出勝負，不放決勝特寫")
	await _real_wait(2.0)
	_check(_gm.hud._result.visible, "完整對戰：結算畫面出現")
	await _shot("16_result")
	await _check_podium("74_podium_" + ("flat" if Art.is_flat() else "cartoon"))


## 完整對戰打到一半拍一張：先回到正常速度等 0.3 秒（遊戲時間）再拍，拍完繼續快轉。
## 等的這段比賽剛好分出勝負就不拍、馬上回去：決勝特寫會把時間壓到 0.02～0.2 倍，照舊等滿 0.3 秒遊戲時間
## 要花掉一秒多的真實時間，回去檢查特寫時「停住、慢動作」兩段早就過了（2026-12-20 偶發失敗的原因：
## 那場剛好在第 62 秒拍縮圈截圖時分出勝負，檢查到的 time_scale 是 1.0）。
func _mid_match_shot(shot_name: String) -> void:
	var mm := _gm.match_manager
	_gm.feedback.base_time_scale = 1.0
	var left := 0.3
	while left > 0.0 and mm.is_running():
		await get_tree().process_frame
		left -= get_process_delta_time()
	if mm.is_running():
		await _shot(shot_name)
	_gm.feedback.base_time_scale = FAST_FORWARD


## 跑滿 180 秒，確認時間到會結束：命數調到用不完，到了不再復活的那一圈之前讓大家休戰（全員無敵），撐到時間到。
## 時間快到時把擊殺數調成前三個人同分、第四個人少一殺，時間到就進突然死亡，由 _test_sudden_death 接著檢查。
func _test_time_up() -> void:
	var saved_lives := _cfg.lives
	var saved_kill_target := _cfg.kill_target
	_cfg.lives = 999
	_cfg.kill_target = 999
	var mm := _gm.match_manager
	var cutoff: float = _cfg.zone_round_shrink_at[_cfg.no_respawn_from_round - 1]
	_gm.feedback.base_time_scale = FAST_FORWARD
	var boxes_seen := false
	var button_seen := false
	var truce := false
	var tied_kills := -1
	var odd_deaths := -1
	var deadline := Time.get_ticks_msec() + 240000
	while mm.state == MatchManager.State.PLAYING and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		boxes_seen = boxes_seen or not get_tree().get_nodes_in_group(ItemBox.GROUP).is_empty()
		button_seen = button_seen or _gm.hud.item_button.visible
		# 休戰：每一幀都補（休戰前一刻死掉的人復活時，復活無敵會把它蓋成 1.5 秒）。
		truce = mm.elapsed() >= cutoff - 2.0
		if truce:
			for character in _gm.characters:
				character.invuln_left = 1000.0
		# 時間快到：前三個人調成同分、第四個人少一殺（休戰中不會再有人死）。
		if tied_kills < 0 and mm.time_left < 1.0:
			var top := 0
			for character in _gm.characters:
				top = maxi(top, character.kills)
			tied_kills = top + 1
			for i in _gm.characters.size():
				_gm.characters[i].kills = tied_kills if i < 3 else tied_kills - 1
			odd_deaths = _gm.characters[3].deaths
	_gm.feedback.base_time_scale = 1.0
	_check(is_zero_approx(mm.time_left), "180 秒時間到，計時器歸零")
	_check(
		absf(_gm.safe_zone.radius - _cfg.zone_round_radius.back()) < 0.01,
		"跑滿時間後安全區停在最後一圈的半徑（%.1f）" % _gm.safe_zone.radius,
	)
	_check(
		boxes_seen == _cfg.items_enabled() and button_seen == _cfg.items_enabled(),
		"整場撿取模式 %s：問號箱%s出現、道具鈕%s出現" % [
			GameConfig.PickupMode.keys()[_cfg.pickup_mode],
			"有" if boxes_seen else "沒有", "有" if button_seen else "沒有",
		],
	)
	await _test_sudden_death(tied_kills, odd_deaths)
	_cfg.lives = saved_lives
	_cfg.kill_target = saved_kill_target


## 突然死亡：時間到前三個人同分（tied_kills 殺），第四個人少一殺（調分數那時死過 odd_deaths 次）。
## 命數與目標殺數還是 _test_time_up 調的用不完，測完才還原。
## 依序檢查：同分的三人留下、第四人出局 → 大字預告（截圖）→ 血變 1、HUD 血條看得出來 → 天上自己掉炸彈、越掉越快（截圖）
## → 不出書、不出問號箱（木箱打碎也不掉）、不出必殺球、不觸發場地事件 → 炸死不算擊殺 → AI 會躲預告圈
## → 玩家打死最後的對手獲勝、放決勝特寫、只結束一次、炸彈收掉 → 頒獎台。
func _test_sudden_death(tied_kills: int, odd_deaths: int) -> void:
	var mm := _gm.match_manager
	var sd := _gm.sudden_death
	var style := "flat" if Art.is_flat() else "cartoon"
	var fighters: Array[SlimeCharacter] = [_gm.characters[0], _gm.characters[1], _gm.characters[2]]
	var odd := _gm.characters[3]
	var ended_count := [0]
	var count_end := func(_w: SlimeCharacter) -> void: ended_count[0] += 1
	mm.match_ended.connect(count_end)
	var orb_events := [0]
	var count_orb := func(_x: Variant) -> void: orb_events[0] += 1
	_gm.finisher_director.orb_warned.connect(count_orb)
	_gm.finisher_director.orb_spawned.connect(count_orb)
	_set_ai_enabled(false)
	# 休戰的無敵先留著（時間到時可能有人站在圈外，一解除就被圈扣死）：等大家落地，搬進安全區再說。
	await _until(func() -> bool:
		for character in fighters:
			if character.state != SlimeCharacter.State.FREE:
				return false
		return true, 2.0)
	var center := _gm.safe_zone.center
	_place(fighters[0], center + Vector3(-2.5, 0, -1.0))
	_place(fighters[1], center + Vector3(2.5, 0, -1.0))
	_place(fighters[2], center + Vector3(0.0, 0, 2.5))
	_gm.camera_rig.snap_to_target()

	var same := sd.fighters.size() == 3
	for character in fighters:
		same = same and sd.fighters.has(character)
	_check(
		mm.is_sudden_death() and sd.phase == SuddenDeath.Phase.ANNOUNCE and same,
		"時間到三人同分（%d 殺）：這三人進突然死亡" % tied_kills,
	)
	_check(
		mm.is_eliminated(odd) and not odd.is_alive() and odd.deaths == odd_deaths,
		"沒同分的人（%s，%d 殺）出局退場，不算死亡次數" % [odd.display_name, odd.kills],
	)
	_check(_gm.hud._timer_label.text == "突然死亡", "計時器寫「突然死亡」（%s）" % _gm.hud._timer_label.text)
	var sd_hud := _gm.hud.find_child("SuddenDeathHud", true, false) as SuddenDeathHud
	var all_locked := true
	for character in fighters:
		all_locked = all_locked and character.controls_locked and not character.health.one_hit
	_check(all_locked, "預告期間大家停手，血還沒變")
	await _real_wait(0.4)
	_check(sd_hud != null and sd_hud.is_showing(), "畫面中間蓋出「突然死亡！」大字")
	await _shot("70_sudden_death_title_" + style)

	await _until(func() -> bool: return sd.phase == SuddenDeath.Phase.BOMBS, _cfg.sudden_death_announce_time + 2.0)
	var one_hit := true
	for character in fighters:
		one_hit = one_hit and character.health.hp == _cfg.sudden_death_hp and character.health.one_hit and not character.controls_locked
	_check(one_hit, "預告完：留下的人血都變成 %d（一擊就倒），可以動了" % _cfg.sudden_death_hp)
	await _frames(2)
	var notice := _hud_label("Notice")
	_check(notice.visible and notice.text == GameHUD.ONE_HIT_TEXT, "時間下面的小字寫「%s」" % notice.text)

	# 天上自己會掉炸彈：三個人都還無敵，看炸彈掉幾顆、間隔有沒有越來越短。
	var drops_before := sd.bombs_dropped
	var books_before := get_tree().get_nodes_in_group(BookPickup.GROUP).size()
	var boxes_before := get_tree().get_nodes_in_group(ItemBox.GROUP).size()
	# 出書、出箱的計時直接歸零：突然死亡期間照樣不能出。
	_gm.book_spawner._spawn_left = 0.0
	_gm.item_spawner._spawn_left = 0.0
	await _until(func() -> bool: return sd.bombs_dropped >= drops_before + 3, 8.0)
	_check(sd.bombs_dropped >= drops_before + 3, "天上自己會掉炸彈（掉了 %d 顆）" % (sd.bombs_dropped - drops_before))
	_check(
		sd.interval_at(0.0) > sd.interval_at(_cfg.bomb_interval_ramp_time * 0.5)
		and sd.interval_at(_cfg.bomb_interval_ramp_time * 0.5) > sd.interval_at(_cfg.bomb_interval_ramp_time),
		"掉炸彈越來越快（間隔 %.2f → %.2f → %.2f 秒）" % [
			sd.interval_at(0.0), sd.interval_at(_cfg.bomb_interval_ramp_time * 0.5), sd.interval_at(_cfg.bomb_interval_ramp_time),
		],
	)
	var crate: Crate = null
	for node in get_tree().get_nodes_in_group(Crate.GROUP):
		if (node as Crate).is_standing():
			crate = node
	if crate != null:
		crate.smash()
	await _frames(3)
	_check(
		get_tree().get_nodes_in_group(BookPickup.GROUP).size() <= books_before
		and get_tree().get_nodes_in_group(ItemBox.GROUP).size() <= boxes_before,
		"突然死亡期間不出技能書、不出問號箱（木箱打碎也不掉：%s）" % ("有打碎一個" if crate != null else "場上沒有木箱"),
	)
	_check(
		orb_events[0] == 0 and not _gm.stage_events.is_announcing() and not _gm.stage_events.is_active(),
		"突然死亡期間不出必殺球、不觸發場地事件",
	)

	# 停掉自動掉炸彈，等場上的炸完，接下來自己丟。
	var saved_interval := [_cfg.bomb_interval_start, _cfg.bomb_interval_min]
	_cfg.bomb_interval_start = 999.0
	_cfg.bomb_interval_min = 999.0
	sd._next_bomb_left = 999.0
	await _until(func() -> bool: return sd.pending_bombs().is_empty(), _cfg.bomb_warning_time + 1.0)
	await _until(func() -> bool:
		for character in fighters:
			if character.state != SlimeCharacter.State.FREE:
				return false
		return true, 3.0)
	_place(_player, center + Vector3(-2.5, 0, -1.0))
	_place(fighters[1], center + Vector3(2.5, 0, -1.0))
	_place(fighters[2], center + Vector3(0.0, 0, 2.5))
	for character in fighters:
		character.invuln_left = 0.0
	await _frames(2)

	# 炸死不算任何人的擊殺。
	var victim := fighters[2]
	var kills_before := 0
	for character in _gm.characters:
		kills_before += character.kills
	var victim_bomb := sd.drop_bomb_at(victim.global_position)
	# 截圖：預告圈快蓋滿、炸彈掉到一半（大家沒有無敵，身體不會閃）。
	await _until(func() -> bool: return not is_instance_valid(victim_bomb) or victim_bomb.warning_progress() > 0.93, _cfg.bomb_warning_time + 1.0)
	await _shot("71_sudden_death_bomb_" + style)
	await _until(func() -> bool: return not victim.is_alive(), _cfg.bomb_warning_time + 1.0)
	var kills_after := 0
	for character in _gm.characters:
		kills_after += character.kills
	_check(not victim.is_alive() and mm.is_eliminated(victim), "站在預告圈裡的人被炸死、出局（%s）" % victim.display_name)
	_check(kills_after == kills_before, "炸死不算任何人的擊殺（擊殺總數 %d → %d）" % [kills_before, kills_after])
	_check(mm.is_sudden_death() and ended_count[0] == 0, "還剩兩個人，突然死亡繼續")

	# AI 會躲炸彈：玩家無敵（AI 不打無敵的人），炸彈丟在 AI 腳下。
	var dodger := fighters[1]
	_player.invuln_left = 1000.0
	_set_ai_enabled_for(dodger, true)
	var dodge_from := dodger.global_position
	sd.drop_bomb_at(dodge_from)
	await _until(func() -> bool: return sd.pending_bombs().is_empty(), _cfg.bomb_warning_time + 1.0)
	_check(
		dodger.is_alive() and dodger.flat_distance_to(dodge_from) > _cfg.bomb_radius,
		"AI 會躲炸彈預告圈（跑開 %.1f 公尺）" % dodger.flat_distance_to(dodge_from),
	)
	_set_ai_enabled_for(dodger, false)
	_cfg.bomb_interval_start = saved_interval[0]
	_cfg.bomb_interval_min = saved_interval[1]

	# 玩家打死最後的對手：獲勝、放決勝特寫、只結束一次。
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE and dodger.state == SlimeCharacter.State.FREE, 3.0)
	_place(_player, center + Vector3(-1.5, 0, 0.0))
	_place(dodger, center + Vector3(1.5, 0, 0.0))
	_player.invuln_left = 0.0
	dodger.invuln_left = 0.0
	_player.slash.reset()
	await _frames(2)
	_check(_cast(_player, dodger.global_position), "突然死亡：玩家對最後的對手出手")
	await _until(func() -> bool: return not mm.is_running(), 3.0)
	_check(
		mm.winner == _player and mm.ended_by_finale and _player.kills == tied_kills + 1,
		"突然死亡：先打死對手的人獲勝（%s，%d 殺），這一殺放決勝特寫" % [
			mm.winner.display_name if mm.winner else "沒有人", _player.kills,
		],
	)
	await _check_finale("72_sudden_death_finale_" + style)
	_check(ended_count[0] == 1, "突然死亡：整場只結束一次（match_ended %d 次）" % ended_count[0])
	_check(sd.pending_bombs().is_empty(), "比賽結束後場上沒有炸彈")
	mm.match_ended.disconnect(count_end)
	await _real_wait(1.0)
	_check(_gm.hud._result.visible, "時間到：結算畫面出現")
	await _check_podium("73_sudden_death_podium_" + style)
	await _shot("17_time_up_result")


## 頒獎台：前三名照排名站上一、二、三名的台子（第一名的台子最高），至少發出 2 個趣味獎，
## 每個獎的得主跟整場統計一致（他的數字唯一最高）。
func _check_podium(shot_name: String) -> void:
	var mm := _gm.match_manager
	var result := _gm.hud._result
	var ranking := mm.get_ranking()
	var top := ranking.slice(0, 3)
	var names := PackedStringArray()
	for character in result.podium_characters:
		names.append(character.display_name)
	_check(result.podium_characters == top, "頒獎台：前三名照排名站上台（%s）" % "、".join(names))
	await _real_wait(1.2)
	var heights: Array[float] = []
	for place in 3:
		var block: Control = null
		var slot := result.find_child("PodiumSlot%d" % (place + 1), true, false)
		if slot != null:
			block = slot.find_child("Block", true, false) as Control
		heights.append(block.size.y if block != null else -1.0)
	_check(
		heights[0] > heights[1] and heights[1] > heights[2] and heights[2] > 0.0,
		"頒獎台：第一名的台子最高、第三名最矮（%.0f／%.0f／%.0f）" % [heights[0], heights[1], heights[2]],
	)
	var stats := _gm.match_stats
	var lines := PackedStringArray()
	var consistent := true
	for award in result.awards:
		var winner: SlimeCharacter = award["winner"]
		var award_id: StringName = award["id"]
		var best := stats.value_of(award_id, winner)
		for character in _gm.characters:
			if character != winner and stats.value_of(award_id, character) >= best:
				consistent = false
		consistent = consistent and best > 0.0 and stats.winner_of(award_id) == winner
		lines.append("%s %s %s" % [award["title"], winner.display_name, award["detail"]])
	_check(result.awards.size() >= 2, "頒獎台：發出 %d 個趣味獎（%s）" % [result.awards.size(), "；".join(lines)])
	_check(consistent, "頒獎台：趣味獎得主跟整場統計一致")
	await _shot(shot_name)


## 「再來一局」之後：應該是一場全新的對戰。
func _test_after_restart() -> void:
	var total_kills := 0
	for character in _gm.characters:
		total_kills += character.kills
	_check(_gm.match_manager.is_running(), "再來一局：新的一場開始了")
	_check(_gm.match_manager.time_left > _cfg.match_duration - 2.0, "再來一局：計時器重設（%.0f 秒）" % _gm.match_manager.time_left)
	_check(total_kills == 0, "再來一局：擊殺數歸零")
	var total_deaths := 0
	for character in _gm.characters:
		total_deaths += character.deaths
	_check(
		total_deaths == 0 and _gm.match_manager.survivors().size() == _gm.characters.size(),
		"再來一局：命數回滿、沒有人出局",
	)
	_check(not _player.controls_locked and _player.is_alive(), "再來一局：玩家可以操作")
	_check(is_equal_approx(Engine.time_scale, 1.0), "再來一局：時間速度正常")
	_check(_gm.hud.move_stick.visible and _gm.hud.aim_stick.visible, "再來一局：搖桿回來了")

	# 另一種贏法：還有好幾個人活著，誰先拿到目標殺數就直接贏。
	var mm := _gm.match_manager
	_player.kills = _cfg.kill_target - 1
	_dummy.invuln_left = 0.0
	_dummy.receive_hit(_player, _cfg.max_hp, Vector3.RIGHT)
	_check(
		not mm.is_running() and mm.winner == _player and mm.survivors().size() == _gm.characters.size(),
		"先拿到 %d 殺直接獲勝（場上 %d 人都還沒出局）" % [_cfg.kill_target, mm.survivors().size()],
	)
	_check(mm.ended_by_finale, "先拿到 %d 殺：這一殺是決勝一擊，放特寫" % _cfg.kill_target)
	await _check_finale("64_decisive_finale_kill_target")


## 決勝一擊特寫：比賽一結束就在放、還沒跳結算；停住 → 慢動作推近壓暗 → 蓋出「決勝！」（這時截圖）
## → 放完才跳結算。慢動作期間再有人死也不會再結束一次。
func _check_finale(shot_name: String) -> void:
	var mm := _gm.match_manager
	var finale := _gm.finale
	var result := _gm.hud._result
	_check(finale.is_playing() and not result.visible, "決勝一擊：比賽一結束先放特寫，還沒跳結算")
	var ended_count := [0]
	var count_end := func(_w: SlimeCharacter) -> void: ended_count[0] += 1
	mm.match_ended.connect(count_end)
	await _real_wait(_cfg.finale_freeze_time * 0.5)
	_check(
		Engine.time_scale <= _cfg.finale_freeze_scale + 0.001,
		"決勝一擊：先停住（time_scale %.3f）" % Engine.time_scale,
	)
	await _until(func() -> bool: return finale.title_shown(), 5.0)
	await _real_wait(0.25)
	var dim: float = finale._dim_material.get_shader_parameter(&"dim")
	_check(
		finale.title_shown() and Engine.time_scale < 1.0 and _gm.camera_rig.zoom_factor() > 1.3 and dim > 0.3,
		"決勝一擊：慢動作中蓋出「決勝！」（time_scale %.2f、鏡頭 %.2f 倍、壓暗 %.2f）" % [
			Engine.time_scale, _gm.camera_rig.zoom_factor(), dim,
		],
	)
	_check(not result.visible, "決勝一擊：大字出來時還沒跳結算")
	# 特寫期間又有人死（例如被打出圈）不會再結束一次。
	var bystander: SlimeCharacter = null
	for character in _gm.characters:
		if character.is_alive() and not character.is_invulnerable() and character != finale._killer:
			bystander = character
	if bystander != null:
		bystander.receive_hit(finale._killer, bystander.health.max_hp, Vector3.RIGHT)
	await _shot(shot_name)
	await _until(func() -> bool: return not finale.is_playing(), 6.0)
	await _until(func() -> bool: return result.visible, 2.0)
	_check(
		not finale.is_playing() and result.visible and ended_count[0] == 1,
		"決勝一擊：特寫放完才跳結算，只結束一次（match_ended %d 次）" % ended_count[0],
	)
	mm.match_ended.disconnect(count_end)
	await _real_wait(0.4)
	_check(is_equal_approx(Engine.time_scale, 1.0), "決勝一擊：放完時間速度恢復")


# ---------- 工具 ----------

## 場地事件（地板塌陷、強風、草叢起火）：排程、HUD 預告、坑擋路、落坑即死（擊殺歸屬、下沉畫面、復活）、風推位移、起火扣血與現形、長回來。
## 測試直接指定事件、方向、格子與草叢，不靠隨機。為了不拖太久，測試期間把幾個秒數調短，測完還原。
func _test_stage_events() -> void:
	var events := _gm.stage_events
	_park_enemies()
	await _clear_pickups()
	await _settle()
	var saved_wind := _cfg.wind_duration
	var saved_open := _cfg.pit_open_time
	var saved_burn := _cfg.fire_burn_time
	var saved_regrow := _cfg.fire_regrow_time
	_cfg.wind_duration = 6.0
	_cfg.pit_open_time = 3.0
	_cfg.fire_burn_time = 3.0
	_cfg.fire_regrow_time = 2.0
	var dummy := _dummy
	var max_hp := dummy.health.max_hp

	# 排程：時間在設定區間裡，整段（含預告）不碰縮圈正在縮的時段；單項測試期間（對戰計時停住）不會自己發。
	var start := events.scheduled_start()
	_check(
		start >= _cfg.stage_event_time_min and start <= _cfg.stage_event_time_max,
		"場地事件排在 %.0f～%.0f 秒（這場第 %.1f 秒，%s）" % [
			_cfg.stage_event_time_min, _cfg.stage_event_time_max, start, events.title_of(events.scheduled_kind()),
		],
	)
	var span_from := start - _cfg.stage_event_announce_time
	var span_to := start + events._main_duration(events.scheduled_kind())
	_check(not events._overlaps_shrink(span_from, span_to), "場地事件（含預告）避開縮圈正在縮的時段（%.1f～%.1f 秒）" % [span_from, span_to])
	_check(not events.is_announcing() and not events.is_active(), "對戰計時停住時不會自己發場地事件")

	# ---- 強風（走 HUD 預告）----
	events.announce(StageEvents.Kind.WIND)
	events.wind_direction = Vector3.RIGHT
	await _frames(3)
	var title := _hud_label("StageEventTitle")
	_check(
		title.is_visible_in_tree() and title.text.contains("強風") and title.text.contains("秒後"),
		"場地事件預告：小字寫事件名稱與幾秒後（%s）" % title.text,
	)
	_check_middle_clear("強風預告")
	_check(not events.is_wind_blowing(), "預告期間還沒開始吹")
	await _shot("70_stage_announce")
	await _until(events.is_wind_blowing, _cfg.stage_event_announce_time + 1.5)
	_check(events.is_wind_blowing(), "預告 %.0f 秒後強風開始" % _cfg.stage_event_announce_time)

	# 位置照 16 公尺場地挑（避開草叢與木箱）：z = -0.3 這一排左右都是空地。
	_ready_fighter(dummy, Vector3(-6, 0, -0.3))
	dummy.move_input = Vector2.ZERO
	await _frames(2)
	var drift_from := dummy.global_position
	await _wait(1.0)
	var drift := dummy.global_position - drift_from
	_check(
		drift.x > _cfg.wind_walk_speed * 0.6 and absf(drift.z) < 0.2,
		"強風：站著不動也被往風向推（1 秒 %.2f 公尺）" % drift.x,
	)
	_gm.camera_rig.snap_to_target()
	await _shot("71_stage_wind")

	_ready_fighter(dummy, Vector3(-6, 0, -0.3))
	dummy.move_input = Vector2(1, 0)
	await _frames(1)
	var with_from := dummy.global_position.x
	await _wait(0.6)
	var with_wind := dummy.global_position.x - with_from
	_ready_fighter(dummy, Vector3(4, 0, -0.3))
	dummy.move_input = Vector2(-1, 0)
	await _frames(1)
	var against_from := dummy.global_position.x
	await _wait(0.6)
	var against := against_from - dummy.global_position.x
	dummy.move_input = Vector2.ZERO
	_check(
		with_wind > against + _cfg.wind_walk_speed * 0.6,
		"強風：順風走比逆風走快（0.6 秒 %.2f 對 %.2f 公尺）" % [with_wind, against],
	)

	# 擊飛往風向偏：往下（+Z）擊飛，同時被往右吹。用跟擊飛同一套的 push_away。
	_ready_fighter(dummy, Vector3(-5.5, 0, -1.0))
	await _frames(1)
	var kb_from := dummy.global_position
	dummy.push_away(Vector3.BACK, 5.0)
	await _until(func() -> bool: return dummy.state != SlimeCharacter.State.KNOCKBACK, 3.0)
	var kb := dummy.global_position - kb_from
	_check(
		kb.z > 3.0 and kb.x > _cfg.wind_knockback_speed * _cfg.knockback_time * 0.5,
		"強風：擊飛往風向偏（往下 %.1f、往右偏 %.1f 公尺）" % [kb.z, kb.x],
	)

	# 撞牆不扣血。
	_ready_fighter(dummy, Vector3(_cfg.arena_half_size - 1.0, 0, 0))
	await _wait(1.0)
	_check(
		dummy.health.hp == max_hp and dummy.global_position.x <= _cfg.arena_half_size - _cfg.body_radius + 0.01,
		"強風把人吹到牆邊：被牆擋住、不扣血",
	)
	await _until(func() -> bool: return not events.is_wind_blowing(), _cfg.wind_duration + 1.0)
	_check(not events.is_wind_blowing(), "強風 %.0f 秒後停" % _cfg.wind_duration)
	_ready_fighter(dummy, Vector3(-6, 0, -0.3))
	await _frames(2)
	var calm_from := dummy.global_position
	await _wait(0.5)
	_check(dummy.global_position.distance_to(calm_from) < 0.05, "風停了就不再推")
	await _until(func() -> bool: return not events.is_active(), 2.0)

	# ---- 地板塌陷 ----
	# 16 公尺場地（13x13 格）中間偏下的兩格，左右各有兩格以上空地、離草叢與木箱都遠。
	# 這兩格的坑在整段測試中都要開著（測完 clear_all 收掉），所以留久一點；長回來改用後面「坑開在腳下」那格（留得短）測。
	_cfg.pit_open_time = 30.0
	var pit_cell := Vector2i(6, 8)
	var pit_center := _gm.arena.cell_center(pit_cell)
	var cells: Array[Vector2i] = [pit_cell, Vector2i(6, 9)]
	events.start_pits(cells)
	var pits := events.get_pits().duplicate()
	var main_pit: StagePit = pits[0]
	_check(pits.size() == 2 and main_pit.state == StagePit.State.CRACKING, "地板塌陷：指定的兩格先裂開警告")
	_check(StageEvents.hazard_at(get_tree(), pit_center, 0.0), "裂開中的地板算危險區")
	await _wait(1.0)
	_place(_player, pit_center + Vector3(0, 0, 3.5))
	_gm.camera_rig.snap_to_target()
	await _shot("72_stage_pit_crack")
	await _until(main_pit.is_open, _cfg.pit_crack_time + 1.0)
	_check(main_pit.is_open(), "裂開 %.0f 秒後變成坑" % _cfg.pit_crack_time)

	# 擋路：往坑走被擋在坑邊。
	_ready_fighter(dummy, pit_center + Vector3(-2.2, 0, 0))
	dummy.move_input = Vector2(1, 0)
	await _wait(1.0)
	dummy.move_input = Vector2.ZERO
	var gap := main_pit.distance_to_point(dummy.global_position)
	_check(
		gap >= _cfg.body_radius - 0.08 and dummy.health.hp == max_hp,
		"坑擋路：往坑走被擋在坑邊（身體中心離坑 %.2f 公尺），不扣血" % gap,
	)
	await _shot("73_stage_pit_open")
	var ai := _gm._find_ai_controller(dummy)
	_ready_fighter(dummy, pit_center + Vector3(-2.0, 0, 0.05))
	var steered: Vector3 = ai._avoid_stage_hazards(Vector3.RIGHT)
	_check(
		steered.length() > 0.9 and steered.dot(Vector3.RIGHT) < 0.75,
		"AI 繞坑：正對著坑走會轉向（方向 %s）" % steered,
	)

	# 掉進坑直接死（不扣血彈出）。先測自己掉進去：被推開（沒有攻擊者）落進坑，不算任何人的擊殺。
	var falls: Array[SlimeCharacter] = []
	var on_fall := func(character: SlimeCharacter) -> void: falls.append(character)
	events.pit_fallen.connect(on_fall)
	var pit_kills: Array = []
	var on_pit_killed := func(victim: SlimeCharacter, killer: SlimeCharacter) -> void: pit_kills.append([victim, killer])
	GameEvents.pit_killed.connect(on_pit_killed)
	var respawn_label := _hud_label("RespawnLabel")
	var kills_before := _total_kills()
	await _until(func() -> bool: return not _has_vfx_named("death_poof"), 3.0)
	_ready_fighter(dummy, pit_center + Vector3(-2.5, 0, 0))
	_gm.camera_rig.snap_to_target()
	await _frames(1)
	dummy.push_away(Vector3.RIGHT, 2.5)
	await _until(func() -> bool: return falls.has(dummy), 2.0)
	_check(
		falls.has(dummy) and not dummy.is_alive() and dummy.pit_death and not dummy.zone_death,
		"擊飛落進坑：直接死（不是扣血彈出來）",
	)
	_check(
		pit_kills.size() == 1 and pit_kills[0][0] == dummy and pit_kills[0][1] == null and _total_kills() == kills_before,
		"自己掉進坑（沒有人打飛）不算任何人的擊殺",
	)
	# 下沉途中：身體往坑中心滑、縮小、沉到地板下面，影子收掉；死掉的人頭上不畫名牌血條（WorldOverlay 只畫活人）。
	await _wait(0.28)
	var sink_depth := dummy.visual.pit_fall_depth()
	var sink_scale := dummy.visual._squash.scale.y
	_check(
		dummy.visual.is_pit_falling() and sink_depth > 0.15 and sink_scale < 0.9
		and dummy.visual._height_pivot.visible and not dummy.visual._shadow.visible,
		"掉坑的畫面：史萊姆縮小沉進坑裡（沉了 %.2f 公尺、縮到 %.2f 倍），影子收掉" % [sink_depth, sink_scale],
	)
	await _shot("73b_stage_pit_sink")
	var scene_root := events.get_parent()
	await _until(func() -> bool: return not dummy.visual._height_pivot.visible, 2.0)
	await _frames(2)
	# 那團煙面向鏡頭，為了不插進地板會沿視線往鏡頭挪一點，所以位置只比「在那一格坑附近」。
	var smoke: SpriteVfx = null
	for child in scene_root.get_children():
		if child is SpriteVfx and String(child.name).contains("dust_puff") and main_pit.distance_to_point(child.position) < 0.3:
			smoke = child
	_check(
		not dummy.visual._height_pivot.visible and smoke != null and not _has_vfx_named("death_poof"),
		"沉下去之後：身體收掉、坑口冒一團煙（%s），不放被打死的爆開煙霧（%s）" % [smoke != null, _feedback_fx_names()],
	)
	_check(main_pit.contains(dummy.global_position), "掉坑的人沒有被彈出坑外")
	# 死後正常復活：外觀還原（位置、旋轉、縮放）、復活點不在坑上。
	await _until(func() -> bool: return dummy.is_alive(), _cfg.respawn_delay + 2.0)
	await _wait(0.8)
	var look := dummy.visual
	_check(
		dummy.is_alive() and not dummy.pit_death and look._height_pivot.visible and look._shadow.visible
		and Vector2(look._height_pivot.position.x, look._height_pivot.position.z).length() < 0.001
		and absf(look._spin.rotation.y) < 0.001 and look.pit_fall_depth() == 0.0
		and absf(look._squash.scale.y - 1.0) < 0.15 and absf(look._squash.scale.x - 1.0) < 0.15,
		"掉坑死後正常復活，外觀還原（縮放 %.2f、水平偏移 %.3f、旋轉 %.3f）" % [
			look._squash.scale.y, Vector2(look._height_pivot.position.x, look._height_pivot.position.z).length(), look._spin.rotation.y,
		],
	)
	_check(
		not StageEvents.hazard_at(get_tree(), dummy.global_position, _cfg.body_radius - 0.01),
		"掉坑死後的復活點不在坑上",
	)
	# 復活點剛好挑在坑上：會被挪到坑邊，不會一復活又掉進去。
	dummy.respawn(pit_center)
	await _frames(3)
	_check(
		dummy.is_alive() and not StageEvents.hazard_at(get_tree(), dummy.global_position, _cfg.body_radius - 0.01),
		"復活點落在坑上：挪到坑邊（離坑 %.2f 公尺），沒有掉進去" % main_pit.distance_to_point(dummy.global_position),
	)

	# 復活無敵擋不住掉坑（跟圈外即死一樣）。
	_ready_fighter(dummy, pit_center + Vector3(-2.5, 0, 0))
	dummy.invuln_left = 5.0
	await _frames(1)
	falls.clear()
	dummy.push_away(Vector3.RIGHT, 2.5)
	await _until(func() -> bool: return falls.has(dummy), 2.0)
	_check(falls.has(dummy) and not dummy.is_alive() and dummy.pit_death, "復活無敵中被推進坑一樣死（坑不認無敵）")
	await _until(func() -> bool: return dummy.is_alive(), _cfg.respawn_delay + 2.0)

	# 跳斬落進坑：自己跳進去，死、HUD 寫掉進地洞、不算任何人的擊殺。
	_park_enemies()
	_ready_fighter(_player, pit_center + Vector3(4.5, 0, 0))
	await _frames(1)
	falls.clear()
	pit_kills.clear()
	kills_before = _total_kills()
	_cast(_player, pit_center)
	await _until(func() -> bool: return falls.has(_player), 3.0)
	await _frames(2)
	_check(
		falls.has(_player) and not _player.is_alive() and _player.pit_death and main_pit.contains(_player.global_position),
		"跳斬落進坑：直接死，沒有彈出來",
	)
	_check(
		pit_kills.size() == 1 and pit_kills[0][1] == null and _total_kills() == kills_before,
		"自己跳進坑不算任何人的擊殺",
	)
	_check(
		respawn_label.visible and respawn_label.text.begins_with(GameHUD.PIT_DEATH_TEXT),
		"玩家自己掉進坑，小字寫「%s」" % respawn_label.text,
	)
	await _until(func() -> bool: return _player.is_alive(), _cfg.respawn_delay + 2.0)
	await _settle()

	# 被人打飛進坑：算打飛他的人的擊殺（跟打出圈同一套）。直接對假人下一記玩家的跳斬命中（往左飛），
	# 起點離坑剛好是這一下會飛的距離，落點就是坑中心。
	var fly := _cfg.knockback_distance * Knockback.hurt_multiplier(float(max_hp - 1) / max_hp)
	_ready_fighter(_player, pit_center + Vector3(0, 0, 3.5))
	_ready_fighter(dummy, pit_center + Vector3(fly, 0, 0))
	_gm.camera_rig.snap_to_target()
	await _frames(2)
	falls.clear()
	pit_kills.clear()
	var player_kills := _player.kills
	dummy.receive_hit(_player, 1, Vector3.LEFT)
	await _until(func() -> bool: return falls.has(dummy), 3.0)
	await _frames(2)
	_check(
		not dummy.is_alive() and dummy.pit_death and pit_kills.size() == 1 and pit_kills[0][1] == _player,
		"被打飛落進坑：算打飛他的人的擊殺",
	)
	_check(_player.kills == player_kills + 1, "把人打進坑的人擊殺數 +1（%d → %d）" % [player_kills, _player.kills])
	_check_middle_clear("把人打進坑")
	await _until(func() -> bool: return dummy.is_alive(), _cfg.respawn_delay + 2.0)
	await _settle()

	# 反過來：玩家被假人打飛進坑，HUD 寫被誰打進地洞。
	_ready_fighter(dummy, pit_center + Vector3(0, 0, 3.5))
	_ready_fighter(_player, pit_center + Vector3(fly, 0, 0))
	await _frames(2)
	falls.clear()
	var dummy_kills := dummy.kills
	_player.receive_hit(dummy, 1, Vector3.LEFT)
	await _until(func() -> bool: return falls.has(_player), 3.0)
	await _frames(2)
	_check(
		not _player.is_alive() and _player.pit_death and dummy.kills == dummy_kills + 1
		and respawn_label.visible and respawn_label.text.begins_with(GameHUD.PIT_KILLED_TEXT % dummy.display_name),
		"玩家被打進坑：算對方的擊殺，小字寫「%s」" % respawn_label.text,
	)
	await _until(func() -> bool: return _player.is_alive(), _cfg.respawn_delay + 2.0)
	await _settle()
	GameEvents.pit_killed.disconnect(on_pit_killed)

	# 坑開在腳下沒走開：一樣掉進去死。
	# 坑開在腳下的那格：右邊中段的空地，離上面兩格坑四格遠。只留 1.5 秒，順便測長回來。
	_cfg.pit_open_time = 1.5
	var under_cell := Vector2i(10, 6)
	var under_center := _gm.arena.cell_center(under_cell)
	var under_cells: Array[Vector2i] = [under_cell]
	_ready_fighter(dummy, _gm.arena.cell_center(under_cell))
	await _frames(1)
	falls.clear()
	events.start_pits(under_cells)
	await _until(func() -> bool: return falls.has(dummy), _cfg.pit_crack_time + 1.5)
	_check(
		falls.has(dummy) and not dummy.is_alive() and dummy.pit_death,
		"坑開在腳下沒走開：掉進去死",
	)
	events.pit_fallen.disconnect(on_fall)

	# 長回來：腳下那格坑（留 1.5 秒）自己收掉、不算危險區、走得過去。上面兩格坑還開著（留 30 秒）。
	var under_gone := func() -> bool: return not events.is_hazard(under_center, 0.0) and events.open_pit_at(under_center) == null
	await _until(under_gone, _cfg.pit_crack_time + _cfg.pit_open_time + StagePit.CLOSE_TIME + 2.0)
	_check(
		under_gone.call() and main_pit.is_open(),
		"坑 %.1f 秒後長回來（還沒到時間的坑照樣開著；腳下那格收掉 %s、上面的坑開著 %s）" % [
			_cfg.pit_open_time, under_gone.call(), main_pit.is_open(),
		],
	)
	await _until(func() -> bool: return dummy.is_alive(), _cfg.respawn_delay + 2.0)
	_ready_fighter(dummy, under_center + Vector3(-2.2, 0, 0))
	dummy.move_input = Vector2(1, 0)
	await _wait(0.8)
	dummy.move_input = Vector2.ZERO
	_check(dummy.global_position.x > under_center.x + 0.3, "坑長回來之後走得過去")
	# 剩下的坑收掉：碰撞層的坑位元也跟著拿掉。
	events.clear_all()
	await _frames(2)
	_check(
		events.get_pits().is_empty() and dummy.collision_mask & StagePit.LAYER == 0,
		"坑都收掉後，角色不再撞得到坑的碰撞層",
	)

	# ---- 草叢起火 ----
	var patch := _gm.arena.get_grass_patches()[0]
	var inside := patch.global_position
	_park_enemies()
	_ready_fighter(dummy, inside)
	_place(_player, inside + Vector3(0, 0, 4.0))
	_gm.camera_rig.snap_to_target()
	await _frames(3)
	_check(_gm.stealth.is_concealed(dummy), "起火前：草叢裡的人是隱身的")
	var patches: Array[GrassPatch] = [patch]
	events.start_fire(patches)
	var fire := events.get_fires()[0]
	await _wait(0.8)
	_check(
		_gm.stealth.is_concealed(dummy) and dummy.health.hp == max_hp and events.is_hazard(inside, 0.0),
		"冒煙警告中：還藏得住、不扣血，算危險區",
	)
	await _shot("74_stage_fire_smoke")
	await _until(fire.is_burning, _cfg.fire_smoke_time + 1.0)
	await _frames(2)
	_check(fire.is_burning() and not _gm.stealth.is_concealed(dummy), "燒起來：草叢裡的人被逼現形")
	var hp_start := dummy.health.hp
	await _wait(_cfg.fire_damage_interval * 2.0 + 0.2)
	_check(
		hp_start - dummy.health.hp >= _cfg.fire_damage * 2,
		"燒起來：待在裡面一直扣血（%.1f 秒扣了 %d）" % [_cfg.fire_damage_interval * 2.0 + 0.2, hp_start - dummy.health.hp],
	)
	await _shot("75_stage_fire_burn")
	_set_ai_enabled_for(dummy, true)
	await _until(func() -> bool: return not patch.contains(dummy.global_position), 3.0)
	_check(not patch.contains(dummy.global_position), "AI 會離開著火的草叢")
	_set_ai_enabled_for(dummy, false)
	# AI 關掉時它可能正在跳斬（或被打飛）：等它落地回到自由狀態，不然後面擺回草裡會被那一下帶走。
	await _until(func() -> bool: return dummy.state == SlimeCharacter.State.FREE, 3.0)

	await _until(fire.is_burnt, _cfg.fire_burn_time + 1.0)
	_ready_fighter(dummy, inside)
	await _frames(3)
	_check(
		fire.is_burnt() and not patch.conceals() and not _gm.stealth.is_concealed(dummy),
		"燒完：草沒了，站進去也藏不了人",
	)
	await _shot("76_stage_fire_burnt")
	await _until(func() -> bool: return events.get_fires().is_empty(), _cfg.fire_regrow_time + 1.5)
	_ready_fighter(dummy, inside)
	await _frames(3)
	_check(
		patch.conceals() and _gm.stealth.is_concealed(dummy),
		"燒光 %.0f 秒後草長回來、又能躲（火還在 %d 叢、壓平 %s、燒得藏不了 %s、假人狀態 %s、在草裡 %s、現形還剩 %.2f 秒）" % [
			_cfg.fire_regrow_time, events.get_fires().size(), patch._flattened, patch._fire_blocks_hiding,
			SlimeCharacter.State.keys()[dummy.state], patch.contains(dummy.global_position),
			_gm.stealth._reveal_left.get(dummy, 0.0),
		],
	)

	events.clear_all()
	_cfg.wind_duration = saved_wind
	_cfg.pit_open_time = saved_open
	_cfg.fire_burn_time = saved_burn
	_cfg.fire_regrow_time = saved_regrow
	_ready_fighter(dummy, Vector3.ZERO)
	_ready_fighter(_player, Vector3(0, 0, 3))
	_park_enemies()
	await _settle()


func _report() -> void:
	print("[autotest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures.size()])
	for failure in _failures:
		print("[autotest] FAIL: %s" % failure)
	get_tree().quit(1 if not _failures.is_empty() else 0)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passes += 1
		print("[autotest] PASS: %s" % label)
	else:
		_failures.append(label)
		print("[autotest] FAIL: %s" % label)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _real_wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


## 等到條件成立，最多等 timeout 秒（真實時間）。
func _until(condition: Callable, timeout: float) -> void:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


## 等畫面畫完一格再截。等太久就大聲失敗，不要整組卡住（2026-12-20 有一次全組停在截圖附近不動，原因沒查到）。
func _shot(shot_name: String) -> void:
	var drawn := [false]
	var on_drawn := func() -> void: drawn[0] = true
	RenderingServer.frame_post_draw.connect(on_drawn, CONNECT_ONE_SHOT)
	var deadline := Time.get_ticks_msec() + SHOT_TIMEOUT_MSEC
	while not drawn[0] and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	if not drawn[0]:
		RenderingServer.frame_post_draw.disconnect(on_drawn)
		_check(false, "截圖等不到畫面（視窗沒有在畫）：%s" % shot_name)
		return
	var image := get_viewport().get_texture().get_image()
	var path := ProjectSettings.globalize_path(SHOT_DIR + shot_name + ".png")
	var error := image.save_png(path)
	if error != OK:
		push_error("截圖失敗：%s" % path)


func _set_ai_enabled(enabled: bool) -> void:
	for character in _gm.characters:
		for child in character.get_children():
			if child is AIController:
				child.process_mode = Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED
				character.move_input = Vector2.ZERO
				character.slash.cancel_aim()


## 只開關某一隻 AI 的控制器（道具測試用）。
func _set_ai_enabled_for(character: SlimeCharacter, enabled: bool) -> void:
	for child in character.get_children():
		if child is AIController:
			child.process_mode = Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED
	character.move_input = Vector2.ZERO
	character.slash.cancel_aim()


## 把地上的技能書、問號箱、地雷全部清掉。
func _clear_pickups() -> void:
	for group: StringName in [BookPickup.GROUP, ItemBox.GROUP, SlimeMine.GROUP]:
		for node in get_tree().get_nodes_in_group(group):
			node.queue_free()
	await _frames(1)


## 地上的撿取物清掉，被打碎的木箱全部原地立回來（不等長回來的時間），碰撞在下一幀打開。
func _reset_crates() -> void:
	await _clear_pickups()
	for crate in _gm.arena.get_crates():
		if not crate.is_standing():
			crate._restore()
	await _frames(2)


## 對戰計時與自動出書、出問號箱一起開關。重新打開時把時間調回開場。
func _set_match_clock_enabled(enabled: bool) -> void:
	var mode := Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED
	_gm.match_manager.process_mode = mode
	_gm.book_spawner.process_mode = mode
	_gm.item_spawner.process_mode = mode
	if enabled:
		_gm.match_manager.time_left = _cfg.match_duration


## 把對戰調到「已經過了 elapsed 秒」，等安全區跟上。
func _set_match_elapsed(elapsed: float) -> void:
	_gm.match_manager.time_left = _cfg.match_duration - elapsed
	await _frames(2)


## around 周圍半徑 reach 的八個方向裡，離所有史萊姆最遠的那一點（放東西時不會被順手撿走）。
func _point_away_from_slimes(reach: float, around := Vector3.ZERO) -> Vector3:
	var best := around
	var best_distance := -1.0
	for i in 8:
		var angle := TAU * i / 8.0
		var point := around + Vector3(cos(angle), 0.0, sin(angle)) * reach
		var nearest := INF
		for character in _gm.characters:
			nearest = minf(nearest, character.flat_distance_to(point))
		if nearest > best_distance:
			best_distance = nearest
			best = point
	return best


func _check_zone(elapsed: float, expected_radius: float, expected_center: Vector3, label: String) -> void:
	await _set_match_elapsed(elapsed)
	var zone := _gm.safe_zone
	var center_error := Vector2(zone.center.x - expected_center.x, zone.center.z - expected_center.z).length()
	_check(
		absf(zone.radius - expected_radius) < 0.02 and center_error < 0.02,
		"縮圈時刻表－%s：第 %d 秒半徑 %.2f（應為 %.2f）、圓心差 %.2f" % [
			label, int(elapsed), zone.radius, expected_radius, center_error,
		],
	)


## 離 around 剛好 reach 公尺、又在場地地板上（離牆至少 0.8 公尺）的點，從八個方向挑。
func _floor_points_outside(around: Vector3, reach: float) -> Array[Vector3]:
	var limit := _cfg.arena_half_size - 0.8
	var points: Array[Vector3] = []
	for i in 8:
		var angle := TAU * i / 8.0
		var point := around + Vector3(cos(angle), 0.0, sin(angle)) * reach
		point.y = 0.0
		if absf(point.x) <= limit and absf(point.z) <= limit:
			points.append(point)
	return points


func _record_item_use(character: SlimeCharacter, item_type: int) -> void:
	_item_uses.append({"character": character, "type": item_type})


func _ai_used(character: SlimeCharacter, type: PowerItem.Type) -> bool:
	for use in _item_uses:
		if use["character"] == character and use["type"] == type:
			return true
	return false


func _total_kills() -> int:
	var total := 0
	for character in _gm.characters:
		total += character.kills
	return total


## 等到所有人都活著、可以自由行動、沒有定格或慢動作。
func _settle() -> void:
	await _until(_everyone_free, 8.0)


func _everyone_free() -> bool:
	if not is_equal_approx(Engine.time_scale, 1.0):
		return false
	for character in _gm.characters:
		if character.state != SlimeCharacter.State.FREE or character.hit_stop.is_active():
			return false
	return true


## 把角色擺到定點，補滿血、清掉冷卻與復活無敵，下一步可以馬上出手或挨打。
func _ready_fighter(character: SlimeCharacter, point: Vector3) -> void:
	_place(character, point)
	character.health.reset()
	character.slash.reset()
	character.invuln_left = 0.0


## 不經過滑鼠，直接叫角色對 target 放一次跳斬（跟控制器呼叫的是同一組函式）。回傳有沒有真的跳出去。
func _cast(character: SlimeCharacter, target: Vector3) -> bool:
	character.slash.begin_aim()
	character.slash.update_aim(target)
	return character.slash.release()


## parent 底下第 skip 個之後新加的像素特效（照加入順序）。
func _new_vfx(parent: Node, skip: int) -> Array[SpriteVfx]:
	var found: Array[SpriteVfx] = []
	for child in parent.get_children():
		if child is SpriteVfx and not child.is_queued_for_deletion():
			found.append(child)
	return found.slice(skip)


## parent 底下現在有幾個像素特效。
func _count_vfx(parent: Node) -> int:
	var count := 0
	for child in parent.get_children():
		if child is SpriteVfx and not child.is_queued_for_deletion():
			count += 1
	return count


func _hud_label(node_name: String) -> Label:
	var label := _gm.hud.find_child(node_name, true, false) as Label
	assert(label != null, "HUD 裡找不到 %s" % node_name)
	return label


## HUD 跳斬搖桿上方目前列出的技能書名稱（用圖示認是哪一本）。
func _hud_book_names() -> Array[String]:
	var names: Array[String] = []
	var book_list := _gm.hud.find_child("BookList", true, false)
	assert(book_list != null, "HUD 裡找不到 BookList")
	for child in book_list.get_children():
		var icon := child as TextureRect
		if not icon.visible:
			continue
		for type in SkillBook.all_types():
			if icon.texture == SkillBook.icon(type):
				names.append(SkillBook.display_name(type))
	return names


func _place(character: SlimeCharacter, point: Vector3) -> void:
	character.global_position = point
	character.velocity = Vector3.ZERO


## 把所有 AI 移到遠處角落，不干擾單項測試。
func _park_enemies() -> void:
	var corner := _cfg.arena_half_size - 1.5
	var spots: Array[Vector3] = [Vector3(corner, 0, corner), Vector3(-corner, 0, corner), Vector3(corner, 0, -corner)]
	var index := 0
	for character in _gm.characters:
		if character.is_local_player:
			continue
		_place(character, spots[index % spots.size()])
		index += 1


## 用滑鼠右鍵對著 target 放一次跳斬。
func _mouse_cast(target: Vector3) -> void:
	_mouse_button(true, _screen_of(target))
	await _frames(3)
	_mouse_button(false, _screen_of(target))
	await _frames(2)


## 連續幾幀把滑鼠釘在 world_point 上（每幀重送，避免真實游標經過視窗時干擾測試）。
func _hold_mouse(world_point: Vector3, frame_count: int) -> void:
	for i in frame_count:
		_mouse_move(_screen_of(world_point))
		await get_tree().process_frame
	_mouse_move(_screen_of(world_point))


## 世界座標 → 視窗像素座標（輸入事件用的座標系）。
func _screen_of(world_point: Vector3) -> Vector2:
	var canvas_point := _gm.camera_rig.camera.unproject_position(world_point)
	return get_viewport().get_final_transform() * canvas_point


func _stick_center(stick: TouchStick) -> Vector2:
	return get_viewport().get_final_transform() * (stick.global_position + stick.size * 0.5)


func _control_center(control: Control) -> Vector2:
	return get_viewport().get_final_transform() * (control.global_position + control.size * 0.5)


func _key(keycode: Key, is_down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.keycode = keycode
	event.pressed = is_down
	Input.parse_input_event(event)


func _mouse_move(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	Input.parse_input_event(event)


func _mouse_button(is_down: bool, point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = is_down
	event.position = point
	event.global_position = point
	Input.parse_input_event(event)


func _touch(index: int, point: Vector2, is_down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = is_down
	Input.parse_input_event(event)


func _drag(index: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	Input.parse_input_event(event)
