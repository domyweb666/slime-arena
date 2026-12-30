extends Node
## 「打進羅馬」的測試（正常遊玩不會載入）：資料表、抽牌規則、存檔與壞檔、從開始畫面走完一趟、暫停選單的整趟重來與放棄這趟、
## 分隊、一對一、沒隊伍時照舊、不出問號箱那些、牌的鉤子有沒有接到、機關的避開與通知、每一種對手。
## 用法：godot --headless --path . res://scenes/debug/RunTest.tscn -- --autotest-run

const FLAG := "--autotest-run"
const START := "res://scenes/main/Start.tscn"
const MATCH := "res://scenes/main/Main.tscn"


## 記下每個鉤子被呼叫幾次、照要求改數字的牌。
class SpyPerks:
	extends Perks
	var calls: Dictionary[String, int] = {}
	var bonus := 0
	var bounce_kill := false

	func _note(what: String) -> void:
		calls[what] = calls.get(what, 0) + 1

	func modify_hit(_victim: SlimeCharacter, damage: int, knock: float) -> Dictionary:
		_note("hit")
		return {"damage": damage + bonus, "knock": knock}

	func on_wall_bounce(victim: SlimeCharacter, _at: Vector3, _normal: Vector3) -> void:
		_note("wall")
		if bounce_kill:
			victim.receive_light_hit(_character, victim.health.max_hp, Vector3.RIGHT)

	func on_crash(_flyer: SlimeCharacter, _victim: SlimeCharacter, _depth: int) -> void:
		_note("crash")

	func on_kill(_victim: SlimeCharacter) -> void:
		_note("kill")

	func on_landed(_center: Vector3, _victims: Array[SlimeCharacter]) -> void:
		_note("landed")


## 場中間一塊不能踩的圓，順便記撞牆。
class SpyHazard:
	extends Hazard
	const RADIUS := 2.25
	var walls := 0

	func is_deadly_at(point: Vector3, margin: float) -> bool:
		return Vector2(point.x, point.z).length() < RADIUS + margin

	func push_away_from(point: Vector3) -> Vector3:
		var away := Vector3(point.x, 0.0, point.z)
		return away.normalized() if away.length() > 0.01 else Vector3.RIGHT

	func on_wall_hit(_character: SlimeCharacter, _at: Vector3, _normal: Vector3, _speed: float) -> void:
		walls += 1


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
	for path: String in [RunProgress.SAVE_PATH, CareerProgress.SAVE_PATH, LeagueProgress.SAVE_PATH, AchievementProgress.SAVE_PATH]:
		_real_files[path] = _bytes(path)
	_check(RunProgress.path_for_run() == RunProgress.TEST_PATH, "測試用另一個存檔")
	_test_table()
	_test_offers()
	_test_progress()
	_test_broken_saves()
	_clean()
	RunProgress.forget()
	await _test_full_run()
	await _test_pause_menu()
	await _test_teams()
	await _test_duel()
	await _test_no_team()
	await _test_perk_hooks()
	await _test_hazards()
	await _test_kinds()
	for path in _real_files:
		_check(_bytes(path) == _real_files[path], "真的存檔沒動到：%s" % path)
	_clean()
	print("[runtest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures.size()])
	for failure in _failures:
		print("[runtest] 失敗：%s" % failure)
	get_tree().quit(1 if not _failures.is_empty() else 0)


# ---------- 不用開場景的 ----------

func _test_table() -> void:
	_check(RunData.draw_route(1).slice(0, RunData.STEPS_PER_ACT).map(func(open: Array) -> int: return open.size()) == [1, 2, 2, 2, 1, 1], "第一大關六步，二、三、四步是二選一")
	for entry in RunData.STATIONS:
		if not RunData.is_fight(entry):
			continue
		var rules := RunData.match_rules(entry)
		_check(rules.enemy_kinds.size() == rules.fighter_count - 1, "%s：每個對手都有種類" % entry["name"])
		_check(rules.enemy_kinds.all(func(id: StringName) -> bool: return not RunData.kind(id).is_empty()) and rules.hazards.all(func(id: StringName) -> bool: return Hazard.SCRIPTS.has(id) and not RunData.hazard(id).is_empty()), "%s：對手與機關都認得" % entry["name"])
		MatchRules.next = rules
		var copy := MatchRules.for_match()
		var same := true
		for property in rules.get_script().get_script_property_list():
			if property["usage"] & PROPERTY_USAGE_STORAGE:
				same = same and copy.get(property["name"]) == rules.get(property["name"])
		_check(same and copy != rules, "%s：for_match 每一欄都有抄到" % entry["name"])
	MatchRules.next = null
	var plain := MatchRules.for_match()
	_check(plain.run_station == &"" and plain.classic_pickups and not plain.crowd_drops and not plain.enemies_allied and plain.hazards.is_empty() and plain.enemy_kinds.is_empty(), "沒指定時跟以前一樣")
	for school in RunData.SCHOOLS:
		var rarities := RunData.PERKS.filter(func(entry: Dictionary) -> bool: return entry["school"] == school).map(func(entry: Dictionary) -> int: return entry["rarity"])
		_check(rarities == [RunData.Rarity.COMMON, RunData.Rarity.COMMON, RunData.Rarity.RARE, RunData.Rarity.LEGEND], "%s派四張：普通、普通、稀有、傳說" % RunData.SCHOOLS[school])


func _test_offers() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var good := true
	var rare_good := true
	var counts := {RunData.Rarity.COMMON: 0, RunData.Rarity.RARE: 0, RunData.Rarity.LEGEND: 0}
	for i in 4000:
		var owned: Array[StringName] = []
		for step in 3:
			var offer := RunData.draw_offer(rng, owned, step == 2)
			var cards := offer.map(func(id: StringName) -> Dictionary: return RunData.perk(id))
			good = good and offer.size() == 3 and offer[0] != offer[1] and offer[1] != offer[2] and offer[0] != offer[2] and not offer.any(func(id: StringName) -> bool: return id in owned)
			if not owned.is_empty():
				var schools := owned.map(func(id: StringName) -> StringName: return RunData.perk(id)["school"])
				good = good and cards.any(func(card: Dictionary) -> bool: return card["school"] in schools)
			if step == 2:
				rare_good = rare_good and cards.any(func(card: Dictionary) -> bool: return card["rarity"] != RunData.Rarity.COMMON)
			owned.append(offer.pick_random())
		# 第一張抽的照機會：直接看單抽。
		var picked: Array[Dictionary] = []
		RunData._take(rng, RunData.PERKS, RunData.PERKS.duplicate(), picked)
		counts[picked[0]["rarity"]] += 1
	_check(good, "三張不重複、沒拿過、有某派之後至少一張同派（各抽 4000 次）")
	_check(rare_good, "硬仗：至少一張稀有以上")
	_check(absf(counts[RunData.Rarity.COMMON] / 40.0 - 70.0) < 3.0 and absf(counts[RunData.Rarity.RARE] / 40.0 - 25.0) < 3.0 and absf(counts[RunData.Rarity.LEGEND] / 40.0 - 5.0) < 1.5, "稀有度大約 70／25／5：%s" % counts)


func _test_progress() -> void:
	_clean()
	var run := RunProgress.load_saved()
	var most := run.max_hp()
	_check(run.state == RunProgress.State.MAP and run.step() == 1 and run.hp == most and run.perks.is_empty(), "沒有存檔：從第一站開始，滿血")
	_check(not run.enter(&"boss") and not run.enter(&"spikes") and run.state == RunProgress.State.MAP, "還沒到的站不能去")
	CareerProgress.playing = true
	LeagueProgress.playing = true
	_check(run.enter(&"sand") and run.state == RunProgress.State.FIGHT and MatchRules.next.run_station == &"sand", "走進沙坑：下一場就是這一站")
	_check(RunProgress.playing and not CareerProgress.playing and not LeagueProgress.playing, "其他玩法的旗標關掉")
	_check(MatchRules.next.fighter_count == 3 and MatchRules.next.lives == 1 and not MatchRules.next.classic_pickups and MatchRules.next.crowd_drops, "沙坑 3 人、一條命、沒有問號箱、觀眾會丟東西")
	var again := RunProgress.load_saved()
	_check(again.state == RunProgress.State.RESULT and not again.won and again.left_mid_fight and again.choices().is_empty(), "打到一半關掉：回來這一趟已經結束（細節在 route 那一組測）")
	run.save()
	run.finish_fight(true, 60, 2, 2)
	_check(run.state == RunProgress.State.PICK and run.hp == most and RunData.station(&"sand")["heal"] == 1.0 and run.offer.size() == 3 and run.helmets == 2, "第 1 站贏了：補滿血（不會超過上限）、三張牌、頭盔入袋")
	again = RunProgress.load_saved()
	_check(again.state == RunProgress.State.PICK and again.offer == run.offer and again.hp == run.hp, "還沒選就關掉：同一組三張")
	var other := RunData.PERKS.filter(func(e: Dictionary) -> bool: return not e["id"] in run.offer)[0]["id"] as StringName
	_check(not run.pick(other) and run.pick(run.offer[1]) and run.perks.size() == 1 and run.offer.is_empty() and run.state == RunProgress.State.MAP, "只能拿三張裡的；拿了回路線圖")
	_check(run.choices().size() == 2 and not run.pick(&"wall_hurt"), "第二站二選一")
	run.enter(&"pit")
	run.finish_fight(true, 60, 3, 3)
	_check(run.helmets == 7 and run.hp == 60 + roundi(most * RunData.heal_of(RunData.station(&"pit"))), "深坑贏了多給 2 個頭盔；剩的血帶著、補 %d%%" % roundi(RunData.heal_of(RunData.station(&"pit")) * 100.0))
	run.pick(run.offer[0])
	run.hp = 20
	_check(run.enter(&"rest") and run.state == RunProgress.State.MAP and run.step() == 4 and run.hp == 20 + roundi(most * 0.4) and run.offer.is_empty(), "休息：補 40%，不打、不給牌，直接到第四站")
	_check(not run.enter(&"boss"), "頭目在第 6 步，還不能去")
	run.enter(&"brazier")
	run.finish_fight(true, 100, 0, 0)
	run.pick(run.offer[0])
	run.enter(&"ring")
	run.finish_fight(true, 100, 0, 0)
	_check(run.state == RunProgress.State.MAP and run.step() == 6 and run.helmets_total == 10 and run.perks.size() == 3, "頭目前一步打贏不選牌，多拿 3 個頭盔")
	run.enter(&"boss")
	run.finish_fight(true, 5, 5, 3)
	_check(run.state == RunProgress.State.BOON and not run.won and run.path.size() == 6 and run.helmets_total == 15 and run.offer.is_empty() and run.hp == most, "打贏瘋牛：補滿血，不選牌、改選強化")
	_check(RunProgress.load_saved().state == RunProgress.State.BOON and RunProgress.load_saved().boon_offer() == run.boon_offer(), "還沒選強化就關掉：同一組三個")
	_check(run.pick_boon(run.boon_offer()[0]) and run.state == RunProgress.State.MAP and run.step() == 7 and run.act() == 1 and run.bosses_beaten == ([&"bull"] as Array[StringName]), "選了強化：往第二大關第 1 步，瘋牛記成打倒過")
	run.start_again()
	_check(run.state == RunProgress.State.MAP and run.path.is_empty() and run.perks.is_empty() and run.hp == most and run.helmets == 0 and run.helmets_total == 15, "再來一趟：從頭開始，頭盔總數留著")
	_check(run.boon == &"" and run.bosses_beaten == ([&"bull"] as Array[StringName]), "再來一趟：強化沒了，打倒過的頭目留著")
	run.enter(&"sand")
	run.finish_fight(false, 0, 1, 1)
	_check(run.state == RunProgress.State.RESULT and not run.won and run.helmets_total == 16 and RunProgress.load_saved().state == RunProgress.State.RESULT, "輸了：一趟結束，打倒人的頭盔留著")


func _test_broken_saves() -> void:
	var values := {
		"version": "3", "run_seed": "5", "hp": "80", "helmets": "2", "takedowns": "2", "helmets_total": "9", "runs": "1", "won": "false", "state": "0",
		"station": "\"\"", "path": "[\"sand\"]", "perks": "[\"wall_hurt\"]", "offer": "[]",
		"boons": "[]", "bet": "false", "next_drum": "false", "next_helper": "false",
		"bosses_beaten": "[]", "stories": "[]", "bought": "[]", "shop_cards": "[]",
	}
	var cases := {
		"好的": {}, "不是設定檔": null, "版本": {"version": "9"}, "血是 0": {"hp": "0"}, "血是字": {"hp": "\"a\""}, "狀態": {"state": "7"},
		"站跳過": {"path": "[\"pit\"]"}, "不認得的站": {"path": "[\"moon\"]"}, "不認得的牌": {"perks": "[\"god\"]"},
		"牌太多": {"perks": "[\"wall_hurt\", \"crash_hurt\"]"}, "牌重複": {"perks": "[\"wall_hurt\", \"wall_hurt\"]"}, "選牌卻沒牌": {"state": "2"},
		"沒走完卻贏了": {"state": "3", "won": "true"}, "在打不存在的站": {"state": "1", "station": "\"boss\""}, "在打休息": {"state": "1", "station": "\"rest\""},
		"少一欄": {"offer": ""}, "不認得的強化": {"boons": "[\"boon_fly\"]"}, "還沒打頭目卻有強化": {"boons": "[\"boon_chain\"]"}, "少了強化那一欄": {"boons": ""},
		"不在商人站卻有買東西": {"bought": "[\"drum\"]"}, "賭注不是是或否": {"bet": "3"}, "沒看過的故事": {"stories": "[\"moon\"]"},
	}
	for name_: String in cases:
		_clean()
		var text := "這不是設定檔 [["
		if cases[name_] != null:
			text = "[run]\n"
			var merged: Dictionary = values.merged(cases[name_], true)
			for key: String in merged:
				if merged[key] != "":
					text += "%s=%s\n" % [key, merged[key]]
		var file := FileAccess.open(RunProgress.TEST_PATH, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		var run := RunProgress.load_saved()
		if name_ == "好的":
			_check(run.notice.is_empty() and run.hp == 80 and run.step() == 2 and run.helmets_total == 9 and run.perks == ([&"wall_hurt"] as Array[StringName]), "好的存檔讀得進來")
			continue
		var kept := _broken_files()
		_check(run.notice == RunProgress.NOTICE_BROKEN and run.step() == 1 and run.perks.is_empty() and run.helmets_total == 0 and kept.size() == 1 and FileAccess.get_file_as_string("user://" + kept[0]) == text, "壞存檔（%s）：從頭開始，原本那份留著" % name_)
		_check(run.save() and RunProgress.load_saved().notice.is_empty(), "壞存檔（%s）：之後照常能存" % name_)


# ---------- 從開始畫面走完一趟 ----------

func _test_full_run() -> void:
	await _open(START)
	var start := get_tree().current_scene as StartScreen
	await get_tree().process_frame
	_check(start._main_page.get_child(0) == start.run_button and start.run_button.text == "打進羅馬", "開始畫面第一顆是「打進羅馬」")
	await _press(start.run_button, "「打進羅馬」")
	var screen := await _screen()
	_check(screen.page is RunMap and (screen.page as RunMap).buttons.keys() == [&"sand"], "路線圖：只有第一站能按")
	await _go(screen, &"sand", "沙坑")
	var gm := await _match()
	var run := RunProgress.current()
	_check(gm.run == run and gm.career == null and gm.league == null and gm.characters.size() == 3 and gm.crowd != null, "開打：是「打進羅馬」這一場，3 個人，有觀眾")
	_check(gm.player.health.max_hp == run.max_hp() and gm.characters[1].health.max_hp == 100 and gm.characters[1].kind.id == &"recruit" and gm.player.kind == null, "血量照資料表，對手有種類、玩家沒有")
	_check(not gm.book_spawner.is_processing() and not gm.item_spawner.is_processing() and not gm.finisher_director.is_processing() and not gm.hud.item_button.visible, "不出問號箱、技能書、必殺球，道具鈕藏起來")

	gm.player.health.hp = 70
	screen = await _win(gm)
	_check(run.hp == run.max_hp() and run.helmets == 2 and screen.page is RunPick, "贏了：不走舊的結算頁，直接到選牌；第 1 站打贏補滿血")
	var card := run.offer[0]
	await _take(screen, card, "第一張牌")
	_check(screen.page is RunMap and run.perks == ([card] as Array[StringName]), "選完回路線圖")
	await _go(screen, &"spikes", "尖刺牆")
	gm = await _match()
	_check(gm.player.health.hp == run.hp and gm.player.perks.has(card) and gm.characters[1].perks.owned.is_empty() and gm.hazards.size() == 1, "第二場：血與牌帶進場，牌只有自己有，場上有機關")
	gm.player.health.hp = 70
	screen = await _win(gm)
	_check(run.hp == 70 + roundi(run.max_hp() * RunData.heal_of(RunData.station(&"spikes"))), "第二場贏了：剩的血帶著，補 %d%%" % roundi(RunData.heal_of(RunData.station(&"spikes")) * 100.0))
	await _take(screen, run.offer[2], "第三張牌")
	await _go(screen, &"rest", "休息")
	_check(screen.page is RunRest and run.healed == (screen.page as RunRest).bar.value - (screen.page as RunRest).bar.before, "休息：看得到補了多少血")
	await _press((screen.page as RunRest).continue_button, "「繼續」")
	_check(screen.page is RunMap and run.step() == 4, "休息：不用打，直接到第四站")
	await _go(screen, &"brazier", "火盆")
	gm = await _match()
	_check(is_equal_approx(ArenaBounds.half.x, 10.0), "第 4 步：換到木造場地")
	screen = await _win(gm)
	await _take(screen, run.offer[0], "一張牌")
	await _go(screen, &"ring", "小擂台")
	gm = await _match()
	screen = await _win(gm)
	_check(screen.page is RunMap and run.step() == 6 and run.perks.size() == 3, "頭目前一步打贏：不選牌，直接回路線圖")
	await _go(screen, &"boss", "瘋牛")
	gm = await _match()
	var bull := gm.characters[1]
	_check(bull.elite_id == "bull" and bull.health.max_hp == 420 and bull.signature != null and bull.kind.id == &"bull", "頭目：瘋牛，血 420，有招式")
	_check(gm.player.team != 0 and bull.team == gm.characters[2].team and bull.team == gm.characters[3].team and bull.is_foe(gm.player) and not bull.is_foe(gm.characters[2]), "頭目跟小兵同一隊")
	screen = await _win(gm)
	_check(screen.page is RunBoon and not run.won and run.path.size() == 6 and run.hp == run.max_hp(), "打贏瘋牛：補滿血，到選強化那一頁")
	var boons := screen.page as RunBoon
	var boon_id: StringName = boons.buttons.keys()[1]
	await _press(boons.buttons[boon_id], "第二個強化")
	_check(screen.page is RunMap and run.boon == boon_id and run.step() == 7, "選了強化：回路線圖，往第二大關")
	var fifth: Dictionary = run.lineup(7)[0]
	await _go(screen, fifth["id"], fifth["name"])
	gm = await _match()
	_check(is_equal_approx(ArenaBounds.half.x, 10.0) and gm.player.inventory.has_book(RunData.boon(boon_id)["book"]) and not gm.characters[1].inventory.has_book(RunData.boon(boon_id)["book"]), "第二大關第 1 步：木造場地，強化帶進場、只有自己有")
	_take_down(gm.player, gm.characters[1])
	screen = await _screen()
	_check(screen.page is RunResult and not run.won and run.path.size() == 6, "倒在第二大關第 1 步：一趟結算")
	await _press((screen.page as RunResult).again_button, "「再來一趟」")
	_check(screen.page is RunMap and run.step() == 1 and run.perks.is_empty(), "再來一趟：回第一站")
	await _go(screen, &"sand", "沙坑")
	gm = await _match()
	_take_down(gm.player, gm.characters[1])
	screen = await _screen()
	_check(screen.page is RunResult and not run.won and run.state == RunProgress.State.RESULT, "輸了：到結算")
	await _press((screen.page as RunResult).home_button, "「回主畫面」")
	await _until(func() -> bool: return get_tree().current_scene is StartScreen)
	_check(get_tree().current_scene is StartScreen, "回得到主畫面")


# ---------- 暫停選單：一條命，不能重打同一站 ----------

## 贏過沙坑、拿了一張牌，尖刺牆打到一半（血剩 5、打倒一個人）按暫停。
func _pause_mid_fight() -> GameManager:
	_clean()
	RunProgress.forget()
	var run := RunProgress.current()
	run.enter(&"sand")
	run.finish_fight(true, 60, 2, 2)
	run.pick(run.offer[0])
	run.enter(&"spikes")
	await _open(MATCH)
	var gm := await _match()
	gm.player.health.hp = 5
	_take_down(gm.characters[1], gm.player)
	gm.pause_match()
	await get_tree().process_frame
	_check(get_tree().paused and gm.pause_menu.visible and gm.run == run and gm.run_match.loot > 0, "尖刺牆打到一半暫停得了")
	return gm


## 等到換成別的場景（不管換到哪一個）。
func _next_scene(old_id: int) -> Node:
	await _until(func() -> bool:
		var scene := get_tree().current_scene
		return scene != null and scene.get_instance_id() != old_id and scene.is_node_ready()
	)
	return get_tree().current_scene


func _test_pause_menu() -> void:
	# 整趟重來。
	var gm := await _pause_mid_fight()
	var run := RunProgress.current()
	var menu := gm.pause_menu
	_check(menu.restart_button.text == "整趟重來" and menu.home_button.text == "放棄這趟", "打進羅馬的暫停選單寫「整趟重來」「放棄這趟」（現在是「%s」「%s」）" % [menu.restart_button.text, menu.home_button.text])
	var old_id := gm.get_instance_id()
	await _press(menu.restart_button, "「整趟重來」")
	var scene := await _next_scene(old_id)
	var replay := scene as GameManager
	_check(replay == null, "整趟重來：不會重打同一站" + ("" if replay == null else "（重打了%s，血從 5 變回 %d）" % [replay.station["name"], replay.player.health.hp]))
	var screen := scene as RunScreen
	_check(screen != null and screen.page is RunMap and (screen.page as RunMap).buttons.keys() == [&"sand"], "整趟重來：回路線圖，只有第 1 站能按")
	_check(run.state == RunProgress.State.MAP and run.step() == 1 and run.perks.is_empty() and run.hp == run.max_hp() and run.helmets == 0, "整趟重來：牌、血、進度都清掉（第 %d 站、%d 張牌、血 %d）" % [run.step(), run.perks.size(), run.hp])
	_check(run.runs == 0 and run.helmets_total == 2, "整趟重來：不算倒下一次，這一場打倒人的頭盔不算（%d 趟、頭盔共 %d）" % [run.runs, run.helmets_total])
	var saved := RunProgress.load_saved()
	_check(saved.state == RunProgress.State.MAP and saved.path.is_empty() and saved.perks.is_empty() and saved.hp == saved.max_hp(), "整趟重來：存檔也是從第 1 站開始")
	_check(not get_tree().paused and is_equal_approx(Engine.time_scale, 1.0), "整趟重來：沒暫停、速度 1")
	if screen != null:
		await _go(screen, &"sand", "重來後的沙坑")
		gm = await _match()
		_check(gm.station["id"] == &"sand" and gm.player.health.hp == run.max_hp() and gm.player.perks.owned.is_empty(), "整趟重來：第 1 站滿血、沒有牌進場")

	# 放棄這趟。
	gm = await _pause_mid_fight()
	run = RunProgress.current()
	var loot := gm.run_match.loot
	await _press(gm.pause_menu.home_button, "「放棄這趟」")
	await _until(func() -> bool: return get_tree().current_scene is StartScreen and get_tree().current_scene.is_node_ready())
	_check(run.state == RunProgress.State.RESULT and not run.won and run.runs == 1 and run.helmets_total == 2 + loot, "放棄這趟：照倒下記，這一趟結束，打倒人的頭盔留著（狀態 %d、%d 趟、血 %d）" % [run.state, run.runs, run.hp])
	saved = RunProgress.load_saved()
	_check(saved.state == RunProgress.State.RESULT and saved.choices().is_empty() and not saved.enter(&"spikes") and not saved.enter(&"sand"), "放棄這趟：存檔也是結束，哪一站都進不去")
	_check(not get_tree().paused and is_equal_approx(Engine.time_scale, 1.0), "放棄這趟：沒暫停、速度 1")
	await _press((get_tree().current_scene as StartScreen).run_button, "放棄後再進「打進羅馬」")
	screen = await _screen()
	_check(screen.page is RunResult, "放棄這趟：回來是結算，不能接著打（現在能去：%s，血 %d）" % [run.choices().map(func(e: Dictionary) -> StringName: return e["id"]), run.hp])
	if screen.page is RunResult:
		await _press((screen.page as RunResult).again_button, "放棄後的「再來一趟」")
		_check(screen.page is RunMap and run.step() == 1 and run.perks.is_empty() and run.hp == run.max_hp(), "放棄後再來一趟：第 1 站、滿血、沒有牌")

	# 不是「打進羅馬」：照舊。
	var state_before := run.state
	var runs_before := run.runs
	gm = await _open_match(_rules(4))
	_check(gm.run == null and gm.pause_menu.restart_button.text == "重新開始" and gm.pause_menu.home_button.text == "回主畫面", "其他模式的暫停選單：字照舊")
	gm.player.health.hp = 5
	_take_down(gm.characters[1], gm.player)
	gm.pause_match()
	old_id = gm.get_instance_id()
	await _press(gm.pause_menu.restart_button, "其他模式的「重新開始」")
	await _next_scene(old_id)
	gm = await _match()
	_check(gm.run == null and gm.match_manager.is_running() and gm.match_manager.survivors().size() == 4 and gm.player.health.hp == gm.player.health.max_hp, "其他模式的重新開始：照舊重打同一場")
	gm.pause_match()
	await _press(gm.pause_menu.home_button, "其他模式的「回主畫面」")
	await _until(func() -> bool: return get_tree().current_scene is StartScreen and get_tree().current_scene.is_node_ready())
	_check(get_tree().current_scene is StartScreen and run.state == state_before and run.runs == runs_before, "其他模式的回主畫面：照舊，沒動到「打進羅馬」的進度")


# ---------- 規則 ----------

func _rules(fighters: int, allied := false) -> MatchRules:
	var rules := MatchRules.create(fighters, 0, 16.0, 1, MatchRules.MIN_FIGHTERS)
	rules.enemies_allied = allied
	return rules


func _open_match(rules: MatchRules) -> GameManager:
	RunProgress.playing = false
	CareerProgress.playing = false
	LeagueProgress.playing = false
	MatchRules.next = rules
	await _open(MATCH)
	return await _match()


func _test_teams() -> void:
	var gm := await _open_match(_rules(4, true))
	var own := gm.player
	var foes := gm.characters.slice(1)
	_check(own.is_foe(foes[0]) and foes[0].is_foe(own) and not foes[0].is_foe(foes[1]) and not own.is_foe(own), "分隊：玩家對全部人，對手互相不打")
	var ai := _ai_of(foes[0])
	ai._scan()
	_check(ai._enemies == ([own] as Array[SlimeCharacter]), "電腦只找玩家")

	_place(own, Vector3(-5, 0, 0))
	_place(foes[0], Vector3(0, 0, 0))
	_place(foes[1], Vector3(1, 0, 0))
	_place(foes[2], Vector3(5, 0, 5))
	var result := DamageSystem.circle_attack(foes[0], Vector3.ZERO, 3.0, 20)
	_check(result.victims.is_empty() and foes[1].health.hp == foes[1].health.max_hp, "跳斬打不到同隊")
	_check(not DamageSystem.move_attack(foes[0], foes[1], 20, Vector3.RIGHT, 3.0) and DamageSystem.move_attack(foes[0], foes[1], 20, Vector3.RIGHT, 0.0, true), "招式打不到同隊；開了連自己人也打的就打得到")
	own.global_position = Vector3(0.5, 0, 0.5)
	result = DamageSystem.circle_attack(foes[0], Vector3.ZERO, 3.0, 20)
	_check(result.victims == ([own] as Array[SlimeCharacter]), "跳斬打得到玩家")
	_settle([own])

	# 玩家砸飛的敵人撞到他的同伴。
	_place(own, Vector3(-5, 0, 0))
	_place(foes[0], Vector3(-3, 0, 0))
	_place(foes[1], Vector3(-1, 0, 0))
	foes[1].health.reset()
	var hits: Array = []
	var on_crash := func(flyer: SlimeCharacter, victim: SlimeCharacter, by: SlimeCharacter, _lethal: bool) -> void: hits.append([flyer, victim, by])
	GameEvents.crash_hit.connect(on_crash)
	foes[0].receive_hit(own, 10, Vector3.RIGHT)
	await _until(func() -> bool: return foes[0].state == SlimeCharacter.State.FREE)
	_check(hits.size() > 0 and hits[0] == [foes[0], foes[1], own] and foes[1].health.hp < foes[1].health.max_hp, "被玩家砸飛的敵人撞到同伴：照樣受傷，算玩家的")

	# 對手砸飛玩家，撞不到自己的同伴。
	hits.clear()
	_settle([foes[0], foes[1], own])
	_place(foes[0], Vector3(-5, 0, 0))
	_place(own, Vector3(-3, 0, 0))
	_place(foes[1], Vector3(-1, 0, 0))
	own.receive_hit(foes[0], 10, Vector3.RIGHT)
	await _until(func() -> bool: return own.state == SlimeCharacter.State.FREE)
	_check(hits.is_empty(), "對手砸飛玩家：撞到他的同伴不扣血")
	GameEvents.crash_hit.disconnect(on_crash)

	_take_down(foes[0], own)
	_take_down(foes[1], own)
	_check(gm.match_manager.is_running(), "對手還有一個：還在打")
	_take_down(foes[2], own)
	_check(not gm.match_manager.is_running() and gm.match_manager.winner == own, "對手那一隊都倒了：玩家贏")

	gm = await _open_match(_rules(4, true))
	gm.match_manager.player = null
	_take_down(gm.player, gm.characters[1])
	_check(not gm.match_manager.is_running() and gm.match_manager.winner in gm.characters.slice(1), "只剩一隊（三個人都還站著）就結束")

	# 炸彈沒有主人，誰都炸；有主人的爆炸只炸對手，除非開了誰都炸。
	gm = await _open_match(_rules(4, true))
	foes = gm.characters.slice(1)
	_place(gm.player, Vector3(0, 0, 1))
	_place(foes[0], Vector3(0, 0, -1))
	_place(foes[1], Vector3(1, 0, 0))
	_place(foes[2], Vector3(6, 0, 0))
	_check(DamageSystem.blast(get_tree(), Vector3.ZERO, 2.8, 5, 3.0, foes[0]) == ([gm.player] as Array[SlimeCharacter]), "爆炸：有主人的只炸對手")
	_settle(gm.characters)
	_place(gm.player, Vector3(0, 0, 1))
	_check(DamageSystem.blast(get_tree(), Vector3.ZERO, 2.8, 5, 3.0, foes[0], true).size() == 3, "爆炸：開了誰都炸，連自己也炸")


func _test_duel() -> void:
	var gm := await _open_match(_rules(2))
	_check(gm.characters.size() == 2 and gm.player.flat_distance_to(gm.characters[1].global_position) > 8.0, "一對一開得了場，站在兩邊")
	_ai_of(gm.characters[1]).process_mode = Node.PROCESS_MODE_INHERIT
	await get_tree().create_timer(1.0).timeout
	_check(_ai_of(gm.characters[1])._target == gm.player, "一對一：電腦會找玩家打")
	_take_down(gm.characters[1], gm.player)
	_check(gm.match_manager.winner == gm.player, "一對一：打倒他就贏")
	await _until(func() -> bool: return gm.hud._result.visible)
	_check(gm.hud._result.visible, "一對一：不是「打進羅馬」就照舊跳結算")


func _test_no_team() -> void:
	var gm := await _open_match(_rules(4))
	var all := gm.characters
	_check(all.all(func(a: SlimeCharacter) -> bool: return a.team == 0 and a.foe_kind == &"" and a.kind == null and all.all(func(b: SlimeCharacter) -> bool: return a.is_foe(b) == (a != b))), "沒隊伍：誰都打誰，也沒有種類")
	_check(gm.run == null and gm.run_match == null and gm.crowd == null and gm.hazards.is_empty() and gm.book_spawner.is_processing() and gm.item_spawner.is_processing() and gm.finisher_director.is_processing() and gm.hud.item_button.visible == Cfg.data.items_enabled(), "沒隊伍：問號箱、技能書、必殺球照舊，沒有新東西")
	_place(all[1], Vector3(0, 0, 0))
	_place(all[2], Vector3(1, 0, 0))
	_place(all[3], Vector3(-6, 0, 0))
	_place(all[0], Vector3(0, 0, 6))
	_check(DamageSystem.circle_attack(all[1], Vector3.ZERO, 3.0, 50).victims == ([all[2]] as Array[SlimeCharacter]) and all[2].health.hp == all[2].health.max_hp - 50, "沒隊伍：電腦互相打得到，傷害沒變")
	_take_down(all[2], all[1])
	_take_down(all[3], all[1])
	_check(gm.match_manager.is_running(), "沒隊伍：還有兩個人就繼續打")
	_take_down(all[1], all[0])
	_check(gm.match_manager.winner == all[0], "沒隊伍：剩一個人才結束")


## 換成會記帳的牌。
func _spy_on(character: SlimeCharacter) -> SpyPerks:
	character.perks.free()
	var spy := SpyPerks.new()
	character.add_child(spy)
	character.perks = spy
	return spy


func _test_perk_hooks() -> void:
	var gm := await _open_match(_rules(4))
	var own := gm.player
	var foes := gm.characters.slice(1)
	for character in gm.characters:
		_check(character.perks != null and character.perks.owned.is_empty(), "%s：身上有一份空的牌" % character.display_name)
	var spy := _spy_on(own)
	spy.bonus = 7
	_place(own, Vector3(4, 0, 0))
	_place(foes[0], Vector3(5.5, 0, 0))
	_place(foes[1], Vector3(-6, 0, 0))
	_place(foes[2], Vector3(0, 0, 6))
	var before: int = foes[0].health.hp
	own.slash.release_toward(Vector3(0.6, 0, 0))
	await _until(func() -> bool: return spy.calls.has("landed"))
	_check(spy.calls.get("hit") == 1 and foes[0].health.hp == before - own.stats.slash_damage - 7, "modify_hit：跳斬扣血照牌改過的")
	await _until(func() -> bool: return foes[0].state == SlimeCharacter.State.FREE)
	_check(spy.calls.get("wall") == 1 and foes[0].knockback.wall_hits >= 1, "on_wall_bounce：撞牆通知出手的人，一次擊飛算一次")

	# 飛到一半在牆上被打倒：不能又站起來。
	spy.bounce_kill = true
	_place(foes[0], Vector3(5.5, 0, 0))
	foes[0].receive_hit(own, 1, Vector3.RIGHT)
	await _until(func() -> bool: return not foes[0].is_alive())
	await get_tree().create_timer(0.8).timeout
	_check(not foes[0].is_alive() and spy.calls.get("kill") == 1, "on_kill：在牆上被打倒，就是倒下了")
	spy.bounce_kill = false

	_place(foes[1], Vector3(-3, 0, 0))
	_place(foes[2], Vector3(-1, 0, 0))
	foes[1].receive_hit(own, 1, Vector3.RIGHT)
	await _until(func() -> bool: return foes[1].state == SlimeCharacter.State.FREE)
	_check(spy.calls.get("crash", 0) >= 1, "on_crash：砸飛的人撞到人，通知出手的人")

	var empty := own.stats.slash_charges * own.stats.slash_charge_time
	own.slash.cooldown_left = empty
	_check(not own.slash.is_ready(), "跳斬用完要等")
	own.slash.grant_free(3)
	var jumps := 0
	for i in 4:
		own.slash.cooldown_left = empty
		if not own.slash.release_toward(Vector3(0.3, 0, 0)):
			break
		jumps += 1
		await _until(func() -> bool: return own.state == SlimeCharacter.State.FREE)
	_check(jumps == 3 and own.slash.free_left == 0 and own.slash.cooldown_left <= empty, "戰鼓用的：剛好三下不用等，格子沒動")


func _test_hazards() -> void:
	var rules := _rules(4)
	rules.hazards.assign([&"pit", &"spikes"])
	rules.crowd_drops = true
	var gm := await _open_match(rules)
	_check(gm.hazards.map(func(hazard: Hazard) -> StringName: return hazard.id) == [&"pit", &"spikes"] and gm.hazards.all(func(hazard: Hazard) -> bool: return hazard._gm == gm), "機關照 rules.hazards 建好、接好")
	var spy := SpyHazard.new()
	spy.add_to_group(Hazard.GROUP)
	gm.add_child(spy)
	gm.safe_zone.plan_rounds()
	var last := gm.safe_zone.round_center(gm.safe_zone.round_count() - 1)
	_check(not spy.is_deadly_at(last, 0.0), "縮到最後的圈心不在洞裡")
	var clear := true
	for i in 300:
		clear = clear and not spy.is_deadly_at(gm.safe_zone.random_point_inside(1.0), 0.0) and not spy.is_deadly_at(gm.crowd.pick_point(), 0.0)
	_check(clear, "安全區取點、觀眾丟東西的落點都避開洞")
	_check(not spy.is_deadly_at(Hazard.safe_point(get_tree(), Vector3(0.1, 0, 0), 0.7), 0.6), "落點在洞裡會挪到洞邊")

	# 電腦在洞兩邊打架，走路與跳斬都不進洞。
	# 玩家也補多一點血：被打倒這場就結束，後面的都測不到。
	gm.player.health.max_hp = 100000
	gm.player.health.reset()
	for character in gm.characters.slice(1):
		character.health.max_hp = 100000
		character.health.reset()
		_ai_of(character).process_mode = Node.PROCESS_MODE_INHERIT
	_place(gm.player, Vector3(7, 0, 0))
	# 這 12 秒玩家站著不動：先讓電腦打不到他，不然被砸進洞這場就結束，後面的檢查會跟著失敗（2026-12-28 整套跑到過一次）。
	gm.player.invuln_left = 60.0
	var bad := [0, 0]
	var on_start := func(_who: SlimeCharacter, at: Vector3) -> void: bad[1] += int(spy.is_deadly_at(at, 0.0))
	GameEvents.slash_started.connect(on_start)
	var until := Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < until and gm.match_manager.is_running():
		await get_tree().process_frame
		for character in gm.characters.slice(1):
			if character.state == SlimeCharacter.State.FREE and character.knockback.flight == 0:
				bad[0] += int(spy.is_deadly_at(character.global_position, 0.0))
	GameEvents.slash_started.disconnect(on_start)
	gm.player.invuln_left = 0.0
	_check(bad == [0, 0], "電腦走路與跳斬落點都沒進洞 %s" % [bad])

	for character in gm.characters:
		_ai_off(character)
	_settle(gm.characters)
	var foe := gm.characters[1]
	for i in range(2, 4):
		_place(gm.characters[i], Vector3(0, 0, 3.0 * (i * 2 - 5)))
	_place(gm.player, Vector3(-7, 0, 0))
	_place(foe, Vector3(6.5, 0, 0))
	spy.walls = 0
	foe.receive_hit(gm.player, 1, Vector3.RIGHT)
	await _until(func() -> bool: return foe.state == SlimeCharacter.State.FREE)
	_check(spy.walls >= 1 and spy.walls == foe.knockback.wall_hits, "被砸飛撞牆：機關收到通知（%d 次）" % spy.walls)
	spy.walls = 0
	_place(foe, Vector3(6.5, 0, 0))
	foe.push_away(Vector3.RIGHT, 5.0)
	await _until(func() -> bool: return foe.state == SlimeCharacter.State.FREE)
	_check(spy.walls == 1, "被推去撞牆：也通知，一次（%d）" % spy.walls)
	spy.walls = 0
	_place(foe, Vector3(7, 0, 0))
	foe.move_input = Vector2.RIGHT
	await get_tree().create_timer(0.4).timeout
	foe.move_input = Vector2.ZERO
	_check(spy.walls == 0, "走路貼牆不算")
	foe.receive_hit(gm.player, 1, Vector3.FORWARD)
	foe.die_in_hazard()
	_check(not foe.is_alive() and gm.player.takedowns == 1, "飛到一半掉進機關：算砸他的人打倒的")
	# 前面打倒人、砸上牆已經加過歡呼了，先歸零。
	gm.crowd.cheer = 0.0
	gm.crowd._pending.clear()
	gm.crowd.add_cheer(0.6)
	_check(is_equal_approx(gm.crowd.cheer, 0.6), "歡呼會累積")
	gm.crowd.add_cheer(0.6)
	_check(gm.crowd.cheer == 0.0 and get_tree().get_nodes_in_group(CrowdDrop.GROUP).is_empty(), "歡呼滿了歸零，東西還沒掉")
	await _until(func() -> bool: return not get_tree().get_nodes_in_group(CrowdDrop.GROUP).is_empty(), 4.0)
	_check(get_tree().get_nodes_in_group(CrowdDrop.GROUP).size() == 1, "過一下丟下一樣東西")


func _test_kinds() -> void:
	var rules := _rules(5)
	rules.enemy_kinds.assign([&"recruit", &"shield", &"bomber", &"bull"])
	var gm := await _open_match(rules)
	var foes := gm.characters.slice(1)
	_check(foes.map(func(foe: SlimeCharacter) -> StringName: return foe.kind.id) == [&"recruit", &"shield", &"bomber", &"bull"], "每一種都站得上場")
	_check(foes[0].foe_kind == &"" and foes[3].foe_kind == &"", "新兵、瘋牛不設 foe_kind，照原本的樣子")
	_check(foes[0].visual._new_look == (&"recruit" if FoeLook.has_new(&"recruit") else &"") and foes[0].solid_radius() == Cfg.data.body_radius and foes[0].body_color != foes[1].body_color, "新兵：有新造型就用新的，碰撞大小不變、顏色照隊伍")
	_check(foes.map(func(foe: SlimeCharacter) -> int: return foe.health.hp) == [Cfg.data.one_life_max_hp, 90, 55, 420], "血量照資料表 %s" % [foes.map(func(foe: SlimeCharacter) -> int: return foe.health.hp)])


	rules = _rules(6)
	rules.enemy_kinds.assign(FoeLook.KINDS.keys())
	gm = await _open_match(rules)
	for foe in gm.characters.slice(1):
		var look: StringName = foe.foe_kind
		var own_size := is_equal_approx(foe.solid_radius(), Cfg.data.body_radius * FoeLook.body_scale(look)) and is_equal_approx(((foe.get_child(foe.get_children().find_custom(func(child: Node) -> bool: return child is CollisionShape3D)) as CollisionShape3D).shape as SphereShape3D).radius, foe.solid_radius())
		_check(look == foe.kind.id and foe.display_name == FoeLook.display_name(look) and foe.body_color == FoeLook.color(look) and own_size and is_equal_approx(foe.visual._model.scale.x * foe.body_scale(), float((FoeLook.NEW_LOOKS if FoeLook.has_new(look) else FoeLook.KINDS)[look]["size"])), "%s：名字、顏色、碰撞大小、模型大小都對" % foe.display_name)
		# 體型大的被打到的範圍跟著大：剛好擦到與差一點沒擦到。
		var reach: float = 1.8 + Cfg.data.slash_hit_leniency + foe.extra_radius()
		_place(gm.player, Vector3(0, 0, -7))
		for other in gm.characters.slice(1):
			_place(other, Vector3(-7, 0, 0))
		_place(foe, Vector3(reach + 0.05, 0, 0))
		# 盾兵正面打不動：一律從背後打。
		foe.facing = Vector3.RIGHT
		var missed := DamageSystem.circle_attack(gm.player, Vector3.ZERO, 1.8, 1).victims.is_empty()
		_place(foe, Vector3(reach - 0.05, 0, 0))
		_check(missed and DamageSystem.circle_attack(gm.player, Vector3.ZERO, 1.8, 1).victims == ([foe] as Array[SlimeCharacter]), "%s：被打到的範圍跟著體型" % foe.display_name)
	for foe in gm.characters.slice(1):
		_ai_of(foe).process_mode = Node.PROCESS_MODE_INHERIT
	await get_tree().create_timer(4.0).timeout
	_check(gm.characters.all(func(character: SlimeCharacter) -> bool: return ArenaBounds.contains(character.global_position, character.solid_radius() - 0.05)), "五種一起打 4 秒，都還在場內")


# ---------- 工具 ----------

func _place(character: SlimeCharacter, at: Vector3) -> void:
	character.global_position = at
	character.velocity = Vector3.ZERO


## 飛到一半、暈著的都收掉，血補滿。
func _settle(characters: Array[SlimeCharacter]) -> void:
	for character in characters:
		character.stand_at(character.global_position, Vector3.ZERO)
		character.health.reset()


func _take_down(victim: SlimeCharacter, by: SlimeCharacter) -> void:
	victim.invuln_left = 0.0
	victim.receive_hit(by, victim.health.max_hp, Vector3.RIGHT)
	# 手上有「擋下致命一擊」的人第一下不算，再補一下。
	if victim.is_alive():
		victim.receive_hit(by, victim.health.max_hp, Vector3.RIGHT)


func _win(gm: GameManager) -> RunScreen:
	for foe in gm.characters.slice(1):
		if foe.is_alive():
			_take_down(foe, gm.player)
	# 打贏頭目站先放場上慶祝，按「繼續」才回路線圖那邊。
	if GameHUD.celebrates(gm, gm.player):
		var result: GameResult = gm.hud._result
		await _until(func() -> bool: return result.visible and result.again_button.visible)
		result.again_button.pressed.emit()
	return await _screen()


func _ai_of(character: SlimeCharacter) -> AIController:
	for child in character.get_children():
		if child is AIController:
			return child
	return null


func _ai_off(character: SlimeCharacter) -> void:
	var ai := _ai_of(character)
	if ai != null:
		ai.process_mode = Node.PROCESS_MODE_DISABLED
		character.move_input = Vector2.ZERO


func _screen() -> RunScreen:
	await _until(func() -> bool: return get_tree().current_scene is RunScreen and get_tree().current_scene.is_node_ready())
	await get_tree().process_frame
	return get_tree().current_scene as RunScreen


func _match() -> GameManager:
	await _until(func() -> bool: return get_tree().current_scene is GameManager and get_tree().current_scene.is_node_ready())
	var gm := get_tree().current_scene as GameManager
	for character in gm.characters:
		_ai_off(character)
	gm.safe_zone.lethal = false
	await get_tree().process_frame
	return gm


func _open(path: String) -> void:
	var old_id := get_tree().current_scene.get_instance_id() if get_tree().current_scene != null else 0
	get_tree().change_scene_to_file(path)
	await _until(func() -> bool:
		var scene := get_tree().current_scene
		return scene != null and scene.get_instance_id() != old_id and scene.is_node_ready()
	)


## 路線圖：點一站，再按「進場」。
func _go(screen: RunScreen, id: StringName, what: String) -> void:
	var map := screen.page as RunMap
	await _press(map.buttons[id], what)
	_check(screen.page == map and map.selected == id, "%s：點了先看說明，還沒進場" % what)
	await _press(map.enter_button, "%s的「進場」" % what)


## 選牌：先點別張、再換成要的那張，按「拿走」才算。
func _take(screen: RunScreen, id: StringName, what: String) -> void:
	var pick := screen.page as RunPick
	_check(pick.take_button.disabled, "還沒點牌，不能拿走")
	for other in pick.buttons:
		if other != id:
			await _press(pick.buttons[other], "別張牌")
			break
	await _press(pick.buttons[id], what)
	_check(screen.page == pick and pick.selected == id, "%s：點了只是放大" % what)
	await _press(pick.take_button, "%s的「拿走」" % what)


## 按之前先確認這顆按鈕真的看得到、在安全區裡、夠高。
func _press(button: TouchButton, what: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var box := button.get_global_rect()
	if not button.is_visible_in_tree() or not SafeArea.rect().grow(0.5).encloses(box) or box.size.y < 54.2:
		_check(false, "按不到%s：%s（看得到 %s）" % [what, box, button.is_visible_in_tree()])
	button.pressed.emit()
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


func _broken_files() -> Array:
	return Array(DirAccess.get_files_at("user://")).filter(func(file: String) -> bool:
		return file.begins_with(RunProgress.TEST_PATH.get_file() + RunProgress.BROKEN_SUFFIX)
	)


## 只清測試用的檔。
func _clean() -> void:
	for file: String in _broken_files() + [RunProgress.TEST_PATH.get_file()]:
		if FileAccess.file_exists("user://" + file):
			DirAccess.remove_absolute("user://" + file)


func _check(ok: bool, what: String) -> void:
	if ok:
		_passes += 1
		print("[runtest] PASS %s" % what)
	else:
		_failures.append(what)
		print("[runtest] FAIL: %s" % what)
