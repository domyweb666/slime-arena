extends Node
## 選單流程測試（正常遊玩不會載入）：開始畫面、暫停、結算、瀏海避讓、手指壓著搖桿時暫停。
## 開始畫面 2026-12-27 起只有「打進羅馬」一顆，舊的三個入口藏起來了；暫停與結算要一場對戰才測得到，這裡從藏起來的「單場練習」進去（_open_practice）。
## 結算是場上慶祝（ResultStage），成就頁從開始畫面與結算都進得去，改名在開始畫面。
## 用法：godot --path . --resolution 1559x720 -- --menutest --art=flat --safe-area=108,0,108,38
##       godot --path . --resolution 1280x720 -- --menutest --art=flat
## 全程送真的觸控事件（跟手指走同一條路），逐項檢查並截圖到 .autotest/menu_<notch|16x9>_*.png。
## 掛在整棵樹最上層，換場景不會跟著不見。難度與名字的存檔測完會還原成原本的樣子。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const SHOT_DIR := "res://.autotest/"
const STICK_FINGER := 0
const TAP_FINGER := 1
## 會動到的存檔，測完還原。
const SAVE_PATHS: Array[String] = [MatchSetup.TEST_PATH, PlayerNames.SAVE_PATH, Prefs.TEST_PATH]
const LONG_NAME := "阿嬤的拖鞋最厲害"
## 模擬的鍵盤高度（畫布座標）：iPhone 橫拿的中文鍵盤連選字列大約佔畫面六成。
const KEYBOARD_HEIGHT := 430.0

var _passes := 0
var _failures: Array[String] = []
var _tag := ""
## 原本的存檔內容；本來沒有的檔不在裡面。
var _saved_files: Dictionary[String, PackedByteArray] = {}
## 真的成就存檔，測完要一個位元組都沒動。
var _real_progress := PackedByteArray()
## 每根手指上一次的位置（拖曳事件要帶移動量）。
var _last_points: Dictionary[int, Vector2] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	_tag = "notch" if SafeArea.left > 0.0 else "16x9"
	for path in SAVE_PATHS:
		if FileAccess.file_exists(path):
			_saved_files[path] = FileAccess.get_file_as_bytes(path)
	_real_progress = FileAccess.get_file_as_bytes(AchievementProgress.SAVE_PATH)
	_prepare_progress()
	_run.call_deferred()


func _run() -> void:
	# 開始畫面比這個測試早建好，已經讀過成就存檔了：重載一次才讀得到測試擺好的那一份。
	get_tree().reload_current_scene()
	await _frames(3)
	await _test_license_page()
	await _test_start_screen()
	await _test_pause_and_resume()
	await _test_slowmo_pause()
	await _test_restart()
	await _test_auto_pause()
	await _test_pause_to_home()
	await _test_leave_mid_finale()
	await _test_leave_before_result()
	await _test_player_down()
	await _test_result_to_home()
	_report()


# ---------- 各項測試 ----------

func _test_license_page() -> void:
	var start := await _wait_start()
	var page := start.license_page
	var opened_at := Time.get_ticks_msec()
	await _tap(start.license_button)
	print("[menutest] 授權頁打開花了 %d 毫秒" % (Time.get_ticks_msec() - opened_at))
	_check(page.visible and not start.run_button.is_visible_in_tree(), "點「授權」打開授權頁，選單收起來")
	_check_layout("授權頁")
	var text := ""
	for node in page.scroll.find_children("*", "", true, false):
		if node is Label or node is LinkButton:
			text += node.text + "\n"
	for needed: String in [
		"Helton Yan", "CC BY 4.0", "https://creativecommons.org/licenses/by/4.0/",
		"Noto Sans TC", "SIL OPEN FONT LICENSE", Engine.get_license_text(), "FreeType",
	]:
		_check(text.contains(needed), "授權頁寫了「%s」" % needed.get_slice("\n", 0))
	_check(text.contains("有修改") and text.contains("https://heltonyan.itch.io/pixelcombat"), "授權頁寫了音效有修改與出處（結算那行拿掉了，只剩這裡）")
	await _shot("0_license")
	# 手指往上滑，清單要跟著捲，滑過網址不會把它點開。
	var from := page.scroll.get_global_rect().get_center()
	_touch(TAP_FINGER, from, true)
	for i in 10:
		await _frames(1)
		_drag(TAP_FINGER, from + Vector2(0.0, -20.0 * (i + 1)))
	await _frames(1)
	_touch(TAP_FINGER, from + Vector2(0.0, -200.0), false)
	await _wait(0.5)
	_check(page.scroll.scroll_vertical > 100, "授權頁用手指捲得動（捲了 %d）" % page.scroll.scroll_vertical)
	await _shot("0b_license_scrolled")
	await _tap(page.back_button)
	_check(not page.visible and start.run_button.is_visible_in_tree(), "授權頁點「返回」回到開始畫面")


func _test_start_screen() -> void:
	var start := await _wait_start()
	await _shot("1_start")
	_check(start.run_button.is_visible_in_tree() and start.run_button.text == "打進羅馬", "開始畫面：主按鈕是「打進羅馬」")
	var old_shown := PackedStringArray()
	for button: TouchButton in [start.career_button, start.league_button, start.practice_button]:
		if button.is_visible_in_tree():
			old_shown.append(button.text)
	_check(old_shown.is_empty(), "開始畫面：只有「打進羅馬」一個入口，舊的三個不顯示 %s" % "、".join(old_shown))
	# 手指壓在藏起來的按鈕原本的位置：它不能收到。放開當成取消，免得那個位置剛好有別的按鈕。
	var held := false
	for button: TouchButton in [start.career_button, start.league_button, start.practice_button]:
		var at := _center(button)
		_touch(TAP_FINGER, at, true)
		await _frames(2)
		held = held or button.is_held()
		var up := InputEventScreenTouch.new()
		up.index = TAP_FINGER
		up.position = get_viewport().get_final_transform() * at
		up.pressed = false
		up.canceled = true
		Input.parse_input_event(up)
		await _frames(2)
	_check(not held and get_tree().current_scene == start and not start._practice_page.visible, "開始畫面：藏起來的舊入口手指點不到")
	_check_layout("開始畫面")
	await _test_rename(start)
	await _test_page_from_start(start)
	await _test_settings_from_start(start)
	# 單場練習那一頁（入口藏起來了，程式還在）。先選簡單，等一下改成困難，才看得出真的有存。
	await _open_practice(start)
	await _tap(start.difficulty_buttons[MatchSetup.Difficulty.EASY])
	_check(MatchSetup.load_difficulty() == MatchSetup.Difficulty.EASY, "開始畫面：點「簡單」有存")
	await _tap(start.difficulty_buttons[MatchSetup.Difficulty.HARD])
	_check(MatchSetup.load_difficulty() == MatchSetup.Difficulty.HARD, "開始畫面：改選「困難」有存")
	await _tap(start.elite_buttons[false])
	_check(not MatchSetup.load_elites() and MatchSetup.load_difficulty() == MatchSetup.Difficulty.HARD, "開始畫面：菁英選「沒有」有存，難度還在")
	await _tap(start.elite_buttons[true])
	_check(MatchSetup.load_elites(), "開始畫面：菁英改回「有」有存")
	_check_layout("單場練習")
	await _shot("1b_practice")
	# 按下去之後滑出按鈕才放開＝取消。
	var from := _center(start.start_button)
	_touch(TAP_FINGER, from, true)
	await _frames(2)
	_drag(TAP_FINGER, from + Vector2(0.0, -260.0))
	_touch(TAP_FINGER, from + Vector2(0.0, -260.0), false)
	await _frames(5)
	_check(get_tree().current_scene is StartScreen, "開始畫面：按住「開始」滑出去放開不會開始")
	await _tap(start.start_button)


## 左手壓著搖桿往右推、右手也壓著跳斬搖桿，用另一根手指點暫停。
func _test_pause_and_resume() -> void:
	var gm := await _wait_match()
	_check(MatchSetup.load_difficulty() == MatchSetup.Difficulty.HARD, "進對戰：難度存檔還是困難")
	await _wait(1.0)
	_check_layout("對戰中")
	await _shot("2_battle")

	var stick := gm.hud.move_stick
	var home := _center(stick)
	_touch(STICK_FINGER, home, true)
	_drag(STICK_FINGER, home + Vector2(60.0, 0.0))
	var aim_home := _center(gm.hud.aim_stick)
	_touch(2, aim_home, true)
	_drag(2, aim_home + Vector2(-50.0, 0.0))
	await _frames(3)
	_check(stick.value.x > 0.0 and gm.hud.aim_stick.is_pressed, "暫停前：兩支搖桿都壓著")
	await _tap(gm.hud.pause_button)
	_check(get_tree().paused and gm.pause_menu.visible, "壓著搖桿時用另一根手指點得到暫停")
	_check(
		stick.value == Vector2.ZERO and not stick.is_pressed and not gm.hud.aim_stick.is_pressed and not gm.player.slash.is_aiming,
		"暫停：搖桿歸零、瞄準取消",
	)
	var time_left := gm.match_manager.time_left
	await _wait(0.5)
	_check(is_equal_approx(gm.match_manager.time_left, time_left), "暫停：對戰時間不走")
	_check_layout("暫停")
	await _shot("3_pause")
	await _test_settings_from_pause(gm)

	# 右手在暫停中放開（遊戲收不到），左手一直壓著，用另一根手指點繼續。
	_touch(2, aim_home, false)
	await _tap(gm.pause_menu.resume_button)
	_check(not get_tree().paused and not gm.pause_menu.visible, "壓著搖桿時點得到「繼續」")
	_check(is_equal_approx(Engine.time_scale, 1.0), "繼續：時間速度 1")
	_drag(STICK_FINGER, home + Vector2(70.0, 0.0))
	await _frames(5)
	_check(
		stick.value == Vector2.ZERO and gm.player.move_input == Vector2.ZERO and not gm.player.slash.is_aiming,
		"繼續：沒重新按之前搖桿是 0，不會自己走、不會自己瞄",
	)
	_touch(STICK_FINGER, home, false)
	await _frames(2)
	_touch(STICK_FINGER, home, true)
	_drag(STICK_FINGER, home + Vector2(0.0, -60.0))
	await _frames(3)
	_check(stick.value.y < 0.0, "繼續：重新按搖桿馬上能用")
	_touch(STICK_FINGER, home, false)
	await _frames(2)
	_check(stick.value == Vector2.ZERO, "放開搖桿歸零")

	# 翻面：瀏海只剩一邊時，貼邊的東西要跟著換位置。
	var margins := Vector4(SafeArea.left, SafeArea.top, SafeArea.right, SafeArea.bottom)
	SafeArea.simulate(Vector4(140.0, 0.0, 0.0, 38.0))
	await _frames(3)
	var pause_right := gm.hud.pause_button.get_global_rect().end.x
	_check(
		is_equal_approx(pause_right, SafeArea.canvas_size.x - GameHUD.SIDE_MARGIN),
		"翻面：瀏海在左邊時，右上角的暫停鈕貼回右邊",
	)
	_check_layout("翻面（瀏海在左）")
	SafeArea.simulate(Vector4(0.0, 0.0, 140.0, 38.0))
	await _frames(3)
	_check(gm.hud.pause_button.get_global_rect().end.x < SafeArea.canvas_size.x - 140.0, "翻面：瀏海在右邊時暫停鈕讓開")
	_check_layout("翻面（瀏海在右）")
	SafeArea.simulate(margins)
	await _frames(2)


## 擊殺慢動作播到一半暫停，繼續之後速度要回到 1。
func _test_slowmo_pause() -> void:
	var gm := _gm()
	gm.feedback._start_slowmo()
	_check(Engine.time_scale < 1.0, "擊殺慢動作中（%.2f）" % Engine.time_scale)
	gm.hud.pause_button.pressed.emit()
	await _wait(0.6)
	_check(get_tree().paused, "慢動作播到一半暫停得了")
	await _tap(gm.pause_menu.resume_button)
	await _until(func() -> bool: return is_equal_approx(Engine.time_scale, 1.0), 5.0)
	_check(not get_tree().paused and is_equal_approx(Engine.time_scale, 1.0), "繼續後慢動作播完，速度回到 1")


func _test_restart() -> void:
	var gm := _gm()
	var old_id := gm.get_instance_id()
	await _tap(gm.hud.pause_button)
	await _tap(gm.pause_menu.restart_button)
	gm = await _wait_match(old_id)
	_check(not get_tree().paused and is_equal_approx(Engine.time_scale, 1.0), "重新開始：沒暫停、速度 1")
	_check(
		gm.match_manager.is_running() and gm.match_manager.time_left > Cfg.data.match_duration - 3.0 and gm.player.kills == 0,
		"重新開始：是一場新的（剩 %.0f 秒）" % gm.match_manager.time_left,
	)
	_check(gm.hud.move_stick.value == Vector2.ZERO, "重新開始：搖桿是 0")


## App 切到背景時引擎會對整棵樹發這個通知。
func _test_auto_pause() -> void:
	var gm := _gm()
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_PAUSED)
	await _frames(2)
	_check(get_tree().paused and gm.pause_menu.visible, "切到背景：自動暫停")
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_PAUSED)
	await _tap(gm.pause_menu.resume_button)
	_check(not get_tree().paused and not gm.pause_menu.visible, "自動暫停後點「繼續」回得來")


func _test_pause_to_home() -> void:
	var gm := _gm()
	await _tap(gm.hud.pause_button)
	await _tap(gm.pause_menu.home_button)
	var start := await _wait_start()
	_check(not get_tree().paused and is_equal_approx(Engine.time_scale, 1.0), "回主畫面：沒暫停、速度 1")
	_check(
		MatchSetup.load_difficulty() == MatchSetup.Difficulty.HARD and start._difficulty == MatchSetup.Difficulty.HARD,
		"回主畫面：難度還是選在困難",
	)
	await _open_practice(start)
	await _tap(start.start_button)


## 決勝特寫播到一半：不能暫停；這時離開場景不能卡在慢動作。
func _test_leave_mid_finale() -> void:
	var gm := await _wait_match()
	_win(gm)
	await _until(func() -> bool: return gm.finale.is_playing() and Engine.time_scale < 1.0, 2.0)
	_check(gm.finale.is_playing(), "決勝特寫播放中")
	await _frames(2)
	_check(not gm.hud.pause_button.visible, "決勝特寫：暫停鈕收起來")
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_PAUSED)
	await _frames(2)
	_check(not get_tree().paused, "決勝特寫：切到背景不會暫停")
	var old_id := gm.get_instance_id()
	gm.hud.restart_requested.emit()
	gm = await _wait_match(old_id)
	await _wait(2.5)
	_check(is_equal_approx(Engine.time_scale, 1.0) and gm.match_manager.is_running(), "特寫播到一半離開：新的一場速度正常")


## 不是被打死分出勝負的：結算前會等一下，這段時間離開不能報錯。
func _test_leave_before_result() -> void:
	var gm := _gm()
	gm.match_manager.match_ended.emit(gm.player)
	await _frames(2)
	_check(not gm.hud._result.visible, "結算還在等")
	gm.hud.home_requested.emit()
	var start := await _wait_start()
	await _wait(GameHUD.RESULT_DELAY + 0.5)
	_check(get_tree().current_scene == start, "結算跳出來之前離開：停在開始畫面、沒有報錯")
	await _open_practice(start)
	await _tap(start.start_button)


## 自己倒下：這場當下結束，不能暫停，約 1.5 秒後跳結算，寫第幾名、倒下時還剩幾人；「再來一局」開新的一場。
func _test_player_down() -> void:
	var gm := await _wait_match()
	var mm := gm.match_manager
	var left := mm.survivors().size() - 1
	var old_id := gm.get_instance_id()
	var down_at := Time.get_ticks_msec()
	gm.player.invuln_left = 0.0
	gm.player.receive_hit(gm.characters[1], gm.player.health.max_hp, Vector3.RIGHT)
	_check(not mm.is_running() and mm.ended_by_player_down and mm.winner == null and not gm.finale.is_playing(), "自己倒下：這場當下結束，沒有贏家、不放決勝特寫")
	await _frames(2)
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_PAUSED)
	await _frames(2)
	_check(not get_tree().paused and not gm.hud._result.visible and gm.camera_rig.target == gm.player, "自己倒下：先看自己倒地（鏡頭不換人），結算還沒出來，切到背景不會暫停")
	await _until(func() -> bool: return gm.hud._result.visible, 6.0)
	var waited := (Time.get_ticks_msec() - down_at) / 1000.0
	var result := gm.hud._result
	_check(result.visible and waited > GameHUD.PLAYER_DOWN_RESULT_DELAY - 0.2 and waited < GameHUD.PLAYER_DOWN_RESULT_DELAY + 2.0, "自己倒下：約 %.1f 秒後跳結算（等了 %.2f 秒）" % [GameHUD.PLAYER_DOWN_RESULT_DELAY, waited])
	await _until(func() -> bool: return result.again_button.is_visible_in_tree(), 3.0)
	await _touch_empty()
	await _wait(1.0)
	_check(result._title.text == "第 %d 名" % (left + 1) and result._reason.text == "你倒下時，場上還剩 %d 人" % left, "輸：大字「%s」，下面寫「%s」" % [result._title.text, result._reason.text])
	_check(gm.player.visual.current_clip() != &"victory" and gm.player.visual.stage_face != &"happy", "輸：自己不舉劍、不是開心的臉")
	var column := _column_text(result)
	_check(column.contains("這場名次") and column.contains("打倒") and not column.contains("倒下"), "輸：名次表有「打倒」、沒有「倒下」欄")
	_check(result.again_button.text == "再來一局" and not result._league_line.visible, "輸：單場練習的結算是一般的，可以再來一局")
	_check_tags(result, "結算（輸）")
	_check_column(result, "結算（輸）")
	_check_layout("結算（輸）")
	await _shot("5d_result_lose")
	await _tap(result.again_button)
	gm = await _wait_match(old_id)
	_check(gm.player.is_alive() and gm.match_manager.survivors().size() == gm.characters.size(), "輸了按「再來一局」：新的一場，大家都在")


func _test_result_to_home() -> void:
	var gm := await _wait_match()
	# 名字取最長、最寬的，看名牌放不放得下。
	for character in gm.characters:
		character.display_name = LONG_NAME
	# 左手一直壓著搖桿到結算，另一根手指也要點得到按鈕。
	var home := _center(gm.hud.move_stick)
	_touch(STICK_FINGER, home, true)
	_drag(STICK_FINGER, home + Vector2(60.0, 0.0))
	await _frames(3)
	_check_layout("對戰中（最長的名字）")
	await _shot("4_battle_long_names")
	var left_label := gm.hud.find_child("LeftLabel", true, false) as Label
	var fighters := gm.characters.size()
	_check(left_label.is_visible_in_tree() and left_label.text == GameHUD.LEFT_TEXT % fighters, "對戰中：右上角寫「%s」" % left_label.text)
	var first_out := gm.characters[-1]
	first_out.invuln_left = 0.0
	first_out.receive_hit(gm.characters[1], first_out.health.max_hp, Vector3.RIGHT)
	await _frames(2)
	_check(left_label.text == GameHUD.LEFT_TEXT % (fighters - 1) and gm.match_manager.is_running(), "對戰中：有人倒下，右上角馬上變「%s」，比賽繼續" % left_label.text)
	_check_layout("對戰中（有人倒下）")
	_win(gm)
	await _until(func() -> bool: return gm.hud._result.visible, 15.0)
	var result := gm.hud._result
	_check(result.visible, "分出勝負後跳結算")
	_check(gm.hud.move_stick.value == Vector2.ZERO and not gm.hud.pause_button.is_visible_in_tree(), "結算：搖桿歸零、沒有暫停鈕")
	_check(not result.again_button.is_visible_in_tree(), "結算剛跳出來：按鈕還沒出來，連點的手指不會按到「再來一局」")
	await _until(func() -> bool: return result.again_button.is_visible_in_tree(), 2.0)
	_check(result.again_button.is_visible_in_tree() and not result.is_settled(), "結算：還在出場，按鈕已經能按")
	await _touch_empty()
	_check(result.is_settled(), "結算：點一下空的地方跳到最後")
	await _wait(1.0)
	_check(is_equal_approx(Engine.time_scale, 1.0), "結算：速度 1")
	_check(gm.camera_rig.camera.position.z < gm.camera_rig._base_distance, "結算：鏡頭推近到舞台")
	_check_stage(gm, result)
	_check_layout("結算")
	await _shot("5_result")
	await _test_page_from_result(gm, result)
	await _test_crowded_result(gm, result)
	await _tap(result.home_button)
	_touch(STICK_FINGER, home, false)
	var start := await _wait_start()
	_check(not get_tree().paused and is_equal_approx(Engine.time_scale, 1.0), "結算回主畫面：沒暫停、速度 1")
	_check(FileAccess.get_file_as_bytes(AchievementProgress.SAVE_PATH) == _real_progress, "真的成就存檔一個位元組都沒動")
	_check(start.achievements_button.is_visible_in_tree(), "開始畫面有「成就」入口")


## 舞台：四隻都在、只有贏家舉劍、名牌沒疊到也沒出界；大字與那一句話是對的。
func _check_stage(gm: GameManager, result: GameResult) -> void:
	_check(result.stage.cast.size() == gm.characters.size() and result.tags.size() == gm.characters.size(), "結算：四隻都在台上，各有一塊名牌")
	var cheering: Array[SlimeCharacter] = []
	for character in gm.characters:
		if character.visual.current_clip() == &"victory":
			cheering.append(character)
	_check(cheering.size() == 1 and cheering[0] == gm.player, "結算：只有贏家舉劍")
	_check(gm.player.visual.stage_face == &"happy" and result._title.text == "你贏了！", "贏：大字「你贏了！」、自己是開心的臉")
	_check(result._reason.text == "最後只剩你還站著", "贏：寫怎麼贏的（%s）" % result._reason.text)
	_check(not _column_text(result).contains("倒下"), "贏：名次表沒有「倒下」欄")
	_check(gm.achievements.fresh.size() >= 1 and _column_text(result).contains("拿到 %d 個成就" % gm.achievements.fresh.size()), "結算：列出這局拿到的成就")
	_check_tags(result, "結算")


func _check_tags(result: GameResult, where: String) -> void:
	var clean := true
	var area := SafeArea.rect().grow(0.5)
	for i in result.tags.size():
		var box := result.tags[i].get_global_rect()
		clean = clean and area.encloses(box) and box.end.x < result._column.global_position.x
		for j in i:
			clean = clean and not box.intersects(result.tags[j].get_global_rect())
	_check(clean, "%s：四塊名牌（都是最長的名字）沒有互疊、沒被切、沒壓到右欄" % where)


func _column_text(result: GameResult) -> String:
	var text := ""
	for node in result._column.find_children("*", "Label", true, false):
		text += (node as Label).text + "\n"
	return text


## 右欄最擠與最空的樣子（輸的時候的字在 _test_player_down）。
func _test_crowded_result(gm: GameManager, result: GameResult) -> void:
	var fresh := gm.achievements.fresh
	var crowd: Array[Dictionary] = []
	for id: String in ["miss", "crash", "two", "free"]:
		crowd.append(Achievements.find(id))
	gm.achievements.fresh = crowd
	result._fill_column()
	result.skip()
	await _frames(3)
	_check(_column_text(result).contains("還有 2 個"), "結算：一次拿到 4 個，列 2 個、寫「還有 2 個」")
	_check_column(result, "結算（最擠）")
	_check_layout("結算（最擠）")
	await _shot("5b_result_crowded")
	gm.achievements.fresh = []
	result._fill_column()
	result.skip()
	await _frames(3)
	_check(_column_text(result).contains("這場名次") and _column_text(result).contains("快拿到了"), "結算：沒有新成就時右欄放名次表與快拿到的")
	_check_column(result, "結算（沒有新成就）")
	await _shot("5c_result_none")
	gm.achievements.fresh = fresh


## 右欄的字都在按鈕上面、不會壓到。
func _check_column(result: GameResult, where: String) -> void:
	var bottom := result._column.global_position.y + result._column.get_combined_minimum_size().y
	_check(
		bottom <= result.again_button.global_position.y and result._column.get_combined_minimum_size().x <= GameResult.COLUMN_WIDTH + 0.5,
		"%s：右欄放得下（底 %.0f，按鈕從 %.0f 開始）" % [where, bottom, result.again_button.global_position.y],
	)


# ---------- 成就頁 ----------

## 測試用的成就存檔：拿到三個，其中「到羅馬了」還沒看過。
func _prepare_progress() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(AchievementProgress.TEST_PATH))
	var progress := AchievementProgress.load_saved()
	progress.plays = 12
	for id: String in ["two", "fly", "rome"]:
		progress.unlock(id)
	progress.mark_seen("two")
	progress.mark_seen("fly")
	progress.save()


## 開始畫面右上的「設定」：滑桿拖得動、馬上生效、放開有存；震動開關按了有存；返回回到開始畫面。
func _test_settings_from_start(start: StartScreen) -> void:
	_check(Prefs.path == Prefs.TEST_PATH, "設定：測試用另一個存檔，不動真的")
	await _tap(start.settings_button)
	var page := start.settings_page
	_check(page.visible and not start.run_button.is_visible_in_tree(), "開始畫面點「設定」打開設定頁，選單收起來")
	_check(page.version_label.text.length() > 3, "設定頁：有版本號「%s」" % page.version_label.text)
	_check_layout("設定頁")
	await _shot("1c_settings")
	await _slide(page.sfx_slider, 0.25)
	_check(absf(Prefs.sfx_volume - 0.25) < 0.03, "設定頁：音效滑桿拖到四分之一，音量是 %.2f" % Prefs.sfx_volume)
	_check(absf(_bus_linear(Prefs.SFX_BUS) - Prefs.sfx_volume * Prefs.sfx_volume) < 0.01, "設定頁：音效音軌馬上跟著變小")
	_check(absf(_saved_pref(Prefs.KEY_SFX) - Prefs.sfx_volume) < 0.001, "設定頁：放開滑桿有存")
	await _slide(page.music_slider, 0.0)
	_check(Prefs.music_volume == 0.0 and AudioServer.is_bus_mute(AudioServer.get_bus_index(Prefs.MUSIC_BUS)), "設定頁：音樂拖到最左邊就是靜音")
	await _slide(page.music_slider, 1.0)
	_check(Prefs.music_volume == 1.0 and not AudioServer.is_bus_mute(AudioServer.get_bus_index(Prefs.MUSIC_BUS)), "設定頁：音樂拖到最右邊是最大聲")
	_check(Prefs.haptics and page.haptics_button.text == "開", "設定頁：震動本來是開的")
	await _tap(page.haptics_button)
	_check(not Prefs.haptics and page.haptics_button.text == "關" and _saved_pref(Prefs.KEY_HAPTICS) == false, "設定頁：按一下震動變「關」，有存")
	await _shot("1d_settings_changed")
	await _tap(page.haptics_button)
	_check(Prefs.haptics and page.haptics_button.text == "開", "設定頁：再按一下震動變回「開」")
	await _tap(page.back_button)
	_check(not page.visible and start.run_button.is_visible_in_tree(), "設定頁點「返回」回到開始畫面")
	Prefs.set_music_volume(Prefs.DEFAULT_MUSIC)
	Prefs.set_sfx_volume(Prefs.DEFAULT_SFX)


## 暫停選單的「設定」：選單收起來換成設定頁，遊戲照樣停著；返回回到暫停選單。
func _test_settings_from_pause(gm: GameManager) -> void:
	var menu := gm.pause_menu
	await _tap(menu.settings_button)
	_check(menu.settings.visible and not menu.resume_button.is_visible_in_tree() and get_tree().paused, "暫停選單點「設定」打開設定頁，選單收起來，遊戲還是停著")
	_check_layout("暫停中的設定頁")
	await _shot("3b_pause_settings")
	await _slide(menu.settings.music_slider, 0.5)
	_check(absf(Prefs.music_volume - 0.5) < 0.03, "暫停中的設定頁：滑桿拖得動（音樂 %.2f）" % Prefs.music_volume)
	await _tap(menu.settings.back_button)
	_check(not menu.settings.visible and menu.resume_button.is_visible_in_tree() and get_tree().paused, "設定頁點「返回」回到暫停選單")
	Prefs.set_music_volume(Prefs.DEFAULT_MUSIC)


## 手指按在滑桿現在的圓鈕上，拖到 ratio（0～1）的位置放開。
func _slide(slider: KitSlider, ratio: float) -> void:
	var box := slider.get_global_rect()
	var left := box.position.x + KitSlider.KNOB_RADIUS
	var right := box.end.x - KitSlider.KNOB_RADIUS
	var y := box.get_center().y
	_touch(TAP_FINGER, Vector2(lerpf(left, right, slider.value), y), true)
	await _frames(2)
	# 最左、最右多拖一點出去，確定到底。
	var to := Vector2(lerpf(left - 30.0, right + 30.0, ratio) if ratio <= 0.0 or ratio >= 1.0 else lerpf(left, right, ratio), y)
	_drag(TAP_FINGER, to)
	await _frames(2)
	_touch(TAP_FINGER, to, false)
	await _frames(3)


func _bus_linear(bus_name: StringName) -> float:
	return db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus_name)))


## 設定存檔裡這一欄現在是什麼（沒有就是 null）。
func _saved_pref(key: String) -> Variant:
	var file := ConfigFile.new()
	if file.load(Prefs.path) != OK:
		return null
	return file.get_value(Prefs.SECTION, key, null)


func _test_page_from_start(start: StartScreen) -> void:
	var dot := start.achievements_button.get_node("Dot") as Control
	_check(dot.is_visible_in_tree(), "開始畫面：有還沒看過的成就，「成就」鈕上有紅點")
	await _tap(start.achievements_button)
	var page := start.achievement_page
	_check(page.visible and not start.run_button.is_visible_in_tree(), "開始畫面點「成就」打開成就頁，選單收起來")
	_check(page.dots.has("rome") and page.dots.size() == 1, "成就頁：新拿到的有小紅點，看過的沒有")
	await _check_page(page)
	await _shot("1b_achievements")
	await _tap(page.back_button)
	_check(not page.visible and start.run_button.is_visible_in_tree(), "成就頁點「返回」回到開始畫面")
	_check(not dot.is_visible_in_tree(), "看過成就頁，「成就」鈕上的紅點消失")
	await _tap(start.achievements_button)
	_check(page.dots.is_empty() and not AchievementProgress.load_saved().has_unseen(), "再打開一次：小紅點沒了，有存起來")
	await _tap(page.back_button)


## 15 格都在安全區裡、不互疊，點了換說明；累積型有寫進度。
func _check_page(page: AchievementPage) -> void:
	var area := SafeArea.rect().grow(0.5)
	var clean := true
	var boxes: Array[Rect2] = []
	for i in Achievements.LIST.size():
		var box := Rect2(page.cell_center(i) + AchievementPage.FRAME.position, AchievementPage.FRAME.size)
		clean = clean and area.encloses(box)
		for other in boxes:
			clean = clean and not other.intersects(box)
		boxes.append(box)
	_check(clean, "成就頁：每一格都在安全區裡、沒有互疊")
	_check_layout("成就頁")
	for id: String in ["four", "again"]:
		var index := Achievements.LIST.find(Achievements.find(id))
		_touch(TAP_FINGER, page.cell_center(index), true)
		_touch(TAP_FINGER, page.cell_center(index), false)
		await _frames(3)
		_check(page.picked == index and page.detail_text().begins_with(Achievements.LIST[index]["name"]), "成就頁：點「%s」看說明（%s）" % [Achievements.LIST[index]["name"], page.detail_text()])
	_check(page.detail_text().contains("現在 12 / 50"), "成就頁：累積型寫現在幾分之幾")


func _test_page_from_result(gm: GameManager, result: GameResult) -> void:
	await _tap(result.achievements_button)
	var page := result.page
	_check(page != null and page.visible and not result.again_button.is_visible_in_tree(), "壓著搖桿時點得到結算的「成就」，結算的字收起來")
	_check(page.dots.size() == gm.achievements.fresh.size(), "從結算進成就頁：這局拿到的都有小紅點")
	await _tap(page.back_button)
	_check(not page.visible and result.again_button.is_visible_in_tree() and get_tree().current_scene == gm, "成就頁點「返回」回到結算")


# ---------- 改名 ----------

## 開始畫面左上角改名：鍵盤跳出來時輸入框和「確定」要露在外面；按確定、按 Return 都存。
func _test_rename(start: StartScreen) -> void:
	await _tap(start.rename_button)
	_check(start.name_edit.is_visible_in_tree() and start.name_edit.is_editing(), "點「改名」直接進入輸入狀態（手機鍵盤才會跳出來）")
	SafeArea.simulate_keyboard(KEYBOARD_HEIGHT)
	await _frames(3)
	var limit := SafeArea.canvas_size.y - KEYBOARD_HEIGHT
	for control: Control in [start.name_edit, start.rename_confirm]:
		var box := control.get_global_rect()
		_check(box.position.y >= 0.0 and box.end.y <= limit, "改名：%s 完整露在鍵盤上面（%.0f～%.0f，鍵盤從 %.0f 開始）" % [
			control.name, box.position.y, box.end.y, limit,
		])
	_check_layout("改名中")
	var keyboard := _add_fake_keyboard()
	await _shot("1c_rename_keyboard")
	keyboard.free()
	start.name_edit.text = LONG_NAME
	await _tap(start.rename_confirm)
	_check(PlayerNames.player_name() == LONG_NAME and start.name_label.text == LONG_NAME and start.rename_button.is_visible_in_tree(), "按「確定」：名字存起來，馬上顯示新的")
	_check_layout("開始畫面（最長的名字）")
	await _tap(start.rename_button)
	start.name_edit.text = "米粉湯"
	for is_down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ENTER
		event.physical_keycode = KEY_ENTER
		event.pressed = is_down
		Input.parse_input_event(event)
	await _frames(5)
	_check(PlayerNames.player_name() == "米粉湯" and not start.name_edit.visible, "按 Return：改完名字、收起輸入框")
	SafeArea.simulate_keyboard(-1.0)


## 點畫面中間偏上沒有東西的地方。
func _touch_empty() -> void:
	var at := Vector2(SafeArea.canvas_size.x * 0.45, 20.0)
	_touch(TAP_FINGER, at, true)
	await _frames(1)
	_touch(TAP_FINGER, at, false)
	await _frames(2)


## 截圖用：畫一塊灰色假鍵盤蓋在最上層。
func _add_fake_keyboard() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 100
	var block := ColorRect.new()
	block.color = Color(0.82, 0.83, 0.86)
	block.position = Vector2(0.0, SafeArea.canvas_size.y - KEYBOARD_HEIGHT)
	block.size = Vector2(SafeArea.canvas_size.x, KEYBOARD_HEIGHT)
	layer.add_child(block)
	add_child(layer)
	return layer


# ---------- 工具 ----------

## 打開「單場練習」那一頁：入口藏起來了（StartScreen.OLD_MODES_SHOWN），直接叫那顆按鈕原本接的動作。
func _open_practice(start: StartScreen) -> void:
	start.practice_button.pressed.emit()
	await _frames(3)
	_check(start._practice_page.visible and start.start_button.is_visible_in_tree(), "（從藏起來的入口打開單場練習）")


## 現在畫面上看得到的字、按鈕、搖桿都要在安全區裡，按鈕的點擊範圍至少 88、彼此的本體不重疊。
func _check_layout(where: String) -> void:
	var area := SafeArea.rect().grow(0.5)
	var outside := PackedStringArray()
	var small := PackedStringArray()
	var overlapped := PackedStringArray()
	var buttons: Array[Control] = []
	var covered := get_tree().paused
	for node in get_tree().current_scene.find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree():
			continue
		if not (
			control is Label or control is TouchButton or control is TouchStick or control is ItemButton
			or control is ScrollContainer or control is KitSlider
		):
			continue
		# 捲動清單裡的東西會被裁在清單裡，看清單本身就好。
		if control.find_parent("Scroll") != null:
			continue
		# 選單蓋住時只看選單；結算時只看結算。
		var scope: Node = null
		var scene := get_tree().current_scene
		if scene is GameManager:
			if covered:
				scope = scene.pause_menu
			elif scene.hud._result.visible:
				scope = scene.hud._result
		elif scene is StartScreen and scene.achievement_page.visible:
			scope = scene.achievement_page
		elif scene is StartScreen and scene.settings_page.visible:
			scope = scene.settings_page
		if scope != null and not scope.is_ancestor_of(control):
			continue
		var box := control.get_global_rect()
		if not area.encloses(box):
			outside.append("%s %s" % [control.name, box])
		if control is TouchButton:
			var touch: Rect2 = control.touch_rect()
			if minf(touch.size.x, touch.size.y) < TouchButton.MIN_TOUCH_SIZE - 0.5:
				small.append("%s %s" % [control.name, touch.size])
		if not control is Label:
			for other in buttons:
				if other.get_global_rect().intersects(box):
					overlapped.append("%s 與 %s" % [control.name, other.name])
			buttons.append(control)
	_check(outside.is_empty(), "%s：都在安全區裡 %s" % [where, "；".join(outside)])
	_check(small.is_empty(), "%s：按鈕點擊範圍夠大 %s" % [where, "；".join(small)])
	_check(overlapped.is_empty(), "%s：按鈕、搖桿沒有互相重疊 %s" % [where, "；".join(overlapped)])


func _gm() -> GameManager:
	return get_tree().current_scene as GameManager


## 玩家一擊打死 victim。
func _kill(gm: GameManager, victim: SlimeCharacter) -> void:
	victim.invuln_left = 0.0
	victim.receive_hit(gm.player, victim.health.max_hp, Vector3.RIGHT)


## 照正式規則贏一場：別人先被第一個對手打倒，玩家再親手打倒他，場上只剩自己。
func _win(gm: GameManager) -> void:
	var last := gm.characters[1]
	for character in gm.characters:
		if character != gm.player and character != last and character.is_alive():
			character.invuln_left = 0.0
			character.receive_hit(last, character.health.max_hp, Vector3.RIGHT)
	_kill(gm, last)


func _wait_start() -> StartScreen:
	await _until(func() -> bool: return get_tree().current_scene is StartScreen, 20.0)
	await _frames(5)
	var start := get_tree().current_scene as StartScreen
	_check(start != null, "到了開始畫面")
	return start


## 等到新的一場開始（old_id 是上一場，重新開始時要等它真的換掉）。
func _wait_match(old_id := 0) -> GameManager:
	await _until(func() -> bool: return _gm() != null and _gm().get_instance_id() != old_id, 20.0)
	await _frames(5)
	var gm := _gm()
	_check(gm != null and gm.match_manager.is_running(), "進了對戰")
	# 一條命：電腦開著的話，選單測到一半玩家可能就被打倒、這場結束。這組測的是選單流程，電腦先關掉、圈外不判死。
	if gm != null:
		gm.safe_zone.lethal = false
		for character in gm.characters:
			for child in character.get_children():
				if child is AIController:
					child.process_mode = Node.PROCESS_MODE_DISABLED
	return gm


func _tap(control: Control) -> void:
	var at := _center(control)
	_touch(TAP_FINGER, at, true)
	await _frames(2)
	_touch(TAP_FINGER, at, false)
	await _frames(3)


func _center(control: Control) -> Vector2:
	return control.get_global_rect().get_center()


func _touch(index: int, point: Vector2, is_down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = get_viewport().get_final_transform() * point
	event.pressed = is_down
	_last_points[index] = point
	Input.parse_input_event(event)


func _drag(index: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = get_viewport().get_final_transform() * point
	event.relative = point - _last_points.get(index, point)
	_last_points[index] = point
	Input.parse_input_event(event)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _until(condition: Callable, timeout: float) -> void:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	if not await DrawnFrame.wait(get_tree()):
		_check(false, "截圖等不到畫面（視窗沒有在畫）：%s" % shot_name)
		return
	var image := get_viewport().get_texture().get_image()
	var path := ProjectSettings.globalize_path("%smenu_%s_%s.png" % [SHOT_DIR, _tag, shot_name])
	if image.save_png(path) != OK:
		push_error("截圖失敗：%s" % path)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passes += 1
		print("[menutest] PASS: %s" % label)
	else:
		_failures.append(label)
		print("[menutest] FAIL: %s" % label)


func _report() -> void:
	_restore_saves()
	print("[menutest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures.size()])
	for failure in _failures:
		print("[menutest] FAIL: %s" % failure)
	get_tree().quit(1 if not _failures.is_empty() else 0)


func _restore_saves() -> void:
	for path in SAVE_PATHS:
		if not _saved_files.has(path):
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			continue
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			push_error("[menutest] 存檔還原失敗：%s（%s）" % [path, error_string(FileAccess.get_open_error())])
			continue
		file.store_buffer(_saved_files[path])
