extends Node
## 「打進羅馬」第二段地基的測試（正常遊玩不會載入）：三大關共 18 站的資料與抽法、同一個種子重開抽到一樣、四個場地各進得去、
## 每一站用替身開得了場、舊版（第 1、2 版）存檔讀進來的處理、對戰中離開後重開這一趟結束、商人與怪事的進度、從第一大關第 1 站走到第三大關的頭目再結算。
## 用法：godot --headless --path . res://scenes/debug/RouteTest.tscn -- --autotest-run

const FLAG := "--autotest-run"
const RUN := "res://scenes/main/Run.tscn"
const MATCH := "res://scenes/main/Main.tscn"
const State := RunProgress.State
## 8 站版（第 2 版）走到一半的存檔：正在打第 5 站，帶著強化，打倒過兩個頭目、看過一段故事。
const OLD_SAVE_2 := "[run]\nversion=2\nrun_seed=5\nhp=80\nhelmets=6\ntakedowns=7\nhelmets_total=12\nruns=4\nwon=false\nbet=false\nnext_drum=true\nnext_helper=false\nstate=1\nstation=\"log\"\nboon=\"boon_chain\"\nfinal_boss=\"spear\"\npath=[\"sand\", \"pit\", \"rest\", \"boss\"]\nperks=[\"wall_hurt\", \"crash_far\"]\noffer=[]\nbosses_beaten=[\"bull\", \"wall\"]\nstories=[\"sold\"]\nbought=[]\nshop_cards=[]\n"
const OLD_SAVE := "[run]\nversion=1\nrun_seed=5\nhp=80\nhelmets=2\ntakedowns=2\nhelmets_total=9\nruns=3\nwon=false\nstate=1\nstation=\"spikes\"\npath=[\"sand\"]\nperks=[\"wall_hurt\"]\noffer=[]\n"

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
	_test_route()
	_test_reopen()
	_test_old_save()
	_test_left_mid_fight()
	_test_shop()
	_test_events()
	_test_offers()
	await _test_left_in_match()
	await _test_every_station()
	await _test_event_page()
	await _test_walk()
	for path in _real_files:
		_check(_bytes(path) == _real_files[path], "真的存檔沒動到：%s" % path)
	_clean()
	print("[routetest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures.size()])
	for failure in _failures:
		print("[routetest] 失敗：%s" % failure)
	get_tree().quit(1 if not _failures.is_empty() else 0)


# ---------- 資料表 ----------

func _test_table() -> void:
	_check(RunData.ACTS == 3 and RunData.STEPS_PER_ACT == 6 and RunData.STEPS == 18 and RunData.ACT_NAMES.size() == RunData.ACTS and RunData.ACT_TUNING.size() == RunData.ACTS, "一趟三大關、每大關 6 步，共 18 站")
	_check(range(1, RunData.STEPS + 1).map(func(order: int) -> float: return RunData.venue_at(order)["diameter"]) == [16.0, 16.0, 16.0, 20.0, 20.0, 20.0, 20.0, 20.0, 20.0, 24.0, 24.0, 24.0, 24.0, 24.0, 24.0, 28.0, 28.0, 28.0], "場地：第一大關沙坑與木造、第二大關木造與石造、第三大關石造與羅馬")
	var ids: Array[StringName] = []
	var good := true
	for entry in RunData.STATIONS:
		good = good and not entry["id"] in ids and not RunData.venue(entry["venue"]).is_empty() and entry["lane"] in [0, 1]
		good = good and entry["act"] >= 0 and entry["act"] < RunData.ACTS and entry["step"] >= 1 and entry["step"] <= RunData.STEPS_PER_ACT
		good = good and RunData.act_at(RunData.order_of(entry)) == entry["act"] and RunData.step_at(RunData.order_of(entry)) == entry["step"]
		good = good and RunData.variants_of(entry).all(func(other: Dictionary) -> bool: return other["venue"] == entry["venue"] and other["kind"] == entry["kind"])
		# 每一大關只有最後一步是頭目。
		good = good and (entry["kind"] == RunData.StationKind.BOSS) == (entry["step"] == RunData.STEPS_PER_ACT)
		ids.append(entry["id"])
		if not RunData.is_fight(entry):
			continue
		good = good and entry["kinds"].size() == entry["fighters"] - 1 and entry["elites"].size() <= entry["kinds"].size()
		good = good and AIProfile.station_tier(entry) == entry["act"]
		for id: StringName in entry["kinds"]:
			good = good and not RunData.kind(id).is_empty() and (not EnemyKind.BEHAVIORS.has(id) or load(EnemyKind.BEHAVIORS[id]) != null)
		for id: StringName in entry["hazards"]:
			good = good and not RunData.hazard(id).is_empty() and Hazard.SCRIPTS.has(id) and load(Hazard.SCRIPTS[id]) != null
		for i in entry["elites"].size():
			good = good and not EliteData.entry(entry["elites"][i]).is_empty() and String(entry["kinds"][i]) == entry["elites"][i]
	_check(good, "每一站：名字不重複、場地認得、同一格的幾筆同一種、只有每一大關最後一步是頭目；對手、規則、帶隊的人都認得，電腦強度照大關")
	var kinds := RunData.STATIONS.map(func(entry: Dictionary) -> RunData.StationKind: return entry["kind"])
	_check(RunData.StationKind.values().all(func(kind: RunData.StationKind) -> bool: return kind in kinds), "五種站（一般、休息、頭目、商人、怪事）都有")
	for act in RunData.ACTS:
		var mine := RunData.STATIONS.filter(func(e: Dictionary) -> bool: return e["act"] == act)
		var forks := range(1, RunData.STEPS_PER_ACT).filter(func(step: int) -> bool: return not RunData.variants(act, step, 1).is_empty())
		var breaks := mine.filter(func(e: Dictionary) -> bool: return e["kind"] in [RunData.StationKind.REST, RunData.StationKind.SHOP])
		var events := mine.filter(func(e: Dictionary) -> bool: return e["kind"] == RunData.StationKind.EVENT)
		var bosses := RunData.variants(act, RunData.STEPS_PER_ACT, 0).map(func(e: Dictionary) -> StringName: return e["kinds"][0])
		_check(forks.size() >= 2 and not breaks.is_empty() and events.size() == 1 and bosses == RunData.ACT_BOSSES[act], "%s：至少兩步有岔路（%s）、有休息或商人、有一次怪事、頭目是 %s" % [RunData.ACT_NAMES[act], forks, bosses])
	# 一趟打贏最多拿幾張牌（不算商人與怪事）。
	var most := 0
	for order in range(1, RunData.STEPS + 1):
		most += int(RunData.draw_route(1)[order - 1].any(func(e: Dictionary) -> bool: return e["kind"] == RunData.StationKind.FIGHT and not e.get("no_card", false)))
	_check(most <= 12, "一趟打贏最多拿 %d 張牌，不超過 12 張" % most)
	var first := RunData.STATIONS.slice(0, 5)
	_check(first.map(func(e: Dictionary) -> StringName: return e["id"]) == [&"sand", &"spikes", &"pit", &"hard", &"rest"] and first.map(func(e: Dictionary) -> int: return e.get("opponent_hp", 0)) == [100, 110, 110, 110, 0] and first.map(func(e: Dictionary) -> float: return e.get("zone_pace", 0.0)) == [0.4, 0.3, 0.3, 0.3, 0.0] and RunData.station(&"sand")["foe_damage"] == 0.7 and RunData.kind(&"bull")["hp"] == 420, "第一大關前三步的數字沒動")
	_check(RunData.BOONS.map(func(e: Dictionary) -> SkillBook.Type: return e["book"]) == Array(SkillBook.all_types()), "強化就是五本技能書")
	_check(RunData.PERKS.size() == 20 and RunData.open_perks([]).size() == 20 and RunData.PERKS.filter(func(e: Dictionary) -> bool: return e["name"] == "待定").size() == 0, "牌 20 張都做好了，抽得到，沒有待定")
	_check([&"bull", &"wall", &"spear", &"champion"].all(RunData.is_boss_kind) and not RunData.is_boss_kind(&"triple") and not RunData.is_boss_kind(&"recruit"), "頭目是瘋牛、鐵牆、獵人、冠軍；帶隊的人不算")
	_check(RunData.STORIES.all(func(e: Dictionary) -> bool: return (e["before"] as Array).is_empty() or ((e["before"] as Array).size() == 2 and e["before"][0] < RunData.ACTS and e["before"][1] >= 1 and e["before"][1] <= RunData.STEPS_PER_ACT)), "故事放在哪一大關哪一步之前都寫得對")


func _test_route() -> void:
	var seen: Dictionary[StringName, bool] = {}
	var same := true
	var shaped := true
	var fresh := true
	for run_seed in range(1, 201):
		var route := RunData.draw_route(run_seed)
		same = same and route == RunData.draw_route(run_seed)
		shaped = shaped and route.size() == RunData.STEPS and route.map(func(open: Array) -> int: return open.size()) == [1, 2, 2, 2, 1, 1, 1, 2, 2, 2, 2, 1, 1, 2, 2, 2, 2, 1]
		for at in route.size():
			for lane in route[at].size():
				var entry: Dictionary = route[at][lane]
				shaped = shaped and RunData.order_of(entry) == at + 1 and entry["lane"] == lane
				seen[entry["id"]] = true
		# 第一大關的頭目後抽三個；拿了其中一個，第二大關的頭目後那三個裡不會有它。
		var first := RunData.draw_boons(run_seed, 0)
		var owned: Array[StringName] = [first[run_seed % 3]]
		var second := RunData.draw_boons(run_seed, 1, owned)
		same = same and first == RunData.draw_boons(run_seed, 0) and second == RunData.draw_boons(run_seed, 1, owned)
		shaped = shaped and first.size() == 3 and second.size() == 3
		fresh = fresh and not owned[0] in second
		for id in first + second:
			seen[id] = true
		# 怪事一大關一件，三大關不重複。
		var events := range(RunData.ACTS).map(func(act: int) -> StringName: return RunData.draw_event(run_seed, act))
		same = same and events == range(RunData.ACTS).map(func(act: int) -> StringName: return RunData.draw_event(run_seed, act))
		for id: StringName in events:
			fresh = fresh and events.count(id) == 1
			seen[id] = true
	_check(same, "同一個種子抽到的 18 站、強化、怪事都一樣（200 個種子）")
	_check(shaped, "每一趟都是 18 站、每站最多兩條路、強化每次三個")
	_check(fresh, "第二次選強化不會出現已經帶著的；三大關的怪事不重複")
	var ids := func(route: Array[Array]) -> Array: return route.slice(0, 11).map(func(open: Array) -> Array: return open.map(func(e: Dictionary) -> StringName: return e["id"]))
	_check(ids.call(RunData.draw_route(3)) == ids.call(RunData.draw_route(99)), "頭目以外的站每一趟都一樣")
	var missing := RunData.STATIONS.filter(func(e: Dictionary) -> bool: return not seen.has(e["id"])).map(func(e: Dictionary) -> StringName: return e["id"])
	missing += RunData.BOONS.filter(func(e: Dictionary) -> bool: return not seen.has(e["id"])).map(func(e: Dictionary) -> StringName: return e["id"])
	missing += RunData.EVENTS.filter(func(e: Dictionary) -> bool: return e["ready"] and not seen.has(e["id"])).map(func(e: Dictionary) -> StringName: return e["id"])
	_check(missing.is_empty(), "每一種站（第二大關兩個頭目都算）、強化、做好的怪事都抽得到 %s" % [missing])
	_check(not seen.has(&"follower"), "還沒做好的怪事不會抽到")
	var run := RunProgress.new()
	run.run_seed = 5
	_check(run.boss_station(0)["id"] == &"boss" and run.boss_station(1)["kinds"][0] in [&"wall", &"spear"] and run.boss_station(2)["id"] == &"boss_champion" and run.boss_station(2)["venue"] == &"rome", "三大關的頭目：瘋牛、鐵牆或獵人、冠軍（在羅馬）")


# ---------- 存檔 ----------

func _ids(run: RunProgress) -> Array:
	return run.route().map(func(open: Array) -> Array: return open.map(func(e: Dictionary) -> StringName: return e["id"]))


func _test_reopen() -> void:
	_clean()
	var run := RunProgress.load_saved()
	run.save()
	var again := RunProgress.load_saved()
	_check(again.run_seed == run.run_seed and _ids(again) == _ids(run) and again.event() == run.event() and again.notice.is_empty(), "關掉重開：種子、18 站、怪事都一樣")
	# 不是對戰的畫面關掉：回來還在同一個地方。
	_walk_to(run, 4, [&"pit", &"rest"])
	_check(run.enter(&"shop") == false and run.enter(&"event") and run.state == State.EVENT and RunProgress.load_saved().state == State.EVENT and RunProgress.load_saved().station == &"event", "怪事看到一半關掉：回來還在怪事")
	run.choose_event(1)
	if run.state == State.PICK:
		run.pick(run.offer[0])
	_check(run.state == State.MAP and run.step() == 5 and run.act() == 0 and run.step_in_act() == 5, "怪事完：往第一大關第 5 步")
	_walk_to_boon(run)
	_check(run.state == State.BOON and run.path.size() == RunData.STEPS_PER_ACT, "打贏第一大關的頭目：走到選強化")
	again = RunProgress.load_saved()
	_check(again.state == State.BOON and again.boon_offer() == run.boon_offer() and again.path == run.path and not again.left_mid_fight, "選強化時關掉：回來還在選，同一組")
	run.pick_boon(run.boon_offer()[2])
	_check(run.state == State.MAP and run.act() == 1 and run.step_in_act() == 1 and RunProgress.load_saved().step() == 7, "選完強化：進第二大關第 1 步，關掉重開還在這")
	run.helmets_total = 30
	_walk_to(run, 9)
	_check(run.state == State.MAP and run.step() == 9 and run.enter(&"shop") and run.state == State.SHOP, "走到第二大關的商人")
	run.buy(&"chicken")
	again = RunProgress.load_saved()
	_check(again.state == State.SHOP and again.shop_cards == run.shop_cards and again.bought == ([&"chicken"] as Array[StringName]) and again.helmets_total == run.helmets_total and again.boons == run.boons and again.boons.size() == 1, "逛商人時關掉：回來還在商人，同樣的貨、買過的也記得")
	run.leave_shop()
	_check(RunProgress.load_saved().state == State.MAP and RunProgress.load_saved().step() == 10 and RunProgress.load_saved().notice.is_empty(), "路線圖關掉：回來還在第二大關第 4 步")
	# 一路走到第三大關，每走一步都關掉重開一次：站、牌、強化、血都接得上。
	var kept := true
	while run.state != State.RESULT:
		_advance(run)
		if run.state == State.FIGHT:
			continue
		again = RunProgress.load_saved()
		kept = kept and again.notice.is_empty() and again.state == run.state and again.path == run.path and again.perks == run.perks and again.boons == run.boons and again.hp == run.hp and again.offer == run.offer
	_check(kept and run.won and run.path.size() == RunData.STEPS and run.boons.size() == 2 and run.boons[0] != run.boons[1], "從第二大關走到通關，每一步關掉重開都接得上；帶著兩個不一樣的強化")


## 照進度的規則做一步：在路線圖上就進一站（want 裡有的優先，沒有就走上面那條），打就打贏，要選就選第一個。
func _advance(run: RunProgress, want: Array[StringName] = []) -> void:
	match run.state:
		State.MAP:
			var open := run.lineup(run.step())
			var picked: Dictionary = open[0]
			for entry in open:
				if entry["id"] in want:
					picked = entry
			run.enter(picked["id"])
		State.FIGHT:
			run.finish_fight(true, 100, 1, 1)
		State.PICK:
			run.pick(run.offer[0])
		State.BOON:
			run.pick_boon(run.boon_offer()[0])
		State.SHOP:
			run.leave_shop()
		State.EVENT:
			run.choose_event(1)


## 一路走到整趟第 order 站前面，停在路線圖上。
func _walk_to(run: RunProgress, order: int, want: Array[StringName] = []) -> void:
	while run.state != State.RESULT and (run.state != State.MAP or run.step() < order):
		_advance(run, want)


## 一路走到下一次選強化（打贏頭目），停在選強化。
func _walk_to_boon(run: RunProgress, want: Array[StringName] = [&"pit", &"rest"]) -> void:
	while run.state != State.BOON and run.state != State.RESULT:
		_advance(run, want)


func _test_old_save() -> void:
	_clean()
	_write(OLD_SAVE)
	var run := RunProgress.load_saved()
	_check(run.notice.is_empty() and _broken_files().is_empty(), "第 1 版存檔：不算壞檔")
	_check(run.state == State.MAP and run.path.is_empty() and run.perks.is_empty() and run.hp == run.max_hp() and run.helmets == 0 and not run.left_mid_fight, "第 1 版存檔：走到一半的那一趟作廢，從第 1 站開始")
	_check(run.helmets_total == 9 and run.runs == 3, "第 1 版存檔：累計的頭盔與走過幾趟留著")
	var again := RunProgress.load_saved()
	_check(again.run_seed == run.run_seed and again.helmets_total == 9 and again.runs == 3 and again.notice.is_empty(), "第 1 版存檔：讀進來就存成新版，再開一次一樣")
	_clean()
	_write(OLD_SAVE.replace("helmets_total=9", "helmets_total=\"a\""))
	run = RunProgress.load_saved()
	_check(run.notice == RunProgress.NOTICE_BROKEN and run.helmets_total == 0 and _broken_files().size() == 1, "舊版存檔連頭盔都不對：當壞檔，從頭開始、原本那份留著")
	# 8 站版（第 2 版）：正在打的那一趟對不上三大關，當作沒有進行中的一趟；跨趟的都留著。
	_clean()
	_write(OLD_SAVE_2)
	run = RunProgress.load_saved()
	_check(run.notice.is_empty() and _broken_files().is_empty(), "第 2 版存檔：不算壞檔")
	_check(run.state == State.MAP and run.path.is_empty() and run.perks.is_empty() and run.boons.is_empty() and run.hp == run.max_hp() and run.helmets == 0 and run.takedowns == 0 and not run.next_drum, "第 2 版存檔：8 站版走到一半的那一趟作廢，從第一大關第 1 站開始")
	_check(not run.left_mid_fight and run.runs == 4, "第 2 版存檔：就算存的是對戰中，也不算放棄一趟（走過幾趟沒有多算）")
	_check(run.helmets_total == 12 and run.bosses_beaten == ([&"bull", &"wall"] as Array[StringName]) and run.stories == ([&"sold"] as Array[StringName]), "第 2 版存檔：頭盔、打倒過的頭目、看過的故事留著")
	_check(FileAccess.get_file_as_string(RunProgress.TEST_PATH).contains("version=%d" % RunProgress.VERSION) and RunProgress.VERSION == 3, "第 2 版存檔：讀進來就存成第 3 版")
	again = RunProgress.load_saved()
	_check(again.run_seed == run.run_seed and again.helmets_total == 12 and again.bosses_beaten == run.bosses_beaten and again.stories == run.stories and again.notice.is_empty(), "第 2 版存檔：再開一次一樣")
	_check(again.enter(&"sand") and again.state == State.FIGHT, "第 2 版存檔讀進來之後照常開打")
	_clean()
	_write(OLD_SAVE_2.replace("bosses_beaten=[\"bull\", \"wall\"]", "bosses_beaten=[\"bull\", \"dragon\", 7]").replace("path=[\"sand\", \"pit\", \"rest\", \"boss\"]", "path=5"))
	run = RunProgress.load_saved()
	_check(run.notice.is_empty() and run.helmets_total == 12 and run.bosses_beaten == ([&"bull"] as Array[StringName]) and _broken_files().is_empty(), "第 2 版存檔裡不認得的頭目、亂掉的那一趟：丟掉那幾項，其他照留，不當壞檔")
	_clean()
	_write(OLD_SAVE_2.replace("helmets_total=12", "helmets_total=-3"))
	_check(RunProgress.load_saved().notice == RunProgress.NOTICE_BROKEN and _broken_files().size() == 1, "第 2 版存檔連頭盔都不對：當壞檔")
	_clean()
	_write(OLD_SAVE.replace("version=1", "version=9"))
	_check(RunProgress.load_saved().notice == RunProgress.NOTICE_BROKEN, "不認得的版本：當壞檔")


func _test_left_mid_fight() -> void:
	_clean()
	var run := RunProgress.load_saved()
	run.enter(&"sand")
	run.finish_fight(true, 90, 2, 2)
	run.pick(run.offer[0])
	var total := run.helmets_total
	_check(run.enter(&"spikes") and run.state == State.FIGHT, "進場：存檔記下正在對戰")
	var again := RunProgress.load_saved()
	_check(again.state == State.RESULT and not again.won and again.left_mid_fight and again.runs == 1 and again.station == &"" and again.choices().is_empty(), "對戰中離開再開：這一趟結束，照倒下記")
	_check(again.helmets_total == total and again.path == ([&"sand"] as Array[StringName]) and again.notice.is_empty() and _broken_files().is_empty(), "對戰中離開：之前拿到的頭盔留著、倒在第 2 站、不算壞檔")
	var third := RunProgress.load_saved()
	_check(third.state == State.RESULT and third.runs == 1 and not third.left_mid_fight, "再開一次：還是結算，不會多算一趟")
	_check(not third.enter(&"spikes") and not third.enter(&"sand"), "結束的那一趟哪一站都進不去")
	third.start_again()
	_check(third.state == State.MAP and third.step() == 1 and third.hp == third.max_hp() and third.helmets_total == total, "再來一趟：照常從頭開始")


# ---------- 商人、怪事、牌 ----------

func _test_shop() -> void:
	_clean()
	var run := RunProgress.load_saved()
	_walk_to(run, 9, [&"pit", &"rest", &"event"])
	run.next_drum = false
	run.hp = 50
	run.helmets_total = 6
	var cards := run.perks.size()
	_check(run.shop_goods().is_empty() and not run.buy(&"drum") and not run.leave_shop(), "不在商人站：沒東西、不能買")
	run.enter(&"shop")
	var goods := run.shop_goods()
	_check(goods.map(func(g: Dictionary) -> StringName: return g["id"]) == [&"card_common", &"card_rare", &"chicken", &"drum"] and goods.all(func(g: Dictionary) -> bool: return not g["sold"]), "商人擺四樣")
	_check(run.shop_cards.size() == 2 and run.shop_cards[0] != &"" and RunData.perk(run.shop_cards[0])["rarity"] == RunData.Rarity.COMMON and run.shop_cards[1] != &"" and RunData.perk(run.shop_cards[1])["rarity"] != RunData.Rarity.COMMON and not run.shop_cards.any(func(id: StringName) -> bool: return id in run.perks), "兩張牌：一張普通、一張稀有以上，都是還沒有的")
	_check(run.buy(&"chicken") and run.hp == 50 + roundi(run.max_hp() * 0.25) and run.helmets_total == 3 and not run.buy(&"chicken"), "雞腿：3 個頭盔，補 25% 血，只能買一次")
	_check(not run.buy(&"card_common") and run.perks.size() == cards, "頭盔不夠就買不了")
	_check(run.buy(&"drum") and run.next_drum and run.helmets_total == 1, "戰鼓：2 個頭盔，下一場用")
	run.helmets_total = 30
	var rare_price: int = run.shop_goods()[1]["price"]
	_check(rare_price == (12 if RunData.perk(run.shop_cards[1])["rarity"] == RunData.Rarity.LEGEND else 7), "稀有牌 7 個頭盔、傳說 12 個")
	_check(run.buy(&"card_common") and run.buy(&"card_rare") and run.perks.size() == cards + 2 and run.helmets_total == 30 - 4 - rare_price and run.shop_goods().all(func(g: Dictionary) -> bool: return g["sold"] and not g["can_buy"]), "兩張牌買了就到手上，四樣都賣完")
	_check(RunProgress.load_saved().notice.is_empty() and RunProgress.load_saved().perks == run.perks, "買完的存檔讀得回來")
	_check(run.leave_shop() and run.state == State.MAP and run.step() == 10 and run.bought.is_empty(), "離開商人：往第二大關第 4 步")
	run.enter(&"event2")
	run.choose_event(1)
	if run.state == State.PICK:
		run.pick(run.offer[0])
	run.next_drum = true
	run.enter(&"rest2")
	_check(run.step() == 12 and run.next_drum, "怪事、休息都不用打：戰鼓留到下一場要打的")
	var boss := run.boss_station(1)
	run.enter(boss["id"])
	run.finish_fight(true, 10, 3, 1)
	_check(run.state == State.BOON and run.hp == run.max_hp() and not run.next_drum and run.bosses_beaten == ([&"bull", boss["kinds"][0]] as Array[StringName]), "打贏第二大關的頭目：補滿血、選第二個強化，%s記成打倒過" % boss["name"])
	_check(run.boon_offer().size() == 3 and not run.boons[0] in run.boon_offer(), "第二次選強化：三個裡沒有已經帶著的")
	# 不給牌的站：打贏直接回路線圖，站上寫的頭盔照給。
	_clean()
	run = RunProgress.load_saved()
	_walk_to(run, 5)
	cards = run.perks.size()
	var total := run.helmets_total
	run.hp = 60
	run.enter(&"ring")
	run.finish_fight(true, 60, 1, 1)
	_check(run.state == State.MAP and run.step() == 6 and run.perks.size() == cards and run.offer.is_empty() and run.helmets_total == total + 1 + 3 and run.hp == 60 + roundi(run.max_hp() * 0.5), "頭目前一步（小擂台）：打贏不選牌，多拿 3 個頭盔、補一半血")
	_check(RunProgress.load_saved().notice.is_empty() and RunProgress.load_saved().step() == 6, "不給牌的站打完的存檔讀得回來")
	# 一路打到通關。
	while run.state != State.RESULT:
		_advance(run)
	_check(run.won and run.path.size() == RunData.STEPS and run.bosses_beaten.size() == 3 and run.bosses_beaten[-1] == &"champion", "打贏第三大關的冠軍：這一趟贏了，三個頭目都記成打倒過")
	var saved := RunProgress.load_saved()
	_check(saved.won and saved.notice.is_empty() and saved.pending_story() == &"free", "贏的結算存著；第一次贏該放最後一段故事")
	run.start_again()
	_check(run.state == State.MAP and run.step() == 1 and run.boons.is_empty() and run.perks.is_empty() and run.bosses_beaten.size() == 3, "再來一趟：從第一大關第 1 站開始，牌與強化清掉，打倒過的頭目留著")


## 找一個第一大關會抽到這件怪事的種子，走到怪事站（第一大關第 4 步）。
func _at_event(id: StringName) -> RunProgress:
	_clean()
	var run := RunProgress.load_saved()
	for run_seed in range(1, 400):
		if RunData.draw_event(run_seed, 0) == id:
			run.run_seed = run_seed
			break
	_walk_to(run, 4, [&"pit", &"rest"])
	run.enter(&"event")
	return run


func _test_events() -> void:
	var run := _at_event(&"veteran")
	var before := run.hp
	var cards := run.perks.size()
	_check(run.event()["id"] == &"veteran" and run.can_choose(0) and run.choose_event(0) and run.hp == before - 30 and run.state == State.PICK and run.offer.any(func(id: StringName) -> bool: return RunData.perk(id)["rarity"] != RunData.Rarity.COMMON), "老兵：扣 30 血，換一次保證稀有的三選一")
	_check(RunProgress.load_saved().state == State.PICK and RunProgress.load_saved().offer == run.offer, "老兵的三張存得住")
	_check(run.pick(run.offer[0]) and run.perks.size() == cards + 1 and run.step() == 5, "老兵：選完往下一步")
	run = _at_event(&"veteran")
	run.hp = 30
	_check(not run.can_choose(0) and not run.choose_event(0) and run.state == State.EVENT and run.choose_event(1) and run.state == State.MAP and run.hp == 30, "老兵：那一下會倒就不能挨；走了什麼都沒變")

	run = _at_event(&"gambler")
	var total := run.helmets_total
	_check(run.choose_event(0) and run.bet and run.state == State.MAP and RunProgress.load_saved().bet, "賭徒：下注，存得住")
	run.enter(&"ring")
	run.finish_fight(true, 100, 2, 2)
	_check(not run.bet and run.helmets_total == total + 2 + int(RunData.station(&"ring")["helmets"]) + 4, "賭徒：打倒 2 個，多拿 4 個頭盔")
	run = _at_event(&"gambler")
	run.choose_event(0)
	run.helmets_total = 1
	run.enter(&"ring")
	run.finish_fight(false, 0, 0, 1)
	_check(not run.bet and run.helmets_total == 0, "賭徒：沒做到扣 2 個，不夠就扣到 0")

	run = _at_event(&"gift")
	run.hp = 40
	_check(run.choose_event(0) and run.hp == 40 + roundi(run.max_hp() * 0.25) and not run.next_drum, "貴族的禮物：雞腿補 25% 血")
	run = _at_event(&"gift")
	_check(run.choose_event(1) and run.next_drum and RunProgress.load_saved().next_drum, "貴族的禮物：戰鼓下一場用")

	run = _at_event(&"trader")
	var given := run.perks[0]
	cards = run.perks.size()
	_check(not run.choose_event(0) and not run.choose_event(0, &"wall_nothing") and run.state == State.EVENT, "換牌的人：要說交出哪一張")
	_check(run.choose_event(0, given) and not given in run.perks and run.state == State.PICK and not given in run.offer and RunProgress.load_saved().notice.is_empty(), "換牌的人：交出一張，換三選一，不會抽回同一張")
	_check(run.pick(run.offer[0]) and run.perks.size() == cards, "換牌的人：換完張數一樣")
	_check(not run.choose_event(0) and not run.choose_event(1), "怪事選過就不能再選")
	# 第二、三大關的怪事是別件。
	_walk_to(run, 10)
	run.enter(&"event2")
	_check(run.state == State.EVENT and run.event()["id"] == RunData.draw_event(run.run_seed, 1) and run.event()["id"] != &"trader", "第二大關的怪事換一件（%s）" % run.event()["name"])


func _test_offers() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var owned: Array[StringName] = []
	var sizes: Array[int] = []
	for i in 24:
		var offer := RunData.draw_offer(rng, owned)
		sizes.append(offer.size())
		if not offer.is_empty():
			owned.append(offer[0])
	# 20 張裡「超大一跳」跟「多存一跳」「存四跳」只能拿一邊，所以拿得完的是 18 或 19 張。
	var last := sizes.find(0)
	_check(last == owned.size() and owned.size() in [18, 19] and sizes.slice(0, 14).all(func(size: int) -> bool: return size == 3) and sizes.slice(0, last).all(func(size: int) -> bool: return size >= 1) and RunData.open_perks(owned).is_empty(), "牌快抽完：有幾張給幾張，不會當掉 %s" % [sizes])
	_clean()
	var run := RunProgress.load_saved()
	for entry in RunData.open_perks([]):
		run.perks.append(entry["id"])
	run.enter(&"sand")
	run.finish_fight(true, 100, 1, 1)
	_check(run.state == State.MAP and run.offer.is_empty() and run.step() == 2, "牌都拿完了：打贏直接回路線圖")
	# 互相打架的牌：手上有一邊，另一邊抽不到。（新牌還沒做好，拿整張表直接看規則。）
	var store: Array[StringName] = [&"combo_store"]
	var giant: Array[StringName] = [&"risk_giant"]
	var with_store := RunData.PERKS.filter(func(e: Dictionary) -> bool: return (e.get("not_with", []) as Array).any(func(o: StringName) -> bool: return o in store))
	var with_giant := RunData.PERKS.filter(func(e: Dictionary) -> bool: return (e.get("not_with", []) as Array).any(func(o: StringName) -> bool: return o in giant))
	_check(with_store.map(func(e: Dictionary) -> StringName: return e["id"]) == [&"risk_giant"] and with_giant.map(func(e: Dictionary) -> StringName: return e["id"]) == [&"combo_store", &"combo_four"], "超大一跳跟多存一跳、存四跳互相不出現")


# ---------- 開場景的 ----------

## 對戰打到一半把遊戲關掉（存檔停在 FIGHT），再開：這一趟結束，回來看到結算。
func _test_left_in_match() -> void:
	_clean()
	RunProgress.forget()
	var run := RunProgress.current()
	run.enter(&"sand")
	await _open(MATCH)
	var gm := await _match()
	_take_down(gm.characters[1], gm.player)
	_check(gm.match_manager.is_running() and not gm.run_match.recorded and run.state == State.FIGHT, "對戰進行中")
	# 等於整個關掉再開：記憶體裡的進度丟掉，從檔案讀。
	RunProgress.forget()
	RunProgress.playing = false
	await _open(RUN)
	var screen := await _screen()
	run = RunProgress.current()
	_check(run.state == State.RESULT and not run.won and run.left_mid_fight and run.runs == 1, "對戰中關掉再開：這一趟照倒下記")
	_check(screen.page is RunResult, "回來看到的是結算，不能接著打")
	await _press((screen.page as RunResult).again_button, "「再來一趟」")
	_check(screen.page is RunMap and run.step() == 1 and (screen.page as RunMap).buttons.keys() == [&"sand"], "再來一趟：回第 1 站")


## 每一個要打的站都用現在的替身開一場：場地大小、人數、對手種類、規則都照資料表，沒有人出生在洞裡。
func _test_every_station() -> void:
	var radii: Dictionary[float, bool] = {}
	for entry in RunData.STATIONS:
		if not RunData.is_fight(entry):
			continue
		_clean()
		RunProgress.forget()
		var run := RunProgress.current()
		# 直接指定正在打這一站（不照路線走）。只在記憶體裡，不存。
		run.station = entry["id"]
		run.state = State.FIGHT
		RunProgress.playing = true
		MatchRules.next = RunData.match_rules(entry)
		await _open(MATCH)
		var gm := await _match()
		var foes := gm.characters.slice(1)
		var size: float = RunData.diameter_of(entry)
		radii[ArenaBounds.radius] = true
		var ok: bool = is_equal_approx(ArenaBounds.radius, size * 0.5) and ArenaBounds.is_round() == (size < 28.0) and gm.characters.size() == entry["fighters"]
		ok = ok and foes.map(func(foe: SlimeCharacter) -> StringName: return foe.kind.id) == entry["kinds"]
		ok = ok and gm.hazards.map(func(hazard: Hazard) -> StringName: return hazard.id) == entry["hazards"]
		# 圍攻還沒進場的人（身體藏著）收在場外，不看。
		ok = ok and gm.characters.all(func(c: SlimeCharacter) -> bool: return not c.visual.visible or (Hazard.deadly_at(get_tree(), c.global_position, 0.0) == null and ArenaBounds.contains(c.global_position)))
		ok = ok and gm.player.team == (GameManager.PLAYER_TEAM if entry["allied"] else 0)
		for i in entry["elites"].size():
			ok = ok and foes[i].elite_id == entry["elites"][i] and foes[i].signature != null
		_check(ok, "%s（%s第 %d 步）：%.0f 公尺、%d 個人、對手與規則照資料表" % [entry["name"], RunData.ACT_NAMES[entry["act"]], entry["step"], size, entry["fighters"]])
		if entry.has("foe_damage"):
			# 沒打折時各種對手的跳斬多痛（大塊頭、瘦猴自己的數字在 big_kind.gd、monkey_kind.gd）。
			var usual: Dictionary[StringName, int] = {&"recruit": Cfg.data.slash_damage, &"big": 60, &"monkey": 32}
			var scale: float = entry["foe_damage"]
			_check(foes.all(func(foe: SlimeCharacter) -> bool: return foe.stats.slash_damage == roundi(usual[foe.kind.id] * scale)) and gm.player.stats.slash_damage == RunData.player_stats().slash_damage,
				"%s：對手的跳斬只有 %.1f 倍痛（%s），玩家的沒變" % [entry["name"], scale, foes.map(func(foe: SlimeCharacter) -> int: return foe.stats.slash_damage)])
		var leader: SlimeCharacter = foes[0]
		var hp: int = RunData.kind(leader.kind.id)["hp"]
		if hp > 0:
			_check(leader.health.max_hp == hp, "%s：%s 的血是 %d" % [entry["name"], leader.display_name, hp])
		if entry["id"] == &"spikepit":
			await _check_stone_hazards(gm)
		await get_tree().process_frame
	_check(radii.keys() == [8.0, 10.0, 12.0, 14.0], "四個場地都進得去：%s" % [radii.keys()])
	RunProgress.playing = false


## 尖刺牆與深坑搬到石造場（24 公尺）能不能用。
func _check_stone_hazards(gm: GameManager) -> void:
	var spikes := gm.hazards[0]
	var pit := gm.hazards[1]
	_check(pit.is_deadly_at(Vector3.ZERO, 0.0) and not pit.is_deadly_at(Vector3(4, 0, 0), 0.0) and not (pit.get(&"_cut") as Array).is_empty(), "石造場的深坑：中間會出局，地面挖得出洞")
	_check(spikes.get_child_count() > 0, "石造場的尖刺牆：牆上有刺")
	var foe := gm.characters[2]
	var before: int = foe.health.hp
	foe.global_position = Vector3(11.0, 0, 0)
	foe.receive_hit(gm.player, 1, Vector3.RIGHT)
	await _until(func() -> bool: return foe.state == SlimeCharacter.State.FREE or not foe.is_alive(), 6.0)
	_check(foe.health.hp <= before - 1 - int(RunData.hazard(&"spikes")["damage"]), "石造場的尖刺牆：砸上牆多扣 30 血（%d → %d）" % [before, foe.health.hp])
	foe = gm.characters[3]
	foe.global_position = Vector3(0.3, 0, 0)
	foe.velocity = Vector3.ZERO
	await _until(func() -> bool: return not foe.is_alive(), 6.0)
	_check(not foe.is_alive(), "石造場的深坑：站進洞裡就出局")


## 怪事那一頁真的按一遍（換牌的人）：先點一張牌「換」才按得下去；選了先在同一頁看結果，按了才去挑牌。
func _test_event_page() -> void:
	var cards := _at_event(&"trader").perks.size()
	RunProgress.forget()
	RunProgress.playing = false
	await _open(RUN)
	var screen := await _screen()
	var run := RunProgress.current()
	var page := screen.page as RunEvent
	_check(page != null and run.event()["id"] == &"trader" and cards >= 2 and page.card_buttons.size() == cards, "換牌的人那一頁：手上的 %d 張牌都排出來讓他點" % cards)
	_check(page.option_buttons.size() == 2 and page.option_buttons[0].disabled and not page.option_buttons[1].disabled, "還沒點牌：「換」按不下去，「不換」可以")
	var give := run.perks[1]
	await _press(page.card_buttons[give], "要交出去的那張牌")
	_check(not page.option_buttons[0].disabled, "點了一張牌：「換」可以按了")
	await _press(page.option_buttons[0], "「換」")
	_check(not give in run.perks and run.perks.size() == cards - 1 and run.state == State.PICK, "換牌：交出去的是點的那一張，換到一次三選一")
	_check(screen.page == page and page.chosen == 0 and page.option_buttons.is_empty() and page.continue_button != null, "選了先在同一頁看結果")
	await _press(page.continue_button, "結果的「去挑牌」")
	_check(screen.page is RunPick, "看完結果才去挑牌")


## 從第一大關第 1 站走到第三大關的頭目再結算，每一站都真的開場。第一大關走怪事、第二大關走商人，其他走上面那條（要打）。
func _test_walk() -> void:
	_clean()
	RunProgress.forget()
	RunProgress.playing = false
	await _open(RUN)
	var screen := await _screen()
	var run := RunProgress.current()
	var map := screen.page as RunMap
	_check(map != null and map.buttons.keys() == [&"sand"] and map.peeks.is_empty() and map.selected == &"sand", "路線圖：只有第 1 站能進，只有一張就先選好")
	run.helmets_total = 20
	var boss_hp := 0
	for order in range(1, RunData.STEPS + 1):
		_check(screen.page is RunMap and run.step() == order and run.state == State.MAP, "第 %d 站：在路線圖上" % order)
		var open := run.lineup(order)
		_check((screen.page as RunMap).buttons.keys() == open.map(func(e: Dictionary) -> StringName: return e["id"]), "第 %d 站：路線圖上可以進的就是這一步的 %d 站" % [order, open.size()])
		var entry: Dictionary = open[1] if open.size() > 1 and open[1]["id"] in [&"event", &"shop"] else open[0]
		await _go(screen, entry["id"], entry["name"])
		match entry["kind"]:
			RunData.StationKind.EVENT:
				var page := screen.page as RunEvent
				_check(page != null and page.option_buttons.size() == 2, "怪事：有一頁、兩個選項")
				await _press(page.option_buttons[1], "怪事的第二個選項")
				_check(screen.page == page and page.chosen == 1 and page.continue_button != null and run.state == State.MAP, "怪事：選了先在同一頁看結果，進度已經算好")
				await _press(page.continue_button, "怪事的「繼續」")
				run.next_drum = false
			RunData.StationKind.SHOP:
				var page := screen.page as RunShop
				_check(page != null and run.state == State.SHOP, "商人：有一頁")
				_check(page.buy_buttons.size() == 4 and not page.buy_buttons[&"drum"].disabled, "商人：四樣都有價錢鈕，戰鼓買得起")
				var had := run.helmets_total
				await _press(page.buy_buttons[&"drum"], "戰鼓的價錢鈕")
				_check(run.next_drum and run.helmets_total == had - 2 and page.buy_buttons[&"drum"].disabled, "商人：按價錢鈕買到戰鼓，扣 2 個頭盔，那顆鈕不能再按")
				await _press(page.leave_button, "「走了」")
			_:
				var gm := await _match()
				_check(gm.station["id"] == entry["id"] and is_equal_approx(ArenaBounds.radius, RunData.diameter_of(entry) * 0.5), "第 %d 站 %s：開打，場地 %.0f 公尺" % [order, entry["name"], RunData.diameter_of(entry)])
				_check(run.boons.size() == RunData.act_at(order) and run.boons.all(func(id: StringName) -> bool: return gm.player.inventory.has_book(RunData.boon(id)["book"]) and Boons.of(gm.player, id) != null), "第 %d 站：帶著 %d 個強化進場" % [order, run.boons.size()])
				if order == 10:
					_check(gm.player.slash.free_left == 3, "商人買的戰鼓帶進下一場")
				if order == RunData.STEPS:
					boss_hp = gm.characters[1].health.max_hp
				screen = await _win(gm)
		match run.state:
			State.PICK:
				var pick := screen.page as RunPick
				_check(pick != null, "第 %d 站完：選牌" % order)
				var card := run.offer[0]
				await _press(pick.buttons[card], "一張牌")
				await _press(pick.take_button, "「拿走」")
			State.BOON:
				var boons := screen.page as RunBoon
				var had := run.boons.size()
				_check(boons != null and order in [6, 12] and boons.buttons.size() == 3 and run.hp == run.max_hp(), "打贏第 %d 大關的頭目：補滿血，三個強化選一個" % (had + 1))
				await _press(boons.buttons[boons.buttons.keys()[0]], "一個強化")
				_check(run.boons.size() == had + 1 and run.state == State.MAP, "強化選好了")
	_check(run.state == State.RESULT and run.won and run.path.size() == RunData.STEPS and screen.page is RunResult, "18 站走完：結算，這一趟贏了")
	_check(boss_hp == 400 and run.bosses_beaten.size() == 3 and run.bosses_beaten[0] == &"bull" and run.bosses_beaten[2] == &"champion" and not run.next_drum, "最後是冠軍（血 400），三個頭目都記下來，戰鼓用掉了")
	_check(run.boons.size() == 2 and run.boons[0] != run.boons[1] and run.perks.size() <= 12, "通關時帶兩個不一樣的強化、%d 張牌" % run.perks.size())
	_check(RunProgress.load_saved().won and RunProgress.load_saved().notice.is_empty(), "走完的存檔讀得回來")
	await _press((screen.page as RunResult).again_button, "「再來一趟」")
	_check(screen.page is RunMap and run.step() == 1 and run.boons.is_empty(), "再來一趟：回第一大關第 1 站，強化沒了")


# ---------- 工具 ----------

func _write(text: String) -> void:
	var file := FileAccess.open(RunProgress.TEST_PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()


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
	get_tree().change_scene_to_file(path)
	await _until(func() -> bool:
		var scene := get_tree().current_scene
		return scene != null and scene.get_instance_id() != old_id and scene.is_node_ready()
	)


## 路線圖：點一站，再按「進場」。
func _go(screen: RunScreen, id: StringName, what: String) -> void:
	var map := screen.page as RunMap
	await _press(map.buttons[id], what)
	await _press(map.enter_button, "%s的「進場」" % what)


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
		print("[routetest] PASS %s" % what)
	else:
		_failures.append(what)
		print("[routetest] FAIL: %s" % what)
