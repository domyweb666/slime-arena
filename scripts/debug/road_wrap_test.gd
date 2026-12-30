extends Node
## 「打進羅馬」第二段收尾的測試（正常遊玩不會載入）：對戰中看得到帶著的牌與強化、暫停看得到名字與說明、
## 頭目站打贏先放場上慶祝、三個新成就（到羅馬了、自由了、四個都打倒）、打倒過哪些頭目查得到。
## 用法：godot --headless --path . res://scenes/debug/RoadWrapTest.tscn -- --autotest-roadwrap

const HandStrip := preload("res://scripts/ui/hand_strip.gd")
const FLAG := "--autotest-roadwrap"
const RUN := "res://scenes/main/Run.tscn"
const MATCH := "res://scenes/main/Main.tscn"
const State := RunProgress.State
## 八張牌（圖都有了）。
const PERKS: Array[StringName] = [&"wall_hurt", &"wall_daze", &"wall_blast", &"crash_hurt", &"crash_far", &"combo_quick", &"trap_echo", &"risk_feast"]
const BOON := &"boon_double"
## 一個沒有的牌 id，測「沒有圖」的後備畫法用。
const NO_ART := &"no_such_card"

var _passes := 0
var _failures: Array[String] = []
var _real_files: Dictionary[String, PackedByteArray] = {}


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("這個測試要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	for path: String in [RunProgress.SAVE_PATH, AchievementProgress.SAVE_PATH]:
		_real_files[path] = _bytes(path)
	_check(RunProgress.path_for_run() == RunProgress.TEST_PATH and AchievementProgress.path_for_run() == AchievementProgress.TEST_PATH, "測試用另一個存檔")
	_clean()
	_test_beaten()
	await _test_strip()
	await _test_hand_in_match()
	await _test_old_mode()
	await _test_road()
	for path in _real_files:
		_check(_bytes(path) == _real_files[path], "真的存檔沒動到：%s" % path)
	_clean()
	print("[roadwrap] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures.size()])
	for failure in _failures:
		print("[roadwrap] 失敗：%s" % failure)
	get_tree().quit(1 if not _failures.is_empty() else 0)


# ---------- 打倒過哪些頭目 ----------

func _test_beaten() -> void:
	RunProgress.forget()
	var run := RunProgress.current()
	run.start_again()
	_check(not run.has_beaten(&"bull") and run.beaten_count() == 0, "還沒打倒過頭目：查到沒有、0 個")
	_walk_to(run, RunData.STEPS_PER_ACT)
	run.finish_fight(true, 100, 3, 3)
	_check(run.has_beaten(&"bull") and not run.has_beaten(&"wall") and run.beaten_count() == 1, "打贏瘋牛：查得到打倒過瘋牛，鐵牆還沒")
	var saved := RunProgress.load_saved()
	_check(saved.has_beaten(&"bull") and saved.beaten_count() == 1, "關掉重開還記得")
	run.start_again()
	_check(run.has_beaten(&"bull") and run.beaten_count() == 1, "再來一趟還記得（跨趟留著）")


# ---------- 小圖列與暫停那一塊（不開對戰） ----------

func _test_strip() -> void:
	_check(HandStrip.row([], &"", 500.0) == null and HandStrip.list([], &"") == null, "手上沒牌也沒強化：兩個都不放")
	var row := HandStrip.row(PERKS, BOON, 503.0)
	add_child(row)
	var chips := row.get_children()
	_check(chips.size() == 9 and row.get_combined_minimum_size().x <= 503.0, "八張牌加一個強化：九格，寬 %.0f 放得進 503" % row.get_combined_minimum_size().x)
	_check((chips[0] as Control).custom_minimum_size == HandStrip.ROW_CHIP, "放得下就不縮小")
	var first: HandStrip.Chip = chips[0]
	_check(HandStrip.has_art(&"wall_hurt") and first.letter == "", "有圖的牌畫圖")
	row.free()
	# 20 張牌的圖後來都補齊了，沒有哪一張真的沒圖：拿一個沒有的 id 做一格沒圖的，放進畫面讓它真的畫一次，後備畫法（色塊加一個字）要還在、不報錯。
	var box := Kit.box(KitColors.Tone.GRAY, HandStrip.ROW_RADIUS, HandStrip.ROW_DEPTH, 0.0, HandStrip.ROW_BORDER)
	var bare := HandStrip.Chip.new(NO_ART, HandStrip.ROW_CHIP, box, null, "回")
	var drawn := [0]
	bare.draw.connect(func() -> void: drawn[0] += 1)
	add_child(bare)
	await _frames(2)
	_check(not HandStrip.has_art(NO_ART) and bare.letter == "回" and drawn[0] > 0, "沒有圖的牌：色塊加一個字（%s），畫了 %d 次" % [bare.letter, drawn[0]])
	bare.free()
	var all: Array[StringName] = []
	for entry in RunData.PERKS:
		all.append(entry["id"])
	var tight := HandStrip.row(all, BOON, 503.0)
	# 20 張全放會縮到認不出來：只放前幾張，後面一塊「+N」，強化還在最後。
	var more := tight.get_node_or_null(^"HandMore")
	var hidden := all.size() - (tight.get_child_count() - 2)
	_check(more != null and hidden > 0 and (more.get_child(0) as Label).text == "+%d" % hidden and tight.get_child(tight.get_child_count() - 1).name == &"BoonChip", "牌太多：放前 %d 張加一塊「+%d」，強化照樣放" % [all.size() - hidden, hidden])
	_check(tight.get_combined_minimum_size().x <= 503.0 and (tight.get_child(0) as Control).custom_minimum_size.x >= HandStrip.ROW_CHIP_MIN, "牌再多也不會超出去（%.0f），每格不小於 %.0f" % [tight.get_combined_minimum_size().x, HandStrip.ROW_CHIP_MIN])
	tight.free()
	var only_boon := HandStrip.row([], BOON, 503.0)
	_check(only_boon != null and only_boon.get_child_count() == 1, "只有強化沒有牌：只放強化")
	only_boon.free()
	var list := HandStrip.list(PERKS, BOON)
	var rows := list.get_child(0).get_children()
	_check(rows.size() == 10, "暫停那一塊：標題加九列")
	var good := true
	for i in PERKS.size():
		var data := RunData.perk(PERKS[i])
		var words := rows[i + 1].get_child(1)
		good = good and (words.get_node(^"Name") as Label).text == data["name"] and (words.get_node(^"Line") as Label).text == data["line"]
	_check(good, "暫停那一塊：每張牌的名字與一句說明照資料表")
	var boon_words := rows[9].get_child(1)
	_check((boon_words.get_node(^"Name") as Label).text.begins_with(Boons.display_name(BOON)) and (boon_words.get_node(^"Line") as Label).text == Boons.description(BOON), "暫停那一塊：最後一列是強化")
	list.free()


# ---------- 對戰中 ----------

func _test_hand_in_match() -> void:
	var gm := await _open_station(&"ring", PERKS, BOON)
	await _frames(3)
	var hud := gm.hud
	var row := hud.hand_row
	_check(row != null and row.is_visible_in_tree() and row.get_child_count() == 9, "對戰中：左上有一列，八張牌加一個強化")
	var box := row.get_global_rect()
	_check(SafeArea.rect().encloses(box) and box.size.y <= HandStrip.ROW_CHIP.y + 1.0, "那一列在安全區裡，只有一排高（%s）" % box)
	var others: Array[Control] = [hud._timer_label, hud._left_plate, hud.pause_button, hud.move_stick, hud.aim_stick, hud._book_row]
	_check(others.all(func(other: Control) -> bool: return not other.get_global_rect().intersects(box)), "不跟時間、還剩幾人、暫停鈕、兩支搖桿、跳斬上面的書疊在一起")
	_check(row in hud._overlay.corner_plates, "名牌會讓開那一列")
	gm.pause_match()
	await _frames(3)
	var list := gm.pause_menu.hand_list
	_check(get_tree().paused and list != null and list.is_visible_in_tree(), "暫停：看得到帶著的牌那一塊")
	var area := list.get_global_rect()
	_check(SafeArea.rect().encloses(area), "暫停那一塊整塊在安全區裡（%s）" % area)
	var buttons: Array[Control] = [gm.pause_menu.resume_button, gm.pause_menu.restart_button, gm.pause_menu.home_button]
	_check(buttons.all(func(button: Control) -> bool: return not button.get_global_rect().intersects(area) and SafeArea.rect().encloses(button.get_global_rect())), "暫停那一塊不擋三顆按鈕，按鈕都還在畫面裡")
	gm.resume_match()
	# 第 1 站手上什麼都沒有：不放。
	gm = await _open_station(&"sand", [], &"")
	await _frames(2)
	_check(gm.hud.hand_row == null and gm.pause_menu.hand_list == null, "手上沒牌也沒強化：對戰與暫停都不多東西")


func _test_old_mode() -> void:
	RunProgress.playing = false
	MatchRules.next = MatchRules.create(4, 0, Cfg.data.arena_diameter, 1)
	await _open(MATCH)
	var gm := await _match()
	_check(gm.run == null and gm.hud.hand_row == null and gm.pause_menu.hand_list == null, "舊模式：沒有帶著的牌那一列，暫停也沒有")
	for foe in gm.characters.slice(1):
		_take_down(foe, gm.player)
	var result: GameResult = gm.hud._result
	await _until(func() -> bool: return result.visible and result.again_button.visible)
	_check(result.again_button.text == "再來一局" and result.achievements_button.visible and result.home_button.visible, "舊模式：結算照舊，三顆按鈕都在")
	_check(not gm.achievements.progress.has("rome") and gm.achievements.progress.bosses == 0, "舊模式：不發到羅馬了，頭目數不動")


# ---------- 頭目站的慶祝與三個新成就 ----------

func _test_road() -> void:
	_clean()
	RunProgress.forget()
	var run := RunProgress.current()
	run.start_again()
	# 第 1 站（普通站）：打贏不放慶祝，直接回路線圖那邊。
	run.enter(&"sand")
	await _open(MATCH)
	var gm := await _match()
	var shown := [false]
	gm.hud._result.visibility_changed.connect(func() -> void: shown[0] = true)
	_win(gm)
	var screen := await _screen()
	_check(not shown[0] and run.state == State.PICK, "普通站打贏：不放慶祝，直接去選牌")
	# 第一次贏拿到「撐住了」：沒有場上慶祝，選牌頁右上要秀出來，秀過就清掉。
	_check("hold" in _fresh_shown(screen) and RunScreen.fresh_achievements.is_empty(), "普通站打贏拿到成就：選牌頁秀出「撐住了」（%s），交接的那一份清掉了" % "、".join(_fresh_shown(screen)))
	await _open(RUN)
	screen = await _screen()
	_check(screen.page is RunPick and _fresh_shown(screen).is_empty(), "同一頁再開一次：不會再秀一遍")
	run.pick(run.offer[0])
	_walk_to(run, RunData.STEPS_PER_ACT)
	# 第一大關的頭目瘋牛：打贏先放場上慶祝。
	await _open(MATCH)
	gm = await _match()
	_win(gm)
	var result: GameResult = gm.hud._result
	await _until(func() -> bool: return result.visible and result.again_button.visible)
	result.skip()
	await _frames(3)
	var loot: int = gm.run_match.loot + (gm.station["helmets"] as int)
	var beat := result.find_child("Beat", true, false) as Label
	var words := result.find_child("Loot", true, false).get_child(1) as Label
	_check(run.state == State.BOON and get_tree().current_scene == gm, "打贏瘋牛：勝負已經記好，畫面還停在場上")
	_check(beat != null and beat.text == "打倒了瘋牛" and words.text == "拿到 %d 個頭盔" % loot and loot >= 3, "慶祝：寫打倒了瘋牛、這場拿到 %d 個頭盔" % loot)
	_check(result.again_button.text == "繼續" and not result.achievements_button.visible and not result.home_button.visible, "慶祝：只有一顆「繼續」")
	_check(result.stage.cast.size() == 4 and result.stage.cast[0]["character"] == gm.player and gm.player.visual.stage_face == &"happy", "慶祝：四個人在台上，自己站中間做勝利動作")
	_check(gm.crowd.stands.strength() > 0.0 and not gm.hud.hand_row.is_visible_in_tree(), "慶祝：看台上的觀眾在歡呼，對戰的介面收起來")
	var box := result._board.get_global_rect().merge(result.again_button.get_global_rect())
	_check(SafeArea.rect().encloses(box), "慶祝：右邊面板與「繼續」都在安全區裡（%s）" % box)
	var fresh := gm.achievements.fresh.map(func(entry: Dictionary) -> String: return entry["id"])
	# 「撐住了」第 1 站就拿了，這一場沒有新的：面板上就不列成就。
	_check(fresh.is_empty() and result.find_child("Got_*", true, false) == null, "這一場沒拿到成就：慶祝這一頁不列（%s）" % "、".join(fresh))
	_check(gm.achievements.progress.bosses == 1 and not gm.achievements.progress.has("rome"), "成就：打倒過 1 個頭目，還沒到羅馬")
	result.again_button.pressed.emit()
	screen = await _screen()
	_check(screen.page is RunBoon, "按「繼續」：去選強化")
	run.pick_boon(run.boon_offer()[0])
	# 第二大關用進度直接走過，頭目真的打：打贏就是走到第三大關了，「到羅馬了」在慶祝那一頁秀。
	_walk_to(run, RunData.STEPS_PER_ACT * 2)
	await _open(MATCH)
	gm = await _match()
	_win(gm)
	result = gm.hud._result
	await _until(func() -> bool: return result.visible and result.again_button.visible)
	result.skip()
	await _frames(3)
	var progress := AchievementProgress.load_saved()
	_check(progress.has("rome") and not progress.has("free") and gm.achievements.progress.bosses == 2, "打贏第二大關的頭目：拿到「到羅馬了」，還沒有「自由了」，打倒過 2 個頭目")
	_check(result.find_child("Got_rome", true, false) != null, "慶祝這一頁列出「到羅馬了」")
	result.again_button.pressed.emit()
	screen = await _screen()
	_check(screen.page is RunBoon and run.boons.size() == 1, "按「繼續」：去選第二個強化")
	run.pick_boon(run.boon_offer()[0])
	# 第三大關走到頭目前面（最後一步前的那一站不給牌，打完直接在路線圖上）。
	_walk_to(run, RunData.STEPS - 1)
	run.enter(run.lineup(RunData.STEPS - 1)[0]["id"])
	run.finish_fight(true, 100, 1, 1)
	# 最後一站（冠軍）：倒下不放慶祝，也不給「自由了」。
	var last: Dictionary = run.lineup(RunData.STEPS)[0]
	var kept := _bytes(RunProgress.TEST_PATH)
	# 這一場固定帶著「擋下致命一擊」（牌照種子抽，三趟大約一趟會抽到；以前抽到的那幾趟就卡在這裡）：第一下被擋掉、補第二下才倒，結算一樣要出得來。
	# 加在 kept 之後，下面讀回去的那份存檔沒有這張。
	if not &"risk_last" in run.perks:
		run.perks.append(&"risk_last")
	run.enter(last["id"])
	await _open(MATCH)
	gm = await _match()
	shown = [false]
	gm.hud._result.visibility_changed.connect(func() -> void: shown[0] = true)
	_take_down(gm.player, gm.characters[1])
	_check(gm.player.perks.triggers.get(&"risk_last", 0) == 1 and not gm.player.is_alive(), "最後一站帶著「擋下致命一擊」：第一下被擋掉，補第二下才倒")
	await _screen()
	_check(not shown[0] and run.state == State.RESULT and not run.won and not AchievementProgress.load_saved().has("free"), "最後一站倒下：不放慶祝，直接結算，沒有「自由了」")
	# 回到進最後一站之前，這次打贏。
	var file := FileAccess.open(RunProgress.TEST_PATH, FileAccess.WRITE)
	file.store_buffer(kept)
	file.close()
	RunProgress.forget()
	run = RunProgress.current()
	_check(run.state == State.MAP and run.step() == RunData.STEPS, "（測試）讀回最後一站前的存檔")
	run.enter(last["id"])
	await _open(MATCH)
	gm = await _match()
	_win(gm)
	result = gm.hud._result
	await _until(func() -> bool: return result.visible and result.again_button.visible)
	result.skip()
	await _frames(3)
	var boss_name: String = RunData.kind(last["kinds"][0])["name"]
	_check((result.find_child("Beat", true, false) as Label).text == "打倒了%s" % boss_name and run.won, "打贏最後一站：放慶祝，寫打倒了%s" % boss_name)
	progress = gm.achievements.progress
	_check(progress.has("free") and progress.bosses == 3 and not progress.has("four") and Achievements.amount(progress, Achievements.find("four")) == 3, "成就：拿到「自由了」，四個都打倒是 3／4")
	_check(result.find_child("Got_free", true, false) != null, "慶祝這一頁列出「自由了」")
	result.again_button.pressed.emit()
	screen = await _screen()
	_check(screen.page is RunResult or screen.page is RunStory, "按「繼續」：去這一趟的結算")
	_check(RunScreen.fresh_achievements.is_empty() and _fresh_shown(screen).is_empty(), "頭目站在慶祝那一頁秀過了：不會交給後面的頁再秀一遍")
	RunProgress.playing = false


# ---------- 工具 ----------

## 用進度直接走到第 step 站前面（打贏、選牌、選強化都挑第一個；不用打的站挑不用打的），第 step 站如果是頭目站就順便走進去。
func _walk_to(run: RunProgress, step: int) -> void:
	while run.step() < step:
		var entry: Dictionary = run.lineup(run.step())[0]
		run.enter(entry["id"])
		match run.state:
			State.FIGHT:
				run.finish_fight(true, 100, 1, 1)
			State.SHOP:
				run.leave_shop()
			State.EVENT:
				run.choose_event(1)
		if run.state == State.PICK:
			run.pick(run.offer[0])
		if run.state == State.BOON:
			run.pick_boon(run.boon_offer()[0])
	var next: Dictionary = run.lineup(step)[0]
	if next["kind"] == RunData.StationKind.BOSS:
		run.enter(next["id"])


## 直接指定正在打這一站、手上帶這些（只在記憶體裡）。
func _open_station(id: StringName, perks: Array[StringName], boon: StringName) -> GameManager:
	RunProgress.forget()
	var run := RunProgress.current()
	var entry := RunData.station(id)
	run.station = id
	run.state = State.FIGHT
	run.perks = perks.duplicate()
	run.boon = boon
	RunProgress.playing = true
	MatchRules.next = RunData.match_rules(entry)
	await _open(MATCH)
	return await _match()


## 這一頁右上秀了哪幾個剛拿到的成就（id）；沒秀就是空的。
func _fresh_shown(screen: RunScreen) -> Array[String]:
	var shown: Array[String] = []
	for node in screen.page.find_children("Got_*", "", true, false):
		shown.append(String(node.name).trim_prefix("Got_"))
	return shown


func _take_down(victim: SlimeCharacter, by: SlimeCharacter) -> void:
	victim.invuln_left = 0.0
	victim.receive_hit(by, victim.health.max_hp, Vector3.RIGHT)
	# 手上有「擋下致命一擊」的人第一下不算，再補一下（這一趟的牌是照種子抽的，三趟大約有一趟會抽到）。
	if victim.is_alive():
		victim.receive_hit(by, victim.health.max_hp, Vector3.RIGHT)
	if victim.is_alive():
		_check(false, "打不倒%s（補了第二下還站著）" % victim.display_name)


func _win(gm: GameManager) -> void:
	for foe in gm.characters.slice(1):
		if foe.is_alive():
			_take_down(foe, gm.player)


func _screen() -> RunScreen:
	await _until(func() -> bool: return get_tree().current_scene is RunScreen and get_tree().current_scene.is_node_ready())
	await get_tree().process_frame
	return get_tree().current_scene as RunScreen


func _match() -> GameManager:
	await _until(func() -> bool: return get_tree().current_scene is GameManager and get_tree().current_scene.is_node_ready())
	var gm := get_tree().current_scene as GameManager
	for character in gm.characters:
		for child in character.get_children():
			if child is AIController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
				character.move_input = Vector2.ZERO
	gm.safe_zone.lethal = false
	await get_tree().process_frame
	return gm


func _open(path: String) -> void:
	var old_id := get_tree().current_scene.get_instance_id() if get_tree().current_scene != null else 0
	get_tree().paused = false
	get_tree().change_scene_to_file(path)
	await _until(func() -> bool:
		var scene := get_tree().current_scene
		return scene != null and scene.get_instance_id() != old_id and scene.is_node_ready()
	)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _until(ready: Callable, limit := 20.0) -> void:
	var deadline := Time.get_ticks_msec() + int(limit * 1000.0)
	while not ready.call():
		if Time.get_ticks_msec() > deadline:
			_check(false, "等太久了")
			return
		await get_tree().process_frame


func _bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()


## 只清測試用的檔。
func _clean() -> void:
	for path: String in [RunProgress.TEST_PATH, AchievementProgress.TEST_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _check(ok: bool, what: String) -> void:
	if ok:
		_passes += 1
		print("[roadwrap] PASS %s" % what)
	else:
		_failures.append(what)
		print("[roadwrap] FAIL: %s" % what)
