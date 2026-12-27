extends Node
## 試玩版「打上去」的測試（正常遊玩不會載入）：戰利品怎麼算、輸了保留、打到一半離開不給、買東西、換裝、存檔、壞檔、
## 從開始畫面一路打到打通、從頭開始，還有聯賽與單場練習不受影響。
## 勝負照正式規則真的打出來：贏＝把別人都打倒，輸＝自己倒下。價錢、關卡都從 CareerData 讀來比，不寫死。
## 用法：godot --headless --path . res://scenes/debug/CareerTest.tscn -- --autotest-career

const FLAG := "--autotest-career"
const START := "res://scenes/main/Start.tscn"
const LEAGUE := "res://scenes/main/League.tscn"

var _passes := 0
var _failures: Array[String] = []
var _real_files: Dictionary[String, PackedByteArray] = {}


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("試玩版測試要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	for path: String in [CareerProgress.SAVE_PATH, LeagueProgress.SAVE_PATH, AchievementProgress.SAVE_PATH]:
		_real_files[path] = _bytes(path)
	_check(CareerProgress.path_for_run() == CareerProgress.TEST_PATH, "測試用另一個存檔")
	_test_table()
	_test_shop_rules()
	_test_saves()
	_clean()
	CareerProgress.forget()
	await _test_full_run()
	await _test_others_untouched()
	for path in _real_files:
		_check(_bytes(path) == _real_files[path], "真的存檔沒動到：%s" % path)
	_clean()
	print("[careertest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures.size()])
	for failure in _failures:
		print("[careertest] 失敗：%s" % failure)
	get_tree().quit(1 if not _failures.is_empty() else 0)


# ---------- 不用開場景的 ----------

func _all_ids() -> Array[String]:
	var ids: Array[String] = []
	for entry: Dictionary in PlayerSkill.SKILLS + CareerData.ABILITIES + LeagueData.GEAR:
		ids.append(entry["id"])
	ids.append_array(CareerData.BOOK_PRICES.keys())
	return ids


func _test_table() -> void:
	_check(CareerData.STAGES.size() == 5, "沙坑五關")
	var bosses := CareerData.STAGES.map(func(stage: Dictionary) -> Array: return stage["elites"])
	_check(bosses == [[], [], [], [], ["bull"]], "前四關沒有菁英，第五關瘋牛守關")
	var ids := _all_ids()
	var single := ids.all(func(id: String) -> bool: return ids.count(id) == 1)
	_check(single, "商品的 id 沒有重複（招式、書、裝備、能力共用一份名單）")
	var cheapest := 999
	for id in ids:
		var prices: Array[int] = []
		for i in CareerData.most(id):
			prices.append(CareerData.price(id, i))
		var rising := true
		for i in prices.size():
			rising = rising and prices[i] > 0 and (i == 0 or prices[i] > prices[i - 1])
		_check(rising, "%s：價錢是正的、越買越貴 %s" % [CareerData.item(id)["name"], prices])
		cheapest = mini(cheapest, prices[0])
	_check(cheapest <= CareerData.LOOT_WIN, "贏一場（就算一個人都沒打倒）買得起最便宜的（%d）" % cheapest)
	for gear in LeagueData.GEAR:
		_check(CareerData.sells(gear["id"]), "六件裝備都有賣：%s" % gear["name"])
	for card in LeagueData.CARDS:
		_check(card.has("book") == CareerData.BOOK_PRICES.has(card["id"]), "只賣會改變跳斬的卡：%s" % card["name"])


func _test_shop_rules() -> void:
	_clean()
	var progress := CareerProgress.load_saved()
	_check(progress.is_new() and progress.helmets == 0, "沒有存檔：從頭開始")
	for id in _all_ids():
		_check(not progress.can_buy(id) and not progress.buy(id), "沒有頭盔買不起 %s" % id)
	_check(progress.owned.is_empty() and progress.levels.is_empty() and progress.helmets == 0 and _bytes(CareerProgress.TEST_PATH).is_empty(), "買不起：什麼都沒變，也沒存檔")
	progress.helmets = CareerData.price("whirl") - 1
	_check(not progress.buy("whirl"), "差一個也不能買")
	progress.helmets += 1
	_check(progress.buy("whirl") and progress.helmets == 0 and progress.skill == "whirl", "剛好夠：買下旋風斬、扣到 0、直接帶著")
	progress.helmets = 500
	_check(not progress.buy("whirl") and progress.helmets == 500 and progress.owned.count("whirl") == 1, "同一招不能再買一次，不會多扣")
	progress.buy("spear")
	_check(progress.skill == "spear" and not progress.in_use("whirl"), "再買擲矛：一次只帶一招")
	_check(progress.use("whirl") and progress.skill == "whirl" and not progress.use("shield") and progress.skill == "whirl", "換回買過的旋風斬；沒買過的不能帶")
	progress.buy("sword_heavy")
	progress.buy("sword_swift")
	progress.buy("helmet_wall")
	_check(progress.worn_gear() == _ids(["sword_swift", "helmet_wall"]), "裝備一格穿一件，買了直接換上 %s" % [progress.worn_gear()])
	progress.use("sword_heavy")
	_check(progress.worn_gear() == _ids(["sword_heavy", "helmet_wall"]), "換回重劍 %s" % [progress.worn_gear()])
	progress.buy("double")
	_check(CareerData.books(progress.owned) == ([SkillBook.Type.DOUBLE] as Array[SkillBook.Type]) and progress.in_use("double"), "第二段斬買了就一直有效")
	var before := progress.player_stats()
	for i in CareerData.most("hp"):
		var price := CareerData.price("hp", i)
		var had := progress.helmets
		_check(progress.buy("hp") and progress.helmets == had - price and progress.bought("hp") == i + 1, "血量第 %d 級：扣 %d" % [i + 1, price])
	_check(progress.is_full("hp") and not progress.buy("hp") and progress.bought("hp") == CareerData.most("hp"), "血量買到最高就不能再買")
	var after := progress.player_stats()
	_check(after.max_hp == before.max_hp + int(CareerData.ability("hp")["add"][&"max_hp"]) * CareerData.most("hp") and after.slash_damage == before.slash_damage, "五級血量都算進去（%d → %d），別的不變" % [before.max_hp, after.max_hp])
	_check(before.max_hp == LeagueData.player_stats(_ids([]), _ids(["sword_heavy", "helmet_wall"])).max_hp, "只穿裝備時跟聯賽算出來一樣")
	var again := CareerProgress.load_saved()
	_check(
		again.helmets == progress.helmets and again.owned == progress.owned and again.levels == progress.levels and again.skill == "whirl" and again.worn == progress.worn,
		"關掉再開：頭盔、買的東西、帶的招式、穿的裝備都在",
	)
	for id in _all_ids():
		while not progress.is_full(id) and progress.buy(id):
			pass
	var most := progress.player_stats()
	_check(_all_ids().all(progress.is_full) and most.slash_charge_time >= LeagueData.SLASH_WAIT_MIN and most.move_speed < before.move_speed * 1.35, "全部買滿：跳斬等 %.2f 秒、跑速 %.2f，沒有爆掉" % [most.slash_charge_time, most.move_speed])


func _save_text(changes: Dictionary) -> String:
	var values := {
		"version": "1", "stage": "2", "cleared": "false", "helmets": "7", "fights": "4", "owned": "[\"whirl\", \"sword_heavy\"]",
		"levels": "{\"hp\": 2}", "skill": "\"whirl\"", "worn": "[\"sword_heavy\"]",
	}
	values.merge(changes, true)
	var text := "[career]\n"
	for key in values:
		text += "%s=%s\n" % [key, values[key]]
	return text


func _test_saves() -> void:
	_clean()
	_write(_save_text({}))
	var good := CareerProgress.load_saved()
	_check(good.stage == 2 and good.helmets == 7 and good.levels == ({"hp": 2} as Dictionary[String, int]) and good.notice.is_empty(), "好的存檔讀得到")
	var cases: Dictionary[String, String] = {
		"亂碼": "這不是設定檔 [[[ ===", "空的": "", "版本不對": _save_text({"version": "2"}), "版本是字": _save_text({"version": "\"1\""}),
		"沒有這一關": _save_text({"stage": "5"}), "關卡是字": _save_text({"stage": "\"二\""}), "頭盔是負的": _save_text({"helmets": "-3"}),
		"還沒到最後一關就打通": _save_text({"cleared": "true"}), "買過不認得的東西": _save_text({"owned": "[\"whirl\", \"dragon\"]"}),
		"買過的重複": _save_text({"owned": "[\"whirl\", \"whirl\"]"}), "能力級數太多": _save_text({"levels": "{\"hp\": 99}"}),
		"能力不認得": _save_text({"levels": "{\"fly\": 1}"}), "帶著沒買過的招式": _save_text({"skill": "\"spear\""}),
		"招式欄放裝備": _save_text({"skill": "\"sword_heavy\""}), "穿著沒買過的": _save_text({"worn": "[\"helmet_wall\"]"}),
		"同一格穿兩件": _save_text({"owned": "[\"whirl\", \"sword_heavy\", \"sword_swift\"]", "worn": "[\"sword_heavy\", \"sword_swift\"]"}),
		"買過的是數字": _save_text({"owned": "3"}),
	}
	for case in cases:
		_clean()
		_write(cases[case])
		var loaded := CareerProgress.load_saved()
		_check(
			loaded.stage == 0 and loaded.helmets == 0 and loaded.owned.is_empty() and loaded.levels.is_empty() and loaded.skill.is_empty() and loaded.worn.is_empty()
			and loaded.notice == CareerProgress.NOTICE_BROKEN and not loaded.is_new(),
			"壞存檔（%s）：從頭開始，會先到商店告訴玩家" % case,
		)
		var kept := _broken_files()
		_check(kept.size() == 1 and FileAccess.get_file_as_string("user://" + kept[0]) == cases[case], "壞存檔（%s）：原本那份留著" % case)
		_check(loaded.save() and CareerProgress.load_saved().notice.is_empty(), "壞存檔（%s）：之後照常能存" % case)


# ---------- 從開始畫面一路打到打通 ----------

func _test_full_run() -> void:
	await _open(START)
	await _press_hidden((get_tree().current_scene as StartScreen).career_button, "開始畫面的「新玩法：打上去」")
	var gm := await _match()
	_check(gm.career != null and gm.league == null, "第一次玩：直接開打第一關，不先逛商店")
	_check_match(gm)

	# 打到一半離開：打倒了一個也不給。
	_take_down(gm, gm.characters[1], gm.player)
	_check(gm.career_match.loot() == CareerData.LOOT_NORMAL and gm.match_manager.is_running(), "打倒一個一般對手：先記著 %d 個" % CareerData.LOOT_NORMAL)
	gm.pause_match()
	gm.pause_menu.home_requested.emit()
	await _until(func() -> bool: return get_tree().current_scene is StartScreen)
	_check(CareerProgress.current().helmets == 0 and CareerProgress.current().fights == 0 and _bytes(CareerProgress.TEST_PATH).is_empty(), "打到一半離開：一個都不給，也不算打過")
	await _press_hidden((get_tree().current_scene as StartScreen).career_button, "再進一次")
	gm = await _match()

	# 重新開始也一樣不給。
	_take_down(gm, gm.characters[1], gm.player)
	var old_id := gm.get_instance_id()
	gm.pause_match()
	gm.pause_menu.restart_requested.emit()
	gm = await _match(old_id)
	_check(gm.career != null and gm.career_match.loot() == 0 and CareerProgress.current().helmets == 0, "打到一半重新開始：從 0 算")

	# 輸：打倒一個，再自己倒下。另一個是別人打倒的不算。
	_take_down(gm, gm.characters[1], gm.player)
	await _lose(gm)
	var progress := CareerProgress.current()
	_check(progress.helmets == CareerData.LOOT_LEAST and progress.stage == 0 and progress.fights == 1, "輸了：打倒一個，補到最少的 %d 個，還是第一關" % CareerData.LOOT_LEAST)
	_check(CareerProgress.load_saved().helmets == progress.helmets, "輸了：存好了")
	var shop := await _to_shop(gm, CareerData.LOOT_LEAST, "輸了")
	_check(shop.stage_label.text == "沙坑 第 1 關／共 5 關" and shop.fight_button.text == "開打", "輸了：商店寫重打第一關")
	_check(shop.tab == CareerShop.Tab.SKILL and shop.cards.size() == PlayerSkill.SKILLS.size() + CareerData.BOOK_PRICES.size(), "商店：先看到招式這一頁")

	# 買不起：按了不會買。
	await _press(shop.cards["whirl"].button, "買不起的旋風斬")
	_check(progress.owned.is_empty() and progress.helmets == CareerData.LOOT_LEAST, "買不起：按了不會扣也不會拿到")
	await _press(shop.fight_button, "「開打」")
	gm = await _match()

	# 第一關贏。最後一刀是玩家自己打的。
	var had := progress.helmets
	await _win(gm)
	var wanted := CareerData.LOOT_NORMAL + CareerData.LOOT_WIN
	_check(progress.helmets == had + wanted and progress.stage == 1, "贏了：打倒 1 個加贏一場，多 %d 個，進到第 2 關" % wanted)
	shop = await _to_shop(gm, wanted, "贏了")
	_check(shop.stage_label.text == "沙坑 第 2 關／共 5 關", "贏了：商店寫第 2 關")

	# 三類都買得到、看得到。
	progress.helmets = 60
	await _open(GameManager.CAREER_SCENE_PATH)
	shop = await _shop()
	await _press(shop.cards["shield"].button, "買盾擋")
	_check(progress.skill == "shield" and shop.cards["shield"].button == null and shop.cards["shield"].foot_label.text == "使用中", "買盾擋：卡片變成使用中")
	await _press(shop.cards["whirl"].button, "買旋風斬")
	_check(progress.skill == "whirl" and shop.cards["shield"].button.text == "換上", "買旋風斬：直接換上，盾擋變成可以換")
	await _press(shop.cards["shield"].button, "換回盾擋")
	_check(progress.skill == "shield", "換回盾擋")
	await _press(shop.cards["shock"].button, "買落地震盪")
	_check(shop.cards["shock"].foot_label.text == "一直有效", "落地震盪：寫一直有效")
	await _press(shop.tab_buttons[CareerShop.Tab.GEAR], "「裝備」")
	_check(shop.cards.size() == LeagueData.GEAR.size(), "裝備頁六件都在")
	await _press(shop.cards["helmet_wall"].button, "買鐵面頭盔")
	_check(shop.hero._worn.size() >= 1 and progress.worn_gear() == _ids(["helmet_wall"]), "左邊的人戴上了")
	await _press(shop.tab_buttons[CareerShop.Tab.ABILITY], "「能力」")
	await _press(shop.cards["hp"].button, "買血量")
	await _press(shop.cards["hp"].button, "再買一級血量")
	_check(progress.bought("hp") == 2 and shop.cards["hp"].price_label.text == str(CareerData.price("hp", 2)), "血量兩級，鈕上換成第三級的價錢")
	await _until(func() -> bool: return shop.purse_label.text == str(progress.helmets))
	_check(shop.purse_label.text == str(progress.helmets), "右上的頭盔數跟著變（%s）" % shop.purse_label.text)
	CareerProgress.forget()
	await _open(GameManager.CAREER_SCENE_PATH)
	progress = CareerProgress.current()
	_check(progress.bought("hp") == 2 and progress.skill == "shield", "關掉遊戲再開：買的都在")

	# 第 2 關到第 5 關一路贏。
	for index in range(1, CareerData.STAGES.size()):
		shop = await _shop()
		await _press(shop.fight_button, "第 %d 關的「開打」" % (index + 1))
		gm = await _match()
		_check(gm.career_match.stage == index, "打的是第 %d 關" % (index + 1))
		_check_match(gm)
		had = progress.helmets
		await _win(gm)
		wanted = CareerData.loot_for(gm.characters[1]) + CareerData.LOOT_WIN
		_check(progress.helmets == had + wanted, "第 %d 關贏了：多 %d 個" % [index + 1, wanted])
		if index == CareerData.STAGES.size() - 1:
			_check(wanted == CareerData.LOOT_ELITE + CareerData.LOOT_WIN, "打倒瘋牛拿 %d 個" % CareerData.LOOT_ELITE)
			_check(progress.cleared and CareerProgress.load_saved().cleared and progress.stage == index, "打贏瘋牛：打通了，存好了")
			_check(gm.hud._result._title.text == "沙坑打通了！", "打贏瘋牛：結算寫「%s」" % gm.hud._result._title.text)
		shop = await _to_shop(gm, wanted, "第 %d 關" % (index + 1))
	_check(shop.stage_label.text == "沙坑打通了" and shop.restart_button != null, "打通之後的商店：寫打通了，可以從頭開始")

	# 打通後還能再打第 5 關刷戰利品。
	await _press(shop.fight_button, "「%s」" % shop.fight_button.text)
	gm = await _match()
	had = progress.helmets
	_take_down(gm, gm.characters[1], gm.player)
	await _lose(gm)
	_check(progress.cleared and progress.stage == 4 and progress.helmets == had + CareerData.LOOT_ELITE, "打通後再打第 5 關輸了：還是打通，瘋牛的 %d 個照拿" % CareerData.LOOT_ELITE)
	shop = await _to_shop(gm, CareerData.LOOT_ELITE, "打通後")

	await _press(shop.restart_button, "「從頭開始」")
	_check(shop.confirm.visible and CareerProgress.load_saved().cleared, "從頭開始：先問一次")
	await _press(shop.confirm_no, "「先不要」")
	_check(shop.board.visible and progress.cleared, "先不要：進度還在")
	await _press(shop.restart_button, "「從頭開始」")
	old_id = get_tree().current_scene.get_instance_id()
	await _press(shop.confirm_yes, "「全部清掉」")
	await _until(func() -> bool: return get_tree().current_scene != null and get_tree().current_scene.get_instance_id() != old_id)
	shop = await _shop()
	progress = CareerProgress.load_saved()
	_check(progress.stage == 0 and not progress.cleared and progress.helmets == 0 and progress.owned.is_empty() and progress.levels.is_empty(), "全部清掉：從第一關、什麼都沒有")
	await _press(shop.home_button, "「回主畫面」")
	await _until(func() -> bool: return get_tree().current_scene is StartScreen)


func _check_match(gm: GameManager) -> void:
	var progress := CareerProgress.current()
	var stage := progress.stage_data()
	var tag := "第 %d 關" % (progress.stage + 1)
	_check(gm.characters.size() == stage["fighters"] and gm.match_manager.max_lives() == 1 and gm.match_manager.rules.kill_target == 0, "%s：%d 個人、一條命、沒有殺數目標" % [tag, stage["fighters"]])
	var foes_right := true
	for i in range(1, gm.characters.size()):
		var foe := gm.characters[i]
		var elite: String = stage["elites"][i - 1] if i <= stage["elites"].size() else ""
		foes_right = foes_right and foe.elite_id == elite and foe.health.max_hp == roundi(stage["opponent_hp"] * float(EliteData.entry(elite).get("hp", 1.0))) and foe.inventory.list().is_empty()
	_check(foes_right, "%s：對手的血照表、菁英對，沒吃到玩家的東西" % tag)
	var wanted := progress.player_stats()
	var same := gm.player.health.hp == wanted.max_hp
	for stat in wanted.stat_names():
		same = same and gm.player.stats.get(stat) == wanted.get(stat)
	_check(same, "%s：買的能力與裝備都在身上（血 %d、跳斬 %d）" % [tag, wanted.max_hp, wanted.slash_damage])
	_check(gm.player.inventory.list() == CareerData.books(progress.owned), "%s：買的書開場就有" % tag)
	_check(gm._difficulty() == stage["difficulty"], "%s：電腦強度照表" % tag)
	var hud := gm.hud.get_node(^"CareerHudLayer") as CareerHud
	_check(hud.stage_label.text == "第 %d 關／共 5 關" % (progress.stage + 1) and hud.count_label.text == "0", "%s：左上寫「%s」，頭盔從 0 算" % [tag, hud.stage_label.text])


func _take_down(_gm: GameManager, victim: SlimeCharacter, by: SlimeCharacter) -> void:
	victim.invuln_left = 0.0
	victim.receive_hit(by, victim.health.max_hp, Vector3.RIGHT)


func _lose(gm: GameManager) -> void:
	_take_down(gm, gm.player, gm.match_manager.survivors()[1])
	await _until(func() -> bool: return gm.hud._result.visible)
	gm.hud._result.skip()


## 別人先互打到剩一個（菁英留著），最後一個玩家親手打倒。
func _win(gm: GameManager) -> void:
	var last := gm.characters[1]
	for foe in gm.characters.slice(2):
		_take_down(gm, foe, last)
	_check(gm.career_match.loot() == 0, "別人打倒的不算自己的")
	_take_down(gm, last, gm.player)
	_check(gm.career_match.recorded, "勝負一定就記好了，不等特寫播完")
	await _until(func() -> bool: return gm.hud._result.visible)
	gm.hud._result.skip()


## 結算上的數字對，按「去商店」。
func _to_shop(gm: GameManager, loot: int, tag: String) -> CareerShop:
	var result := gm.hud._result
	var count := result.find_child("Count", true, false) as Label
	_check(count != null and count.text == "+%d" % loot, "%s：結算寫 +%d" % [tag, loot])
	_check(not (gm.hud.get_node(^"CareerHudLayer") as Control).is_visible_in_tree(), "%s：對戰中的頭盔數收起來" % tag)
	_check(result.again_button.text == "去商店" and result.home_button.text == "回主畫面", "%s：大按鈕是去商店" % tag)
	await _press(result.again_button, "「去商店」")
	return await _shop()


# ---------- 別的玩法不受影響 ----------

func _test_others_untouched() -> void:
	var progress := CareerProgress.current()
	progress.helmets = 9
	progress.owned = _ids(["sword_heavy", "shock"])
	progress.worn = {"sword": "sword_heavy"}
	progress.levels = {"hp": 3}
	progress.save()
	var before := _bytes(CareerProgress.TEST_PATH)
	progress.start_match()
	await _open(START)
	var start := get_tree().current_scene as StartScreen
	await _press_hidden(start.practice_button, "「單場練習」")
	await _press(start.start_button, "練習的「開始」")
	var gm := await _match()
	_check(gm.career == null and gm.career_match == null and gm.player.health.max_hp == Cfg.data.one_life_max_hp and gm.player.inventory.list().is_empty(), "單場練習：沒吃到試玩版買的東西")
	_check(gm.hud.get_node_or_null(^"CareerHudLayer") == null, "單場練習：沒有頭盔數")
	for foe in gm.characters.slice(1):
		_take_down(gm, foe, gm.player)
	await _until(func() -> bool: return gm.hud._result.visible)
	gm.hud._result.skip()
	_check(gm.hud._result.again_button.text == "再來一局" and _bytes(CareerProgress.TEST_PATH) == before, "單場練習贏了：結算照舊，不給頭盔")

	progress.start_match()
	LeagueProgress.forget()
	LeagueProgress.current().mark_story_seen(LeagueProgress.STORY_START)
	await _open(LEAGUE)
	var map := (get_tree().current_scene as LeagueScreen).page as LeagueMap
	await _press(map.fight_button, "聯賽的「開打」")
	gm = await _match()
	_check(gm.league != null and gm.career == null and gm.characters.size() == LeagueData.VENUES[0]["fighters"] and gm.player.health.max_hp == Cfg.data.one_life_max_hp, "聯賽：照樣是聯賽，沒吃到試玩版的東西")
	_check(_bytes(CareerProgress.TEST_PATH) == before, "聯賽：試玩版的存檔沒動")


# ---------- 工具 ----------

func _open(path: String) -> void:
	var old_id := get_tree().current_scene.get_instance_id() if get_tree().current_scene != null else 0
	get_tree().change_scene_to_file(path)
	await _until(func() -> bool:
		var scene := get_tree().current_scene
		return scene != null and scene.get_instance_id() != old_id and scene.is_node_ready()
	)


func _shop() -> CareerShop:
	await _until(func() -> bool: return get_tree().current_scene is CareerScreen and get_tree().current_scene.is_node_ready())
	await get_tree().process_frame
	return (get_tree().current_scene as CareerScreen).shop


func _match(old_id := 0) -> GameManager:
	await _until(func() -> bool:
		var scene := get_tree().current_scene
		return scene is GameManager and scene.is_node_ready() and scene.get_instance_id() != old_id
	)
	var gm := get_tree().current_scene as GameManager
	for character in gm.characters:
		for child in character.get_children():
			if child is AIController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	gm.safe_zone.lethal = false
	await get_tree().process_frame
	return gm


## 按之前先確認這顆按鈕真的看得到、在安全區裡、夠高。
## 舊模式的入口 2026-12-27 起藏起來了（StartScreen.OLD_MODES_SHOWN）：確認畫面上真的看不到，再直接叫它原本接的動作進去，後面照舊測。
func _press_hidden(button: TouchButton, what: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not button.is_visible_in_tree(), "開始畫面看不到%s（舊入口藏起來了）" % what)
	button.pressed.emit()
	await get_tree().process_frame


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


func _ids(list: Array) -> Array[String]:
	var made: Array[String] = []
	made.assign(list)
	return made


func _bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()


func _write(text: String) -> void:
	var file := FileAccess.open(CareerProgress.TEST_PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _broken_files() -> Array[String]:
	return _ids(Array(DirAccess.get_files_at("user://")).filter(func(file: String) -> bool:
		return file.begins_with(CareerProgress.TEST_PATH.get_file() + CareerProgress.BROKEN_SUFFIX)
	))


## 只清測試用的檔。
func _clean() -> void:
	for file in _broken_files() + _ids([CareerProgress.TEST_PATH.get_file(), LeagueProgress.TEST_PATH.get_file()]):
		if FileAccess.file_exists("user://" + file):
			DirAccess.remove_absolute("user://" + file)


func _check(ok: bool, what: String) -> void:
	if ok:
		_passes += 1
		print("[careertest] PASS %s" % what)
	else:
		_failures.append(what)
		print("[careertest] FAIL: %s" % what)
