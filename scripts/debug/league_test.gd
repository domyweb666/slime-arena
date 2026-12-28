extends Node
## 聯賽測試（正常遊玩不會載入）：從第一場一路贏到破關、輸了重打、選卡進到屬性、卡片上限、壞存檔、選到一半關掉再開、
## 死掉後招式卡還在、單場練習不吃聯賽的卡片與裝備、設定檔不被改到、打倒菁英的勾、練習要不要菁英。
## 勝負照正式規則真的打出來（一條命）：贏＝把別人都打倒只剩自己，輸＝自己倒下。
## 血量、卡片、裝備、縮圈的數字都從 LeagueData 與 GameConfig 讀來比，不寫死（平衡會再調）。
## 用法：godot --headless --path . res://scenes/debug/LeagueTest.tscn -- --menutest-league
## 參數用 --menutest 開頭，成就與聯賽才會寫到測試用的存檔。

const FLAG := "--menutest-league"
const START_SCENE_PATH := "res://scenes/main/Start.tscn"
const LEAGUE_SCENE_PATH := "res://scenes/main/League.tscn"
const MAIN_SCENE_PATH := "res://scenes/main/Main.tscn"

var _passes := 0
var _failures: Array[String] = []
var _real_files: Dictionary[String, PackedByteArray] = {}
## 成就每一場都當場驗，不只看頭尾的差：測試存檔是每個 Godot 共用的，別的 Godot 同時跑測試會把總數蓋掉。
var _counted := 0
var _last_plays := -1


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("聯賽測試要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	for path: String in [LeagueProgress.SAVE_PATH, AchievementProgress.SAVE_PATH, MatchSetup.SAVE_PATH]:
		_real_files[path] = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
	_check(LeagueProgress.path_for_run() == LeagueProgress.TEST_PATH, "測試用另一個存檔")
	_clean()
	var config := _config_print()
	_test_table()
	_test_cards()
	_test_offers()
	_test_saves()
	_test_beaten_saves()
	_test_retired_cards()
	_test_setup_saves()
	_clean()
	await _test_full_run()
	await _test_books()
	await _test_practice()
	await _test_practice_elites()
	_check(_config_print() == config, "整輪打完，GameConfig 一個數字都沒變")
	for path in _real_files:
		var now := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
		_check(now == _real_files[path], "真的存檔沒動到：%s" % path)
	_clean()
	for path in GearLook.missing() + LeagueStory.missing():
		print("[leaguetest] 還沒有這個素材（先用原本的部件或只出字）：%s" % path)
	print("[leaguetest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures.size()])
	for failure in _failures:
		print("[leaguetest] 失敗：%s" % failure)
	get_tree().quit(1 if not _failures.is_empty() else 0)


# ---------- 不用開場景的 ----------

func _test_table() -> void:
	# 名字、人數、場地直徑、贏幾場升級。
	var wanted: Array[Array] = [["鄉下沙坑", 4, 16.0, 2], ["木造鬥場", 6, 20.0, 2], ["石造競技場", 8, 24.0, 3], ["羅馬大競技場", 10, 28.0, 1]]
	_check(LeagueData.VENUES.size() == wanted.size(), "場地表：四個場地")
	for i in wanted.size():
		var venue := LeagueData.VENUES[i]
		var got := [venue["name"], venue["fighters"], venue["diameter"], venue["win_goal"]]
		_check(got == wanted[i], "場地表：%s" % [got])
		_check(venue["kills"] == 0 and venue["lives"] == 1, "場地表：%s每人一條命、沒有殺數目標" % venue["name"])
		_check(int(venue["opponent_hp"]) >= 1 and float(venue["zone_pace"]) > 0.0, "場地表：%s的對手血量（%s）與縮圈倍率（%s）是正的" % [venue["name"], venue["opponent_hp"], venue["zone_pace"]])
		var rules := LeagueData.match_rules(venue)
		_check(
			rules.kill_target == 0 and rules.lives == 1 and is_equal_approx(rules.zone_time_scale, venue["zone_pace"]) and LeagueData.opponent_stats(venue).max_hp == venue["opponent_hp"],
			"場地表：%s開出來的比賽照表（一條命、0 殺、縮圈倍率、對手血量）" % venue["name"],
		)


## 這張卡或這件裝備寫的效果套在基本屬性上，每一項應該是多少。
func _wanted_stats(entries: Array[Dictionary]) -> Dictionary[StringName, float]:
	var plain := LeagueData.base_stats()
	var wanted: Dictionary[StringName, float] = {}
	for stat in plain.stat_names():
		var added := 0.0
		var percent := 0.0
		for entry in entries:
			added += entry.get("add", {}).get(stat, 0.0)
			percent += entry.get("percent", {}).get(stat, 0.0)
		var value: float = float(plain.get(stat)) * (1.0 + percent) + added
		wanted[stat] = roundf(value) if plain.get(stat) is int else value
	return wanted


## 卡片、裝備上寫給玩家看的數字（「血量 +140」「跑速 -3%」）跟實際效果是不是同一個。
func _words_match(entry: Dictionary) -> bool:
	var words := str(entry["name"]) + "".join(PackedStringArray(entry.get("lines", [])))
	var right := true
	for stat: StringName in entry.get("add", {}):
		var value := absf(entry["add"][stat])
		right = right and words.contains(str(roundi(value)) if is_equal_approx(value, roundf(value)) else str(value))
	for stat: StringName in entry.get("percent", {}):
		right = right and words.contains("%d%%" % roundi(absf(entry["percent"][stat]) * 100.0))
	return right


## 每張卡、每件裝備各自改到該改的數字（照 LeagueData 表上寫的），其他的不動。
func _test_cards() -> void:
	var plain := LeagueData.base_stats()
	var config := FighterStats.from_config(Cfg.data)
	var only_hp := plain.max_hp == Cfg.data.one_life_max_hp
	for stat in plain.stat_names():
		only_hp = only_hp and (stat == &"max_hp" or plain.get(stat) == config.get(stat))
	_check(only_hp, "一條命的基本屬性：血量照 GameConfig.one_life_max_hp（%d），其他跟設定檔一樣" % plain.max_hp)
	var entries: Array[Dictionary] = []
	entries.append_array(LeagueData.CARDS)
	entries.append_array(LeagueData.GEAR)
	for entry in entries:
		var id: String = entry["id"]
		var is_card := not LeagueData.card(id).is_empty()
		var stats := LeagueData.player_stats(_ids([id]), _ids([])) if is_card else LeagueData.player_stats(_ids([]), _ids([id]))
		var wanted := _wanted_stats([entry])
		var right := true
		var moved := PackedStringArray()
		for stat in plain.stat_names():
			right = right and absf(float(stats.get(stat)) - wanted[stat]) < 0.001
			if not is_equal_approx(float(stats.get(stat)), float(plain.get(stat))):
				moved.append(stat)
		var listed: Array = entry.get("add", {}).keys() + entry.get("percent", {}).keys()
		_check(right and moved.size() == listed.size(), "%s：只改到表上寫的 %s（實際變了 %s）" % [id, listed, moved])
		_check(_words_match(entry), "%s：寫給玩家看的數字跟實際效果一樣（%s）" % [id, entry["name"]])
	_check(LeagueData.card("hp")["add"][&"max_hp"] > 0.0 and LeagueData.card("heal")["add"][&"kill_heal"] > 0.0, "血量卡真的加血、回血卡真的回血")
	var picked: Array[Dictionary] = [LeagueData.card("hp"), LeagueData.card("hp"), LeagueData.card("speed"), LeagueData.card("speed"), LeagueData.card("speed"), LeagueData.gear("sword_swift")]
	var stacked := LeagueData.player_stats(_ids(["hp", "hp", "speed", "speed", "speed"]), _ids(["sword_swift"]))
	var stacked_wanted := _wanted_stats(picked)
	_check(
		stacked.max_hp == roundi(stacked_wanted[&"max_hp"]) and stacked.max_hp > LeagueData.player_stats(_ids(["hp"]), _ids([])).max_hp and absf(stacked.move_speed - stacked_wanted[&"move_speed"]) < 0.001,
		"同一張拿好幾次會疊加（血 %d、跑速 %.3f）" % [stacked.max_hp, stacked.move_speed],
	)


func _test_offers() -> void:
	var seen: Dictionary[String, int] = {}
	var distinct := true
	for i in 600:
		var offer := LeagueData.draw_offer(_ids([]), _ids([]))
		distinct = distinct and offer.size() == 3 and offer[0] != offer[1] and offer[0] != offer[2] and offer[1] != offer[2]
		for id in offer:
			seen[id] = seen.get(id, 0) + 1
	_check(distinct, "抽 600 次，每次都是三張不同的")
	_check(seen.size() == LeagueData.CARDS.size(), "每張卡都抽得到")
	_check(seen["shock"] < seen["hp"] and seen["double"] < seen["hp"] and seen["chain"] < seen["hp"] and seen["slash_charge"] < seen["hp"], "招式卡、多存一次比較少見（震盪 %d 次、血量 %d 次）" % [seen["shock"], seen["hp"]])
	_check(_offerable("speed", ["speed", "speed"], []) and not _offerable("speed", ["speed", "speed", "speed"], []), "跑速最多三張")
	for id: String in ["shock", "double", "chain", "slash_charge"]:
		_check(not _offerable(id, [id], []), "%s 拿過就不再出現" % id)
	var waits := ["slash_wait", "slash_wait", "slash_wait", "slash_wait"]
	_check(_offerable("slash_wait", waits.slice(0, 1), []) and not _offerable("slash_wait", waits.slice(0, 2), []), "沒選大劍前，少等最多兩張（留 0.2 秒給輕劍）")
	_check(_offerable("slash_wait", waits.slice(0, 1), ["sword_swift"]) and not _offerable("slash_wait", waits.slice(0, 2), ["sword_swift"]), "選了輕劍，少等最多兩張，每張都少滿 0.25 秒")
	_check(_offerable("slash_wait", waits.slice(0, 3), ["sword_heavy"]) and not _offerable("slash_wait", waits, ["sword_heavy"]), "選了重劍，少等可以拿到四張")
	_check(is_equal_approx(LeagueData.player_stats(_ids(waits + waits), _ids(["sword_swift"])).slash_charge_time, 1.2), "跳斬最短等 1.2 秒")


func _offerable(id: String, cards: Array, gear: Array) -> bool:
	return LeagueData.can_offer(LeagueData.card(id), _ids(cards), _ids(gear))


func _test_saves() -> void:
	var path := LeagueProgress.TEST_PATH
	var fresh := LeagueProgress.load_saved()
	_check(fresh.venue == 0 and fresh.wins == 0 and fresh.cards.is_empty() and fresh.notice.is_empty(), "沒有存檔：從頭開始、不報壞檔")
	fresh.record_win()
	var again := LeagueProgress.load_saved()
	_check(again.offered == fresh.offered and again.wins == 1 and again.next_step() == LeagueProgress.Step.CARD, "贏了還沒選就關掉：再開是同樣三張 %s" % [again.offered])
	again.record_win()
	_check(again.offered == fresh.offered and again.wins == 1, "還沒選卡又回報一次贏：不會多算、不會重抽")
	var cases: Dictionary[String, String] = {
		"亂碼": "這不是設定檔 [[[ ===",
		"空的": "",
		"不認得的場地": _save_text({"venue": "\"moon\""}),
		"不認得的卡片": _save_text({"cards": "[\"hp\", \"fly\"]"}),
		"勝場不是數字": _save_text({"wins": "\"很多\""}),
		"三張裡有重複": _save_text({"offered": "[\"hp\", \"hp\", \"heal\"]"}),
		"裝備跟場地對不上": _save_text({"gear": "[\"helmet_wing\"]"}),
		"場地是一串": _save_text({"venue": "[\"pit\", \"wood\"]"}),
		"勝場是一串": _save_text({"wins": "[1, 2]"}),
		"決賽贏了卻沒破關": _save_text({"venue": "\"rome\"", "gear": "[\"sword_heavy\", \"helmet_wing\", \"armor_plate\"]"}),
	}
	for case in cases:
		_clean()
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(cases[case])
		file.close()
		var loaded := LeagueProgress.load_saved()
		var kept := _broken_files()
		_check(
			loaded.venue == 0 and loaded.cards.is_empty() and loaded.offered.is_empty() and loaded.notice == LeagueProgress.NOTICE_BROKEN,
			"壞存檔（%s）：從頭開始，而且會告訴玩家" % case,
		)
		_check(kept.size() == 1 and FileAccess.get_file_as_string("user://" + kept[0]) == cases[case], "壞存檔（%s）：原本那份留著" % case)
		_check(loaded.save() and LeagueProgress.load_saved().notice.is_empty(), "壞存檔（%s）：之後照常能存" % case)


## 2026-12-26 拿掉的「普攻傷害」卡：舊存檔裡有也不算壞檔，換成跳斬傷害，其他進度都在。
func _test_retired_cards() -> void:
	var cases: Dictionary[String, Array] = {
		"手上有兩張": [{"cards": "[\"attack_damage\", \"hp\", \"attack_damage\"]"}, ["slash_damage", "hp", "slash_damage"], []],
		"三張裡有一張": [{"cards": "[\"hp\"]", "offered": "[\"attack_damage\", \"hp\", \"heal\"]"}, ["hp"], ["slash_damage", "hp", "heal"]],
		"三張裡已經有跳斬傷害": [{"cards": "[\"hp\"]", "offered": "[\"slash_damage\", \"attack_damage\", \"heal\"]"}, ["hp"], ["slash_damage", "hp", "heal"]],
	}
	for case in cases:
		_clean()
		var file := FileAccess.open(LeagueProgress.TEST_PATH, FileAccess.WRITE)
		file.store_string(_save_text(cases[case][0]))
		file.close()
		var loaded := LeagueProgress.load_saved()
		_check(loaded.notice.is_empty() and _broken_files().is_empty() and loaded.cards == _ids(cases[case][1]) and loaded.offered == _ids(cases[case][2]), "舊存檔有拿掉的卡（%s）：換成別的卡，進度還在 %s／%s" % [case, loaded.cards, loaded.offered])
		_check(loaded.save() and LeagueProgress.load_saved().cards == loaded.cards, "舊存檔有拿掉的卡（%s）：再存再讀一樣" % case)
	_clean()


## 打倒過的菁英：舊存檔沒有這一欄、這一欄壞掉，其他進度都要在。
func _test_beaten_saves() -> void:
	var cases: Dictionary[String, Array] = {
		"舊存檔沒有這一欄": [_save_text({}), []],
		"有兩個": [_save_text({"beaten": "[\"bull\", \"spin\"]"}), ["bull", "spin"]],
		"不是一串": [_save_text({"beaten": "\"bull\""}), []],
		"是數字": [_save_text({"beaten": "7"}), []],
		"是空值": [_save_text({"beaten": "null"}), []],
		"混到不認得的": [_save_text({"beaten": "[\"bull\", \"dragon\", 3, [\"net\"], null, \"bull\"]"}), ["bull"]],
	}
	for case in cases:
		_clean()
		var file := FileAccess.open(LeagueProgress.TEST_PATH, FileAccess.WRITE)
		file.store_string(cases[case][0])
		file.close()
		var loaded := LeagueProgress.load_saved()
		_check(loaded.beaten == _ids(cases[case][1]), "菁英的勾（%s）：讀到 %s" % [case, loaded.beaten])
		_check(loaded.wins == 1 and loaded.cards == _ids(["hp"]) and loaded.notice.is_empty() and _broken_files().is_empty(), "菁英的勾（%s）：其他進度都在，不當壞檔" % case)
		_check(loaded.save() and LeagueProgress.load_saved().beaten == loaded.beaten, "菁英的勾（%s）：存了再讀一樣" % case)
	var progress := LeagueProgress.load_saved()
	progress.restart()
	_check(progress.beaten == _ids(["bull"]) and LeagueProgress.load_saved().beaten == _ids(["bull"]) and progress.cards.is_empty(), "從頭開始：卡片清掉，菁英的勾留著")


## 難度與要不要菁英放同一個檔，互相不能蓋掉；壞掉就用預設。
func _test_setup_saves() -> void:
	_check(MatchSetup.path_for_run() == MatchSetup.TEST_PATH, "比賽設定：測試用另一個存檔")
	_check(MatchSetup.load_elites() and MatchSetup.load_difficulty() == MatchSetup.Difficulty.NORMAL, "比賽設定：沒有存檔就是普通、有菁英")
	_write_setup("[match]\n\ndifficulty=\"hard\"\n")
	_check(MatchSetup.load_elites() and MatchSetup.load_difficulty() == MatchSetup.Difficulty.HARD, "比賽設定：舊存檔只有難度，菁英當作有")
	_check(MatchSetup.save_elites(false) and not MatchSetup.load_elites() and MatchSetup.load_difficulty() == MatchSetup.Difficulty.HARD, "比賽設定：存菁英不會洗掉難度")
	_check(MatchSetup.save_difficulty(MatchSetup.Difficulty.EASY) and not MatchSetup.load_elites() and MatchSetup.load_difficulty() == MatchSetup.Difficulty.EASY, "比賽設定：存難度不會洗掉菁英")
	for text: String in ["亂碼 [[[ ===", "", "[match]\n\ndifficulty=[1, 2]\nelites=\"maybe\"\n"]:
		_write_setup(text)
		_check(MatchSetup.load_elites() and MatchSetup.load_difficulty() == MatchSetup.Difficulty.NORMAL, "比賽設定壞掉（%s）：用預設" % text.left(6))
		_check(MatchSetup.save_elites(false) and not MatchSetup.load_elites(), "比賽設定壞掉（%s）：之後照常能存" % text.left(6))


func _write_setup(text: String) -> void:
	var file := FileAccess.open(MatchSetup.TEST_PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _save_text(changes: Dictionary) -> String:
	var values := {"version": "1", "venue": "\"pit\"", "wins": "1", "finished": "false", "cards": "[\"hp\"]", "gear": "[]", "offered": "[]", "seen": "[]"}
	values.merge(changes, true)
	var text := "[league]\n"
	for key in values:
		text += "%s=%s\n" % [key, values[key]]
	return text


# ---------- 一路打到破關 ----------

func _test_full_run() -> void:
	LeagueProgress.forget()
	await _open(START_SCENE_PATH)
	var start := get_tree().current_scene as StartScreen
	await _press_hidden(start.league_button, "開始畫面的「進聯賽」")
	var matches := 0
	for venue_index in LeagueData.VENUES.size():
		var venue := LeagueData.VENUES[venue_index]
		await _story(LeagueProgress.STORY_START if venue_index == 0 else venue["id"] as String)
		for win in venue["win_goal"] as int:
			var tag := "%s第 %d 場" % [venue["name"], win + 1]
			var screen := await _league()
			var map := screen.page as LeagueMap
			_check(map != null, "%s：在場地圖上" % tag)
			_check(screen.progress.venue == venue_index and screen.progress.wins == win, "%s：場地與勝場對" % tag)
			_check_badges(map, tag)
			await _press(map.fight_button, "%s的「開打」" % tag)
			var gm := await _match()
			_check_match(gm, venue, LeagueProgress.current(), tag)
			# 每個場地第一場先輸一次，第一個場地再試一次打到一半離開。
			if win == 0:
				if venue_index == 0:
					gm = await _leave_midway(gm)
				gm = await _lose(gm, tag)
				matches += 1
			matches += 1
			await _win(gm, venue_index, win, tag)
	await _story(LeagueProgress.STORY_END)
	var ended := await _league()
	var end_map := ended.page as LeagueMap
	_check(ended.progress.finished and end_map != null and end_map.goal_label.text == "你打贏了整個聯賽", "破關：場地圖寫打贏了")
	_check(ended.progress.cards.size() == 7 and ended.progress.gear.size() == 3, "破關時手上有 7 張卡、3 件裝備")
	LeagueProgress.forget()
	_check(LeagueProgress.current().finished, "破關後關掉再開還是破關")
	await _open(LEAGUE_SCENE_PATH)
	end_map = (await _league()).page as LeagueMap
	_check(_counted == matches, "成就：聯賽的 %d 場都有算（當場驗到 %d 場）" % [matches, _counted])
	_check(LeagueProgress.current().beaten == _ids(["bull", "spin", "net", "wall", "crack"]), "菁英：打倒過的都存著 %s" % [LeagueProgress.current().beaten])
	_check_badges(end_map, "破關後")

	# 從頭開始要再確認一次。
	await _press(end_map.fight_button, "破關後的「從頭開始」")
	_check(end_map.confirm.visible and LeagueProgress.load_saved().finished, "從頭開始：先問一次，還沒清掉")
	await _press(end_map.confirm_no, "「先不要」")
	_check(end_map.board.visible and LeagueProgress.load_saved().finished, "先不要：進度還在")
	await _press(end_map.fight_button, "再按一次「從頭開始」")
	await _press(end_map.confirm_yes, "「全部清掉」")
	await _story(LeagueProgress.STORY_START)
	var saved := LeagueProgress.load_saved()
	_check(saved.venue == 0 and not saved.finished and saved.cards.is_empty() and saved.gear.is_empty(), "全部清掉：從第一個場地重來")
	_check(saved.beaten.size() == 5, "全部清掉：打倒過的菁英還留著")


## 四個場地的菁英都列出來，名字沒被切、整格在畫面裡，打倒過的才有勾。
func _check_badges(map: LeagueMap, tag: String) -> void:
	var wanted := 0
	var right := true
	for venue in LeagueData.VENUES:
		for id: String in venue["elites"]:
			wanted += 1
			var badge := map.elite_badges[id]
			var row := map.venue_rows[venue["id"]].get_global_rect()
			right = right and row.encloses(badge.get_global_rect()) and SafeArea.rect().grow(0.5).encloses(row)
			right = right and badge.name_label.text == EliteData.entry(id)["name"] and badge.name_label.get_minimum_size().x <= EliteBadge.WIDTH
			right = right and badge.icon.texture != null and badge.beaten == (id in LeagueProgress.current().beaten) and badge.beaten == (badge.find_child("Tick", true, false) != null)
	_check(right and map.elite_badges.size() == wanted, "%s：%d 個菁英都列出來，打倒過的才有勾（%d 個）" % [tag, wanted, LeagueProgress.current().beaten.size()])


func _check_match(gm: GameManager, venue: Dictionary, progress: LeagueProgress, tag: String) -> void:
	_check(gm.characters.size() == venue["fighters"] and gm.match_manager.rules.kill_target == venue["kills"] and is_equal_approx(ArenaBounds.radius * 2.0, venue["diameter"]), "%s：人數、殺數、場地大小對" % tag)
	_check(gm.match_manager.max_lives() == 1 and gm.match_manager.rules.kill_target == 0 and is_equal_approx(gm.match_manager.rules.zone_time_scale, venue["zone_pace"]), "%s：每人一條命、沒有殺數目標，縮圈時間照場地表" % tag)
	var foes_right := true
	for foe in gm.characters.slice(1):
		foes_right = foes_right and foe.health.max_hp == roundi(venue["opponent_hp"] * float(EliteData.entry(foe.elite_id).get("hp", 1.0))) and foe.stats.slash_damage == Cfg.data.slash_damage and foe.inventory.list().is_empty()
	_check(foes_right, "%s：對手都是 %d 血，沒吃到玩家的卡" % [tag, venue["opponent_hp"]])
	var wanted := LeagueData.player_stats(progress.cards, progress.gear)
	var same := gm.player.health.max_hp == wanted.max_hp
	for stat in wanted.stat_names():
		same = same and gm.player.stats.get(stat) == wanted.get(stat)
	_check(same, "%s：%d 張卡、%d 件裝備都進到玩家的屬性（血 %d、跳斬 %d）" % [tag, progress.cards.size(), progress.gear.size(), wanted.max_hp, wanted.slash_damage])
	_check(gm.player.health.hp == gm.player.health.max_hp and (not progress.cards.is_empty() or not progress.gear.is_empty() or gm.player.health.max_hp == Cfg.data.one_life_max_hp), "%s：玩家開場滿血，沒卡沒裝備時就是一條命的基本血量" % tag)
	_check(gm.player.inventory.list() == progress.skill_books(), "%s：招式卡開場就在身上" % tag)
	_check(gm._difficulty() == venue["difficulty"], "%s：電腦強度照場地" % tag)
	var helmet := gm.player.visual._skeleton.find_child("Helmet", true, false) as MeshInstance3D
	var own_helmet := progress.gear.size() >= 2 and not ResourceLoader.exists(GearLook.model_path(progress.gear[1]))
	_check(helmet.visible == own_helmet, "%s：頭盔外觀對（%s）" % [tag, "有" if own_helmet else "沒有或換成新的"])
	# 新造型的瘋牛沒有頭盔（牛角長在身上），所以看身上每一件。
	_check(gm.characters[1].visual._meshes.all(func(mesh: MeshInstance3D) -> bool: return mesh.visible), "%s：對手身上的東西都還在" % tag)


func _leave_midway(gm: GameManager) -> GameManager:
	var before := FileAccess.get_file_as_bytes(LeagueProgress.TEST_PATH)
	_take_down(gm, "bull", gm.player)
	_check(gm.player.kills == EliteData.entry("bull")["worth"] and gm.match_manager.shown_kills(gm.player) == 1 and gm.match_manager.is_running(), "打到一半離開：先打倒了瘋牛（給玩家看的打倒數是 1），比賽還在打")
	gm.pause_match()
	gm.pause_menu.home_requested.emit()
	await _until(func() -> bool: return get_tree().current_scene is StartScreen)
	_check(FileAccess.get_file_as_bytes(LeagueProgress.TEST_PATH) == before, "打到一半離開：進度檔沒變，不算輸也不算贏，打倒的菁英也不算")
	await _press_hidden((get_tree().current_scene as StartScreen).league_button, "離開後再進聯賽")
	var screen := await _league()
	_check(screen.page is LeagueMap, "離開後再進來：直接到場地圖，故事不重播")
	await _press((screen.page as LeagueMap).fight_button, "重新「開打」")
	return await _match()


## 輸：玩家自己倒下。這場當下結束、沒有贏家，1.5 秒後跳結算，名次是當時還活著的人數加一，聯賽什麼都不記。
func _lose(gm: GameManager, tag: String) -> GameManager:
	var progress := LeagueProgress.current()
	var venue := progress.venue_data()
	var cards := progress.cards.duplicate()
	var wins := progress.wins
	var old_id := gm.get_instance_id()
	var mm := gm.match_manager
	var took := 0
	if progress.venue == 0:
		_take_down(gm, "bull", gm.characters[2])
	elif progress.venue == 1:
		_take_down(gm, "spin", gm.player)
		took = 1
		_check(not "spin" in LeagueProgress.load_saved().beaten, "%s：打倒陀螺，還沒分出勝負先不存" % tag)
	var left := mm.survivors().size() - 1
	await get_tree().process_frame
	_check_left(gm, left + 1, tag)
	_watch_plays(gm)
	var hitter := mm.survivors()[1]
	gm.player.invuln_left = 0.0
	var down_at := Time.get_ticks_msec()
	gm.player.receive_hit(hitter, gm.player.health.max_hp, Vector3.RIGHT)
	_check(not gm.player.is_alive() and not mm.is_running() and mm.ended_by_player_down, "%s輸了：玩家一倒下這場就結束，不等別人打完" % tag)
	_check(mm.winner == null and not mm.ended_by_finale and mm.survivors().size() == left, "%s輸了：場上還剩 %d 人，沒有贏家、不放決勝特寫" % [tag, left])
	if progress.venue == 0:
		_check(progress.beaten.is_empty() and LeagueProgress.load_saved().beaten.is_empty(), "%s輸了：瘋牛是別人打倒的，不打勾" % tag)
	elif progress.venue == 1:
		_check(LeagueProgress.load_saved().beaten == _ids(["bull", "spin"]), "%s輸了：自己打倒的陀螺照樣打勾，存好了" % tag)
	_check(LeagueProgress.load_saved().wins == wins, "%s輸了：存檔的勝場沒變" % tag)
	await get_tree().process_frame
	_check(not gm.hud._result.visible and gm.camera_rig.target == gm.player, "%s輸了：先看自己倒地，還沒跳結算，鏡頭留在自己身上" % tag)
	await _until(func() -> bool: return gm.hud._result.visible)
	var waited := (Time.get_ticks_msec() - down_at) / 1000.0
	_check(waited > GameHUD.PLAYER_DOWN_RESULT_DELAY - 0.2 and waited < GameHUD.PLAYER_DOWN_RESULT_DELAY + 2.0, "%s輸了：倒下約 %.1f 秒後跳結算（等了 %.2f 秒）" % [tag, GameHUD.PLAYER_DOWN_RESULT_DELAY, waited])
	var result := gm.hud._result
	result.skip()
	_check(result._title.text == "第 %d 名" % (left + 1) and result._reason.text == "你倒下時，場上還剩 %d 人" % left, "%s輸了：結算寫「%s」「%s」" % [tag, result._title.text, result._reason.text])
	_check_places(gm, took, tag + "輸了")
	_check(progress.wins == wins and progress.cards == cards and progress.offered.is_empty(), "%s輸了：勝場、卡片都沒變，也沒有卡可以選" % tag)
	_check(result.again_button.text == "再打一次" and result.home_button.text == "回聯賽", "%s輸了：可以再打一次或回聯賽" % tag)
	await _press(result.again_button, "「再打一次」")
	var next := await _match(old_id)
	_check(
		next.league != null and LeagueProgress.current().venue_data() == venue and LeagueProgress.current().wins == wins and next.characters.size() == venue["fighters"] and next.player.is_alive(),
		"%s輸了：重打的是同一場" % tag,
	)
	return next


## 右上角「還剩 N 人」，舊的擊殺、命數兩顆與左上的排名板不顯示。
func _check_left(gm: GameManager, count: int, tag: String) -> void:
	var left := gm.hud.find_child("LeftLabel", true, false) as Label
	var hidden := true
	for old: String in ["KillsLabel", "LivesLabel", "Ranking"]:
		hidden = hidden and not (gm.hud.find_child(old, true, false) as Control).is_visible_in_tree()
	_check(left != null and left.text == GameHUD.LEFT_TEXT % count and gm.match_manager.survivors().size() == count, "%s：右上角寫「%s」" % [tag, left.text])
	_check(hidden, "%s：擊殺、命數、排名板都不顯示" % tag)


## 結算的名次表：一條命時沒有「倒下」欄；自己那一行的「打倒」是親手打倒幾個人（打倒菁英也只算 1）。
func _check_places(gm: GameManager, took: int, tag: String) -> void:
	var table := gm.hud._result._column.find_child("Places", true, false)
	var head := PackedStringArray()
	for cell in table.get_child(0).get_children():
		if cell is Label:
			head.append((cell as Label).text)
	_check(head == PackedStringArray(["這場名次", "打倒"]), "%s：名次表只有「打倒」，沒有「倒下」欄 %s" % [tag, head])
	var cells := PackedStringArray()
	var row := table.find_child("Place_%s" % gm.player.name, true, false)
	if row != null:
		for cell in row.get_children():
			if cell is Label:
				cells.append((cell as Label).text)
	var place := gm.hud._result._ranking.find(gm.player) + 1
	_check(
		cells.size() == 3 and cells[0] == str(place) and cells[2] == str(took) and gm.player.takedowns == took and gm.match_manager.shown_kills(gm.player) == took,
		"%s：自己那一行寫第 %d 名、打倒 %d 個（算殺數的話是 %d）%s" % [tag, place, took, gm.player.kills, cells],
	)


## 把場上的人打倒到只剩玩家與 keep（都算 keep 打倒的，不算玩家的）。
func _clear_field(gm: GameManager, keep: SlimeCharacter) -> void:
	for character in gm.characters:
		if character == gm.player or character == keep or not character.is_alive():
			continue
		character.invuln_left = 0.0
		character.receive_hit(keep, character.health.max_hp, Vector3.RIGHT)


## 贏：別人都倒下、只剩玩家。最後一個是玩家親手打倒的，放決勝特寫，聯賽記一勝。
func _win(gm: GameManager, venue_index: int, win: int, tag: String) -> void:
	var progress := LeagueProgress.current()
	var mm := gm.match_manager
	gm.safe_zone.lethal = false
	var victim := gm.characters[1]
	_clear_field(gm, victim)
	await get_tree().process_frame
	_check(mm.is_running() and mm.survivors().size() == 2 and mm.survivors().has(victim) and LeagueProgress.load_saved().wins == win, "%s：打到剩兩個人，還沒分出勝負、還沒記勝場" % tag)
	_check_left(gm, 2, tag)
	# 真的打倒最後一個人來分勝負：決勝特寫一開始就要記好。
	victim.invuln_left = 0.0
	_watch_plays(gm)
	victim.receive_hit(gm.player, victim.health.max_hp, Vector3.RIGHT)
	_check(not mm.is_running() and mm.winner == gm.player and mm.ended_by_finale and not mm.ended_by_player_down, "%s贏了：只剩玩家一個人，他贏，放決勝特寫" % tag)
	_check(victim.elite_id in LeagueProgress.load_saved().beaten, "%s贏了：最後一擊打倒的%s也打勾，特寫沒播完就存好" % [tag, EliteData.entry(victim.elite_id)["name"]])
	var is_final := venue_index == LeagueData.VENUES.size() - 1
	var saved := LeagueProgress.load_saved()
	_check(saved.wins == win + 1 and saved.finished == is_final, "%s贏了：特寫還沒播完就已經存好" % tag)
	_check(saved.offered.size() == (0 if is_final else 3), "%s贏了：%s" % [tag, "決賽直接接結局，不給卡" if is_final else "給三張卡"])
	await _until(func() -> bool: return gm.hud._result.visible)
	var result := gm.hud._result
	result.skip()
	_check(progress.wins == win + 1, "%s贏了：只算一場" % tag)
	_check(result._title.text == "你贏了！" and result._reason.text == "最後只剩你還站著", "%s贏了：結算寫「%s」「%s」" % [tag, result._title.text, result._reason.text])
	_check(gm.player.kills == victim.kill_worth and victim.kill_worth > 1, "%s贏了：打倒的是菁英（照殺數算是 %d）" % [tag, gm.player.kills])
	_check_places(gm, 1, tag + "贏了")
	_check(result.again_button.text == ("看結局" if is_final else "去選一張卡"), "%s贏了：大按鈕是「%s」" % [tag, result.again_button.text])
	if not is_final and win == 0 and venue_index < 2:
		# 還沒選就關掉遊戲：從開始畫面再進來要補選，同樣三張。
		LeagueProgress.forget()
		await _press(result.home_button, "贏了之後先「回主畫面」")
		await _until(func() -> bool: return get_tree().current_scene is StartScreen)
		await _press_hidden((get_tree().current_scene as StartScreen).league_button, "再進聯賽")
	else:
		await _press(result.again_button, "贏了之後的大按鈕")
	if is_final:
		return
	var screen := await _league()
	var pick := screen.page as LeaguePick
	_check(pick != null and _ids(pick.option_buttons.keys()) == saved.offered, "%s贏了：要選的就是存好的那三張" % tag)
	var id := saved.offered[win % 3]
	_check(not pick.confirm_button.visible, "%s：還沒點卡之前沒有「就選這個」" % tag)
	await _press(pick.option_buttons[saved.offered[2]], "先點第三張看看")
	await _press(pick.option_buttons[id], "改點 %s" % id)
	_check(LeagueProgress.load_saved().offered.size() == 3, "%s：只點卡還不算選" % tag)
	await _press(pick.confirm_button, "「就選這個」")
	_check(LeagueProgress.load_saved().cards.back() == id, "%s：選到的卡存好了（%s）" % [tag, id])
	if win + 1 < (LeagueData.VENUES[venue_index]["win_goal"] as int):
		return
	# 升級：先關掉一次再進來，還是要選裝備。
	LeagueProgress.forget()
	await _open(LEAGUE_SCENE_PATH)
	screen = await _league()
	pick = screen.page as LeaguePick
	var choices := LeagueData.gear_choices(LeagueData.SLOTS[venue_index])
	_check(pick != null and pick.option_buttons.size() == 2 and pick.option_buttons.has(choices[0]["id"]), "%s：升級了，兩件%s選一件" % [tag, LeagueData.SLOT_NAMES[LeagueData.SLOTS[venue_index]]])
	var gear_id: String = choices[venue_index % 2]["id"]
	await _press(pick.option_buttons[gear_id], "點 %s" % gear_id)
	await _press(pick.confirm_button, "「就選這個」（裝備）")
	saved = LeagueProgress.load_saved()
	_check(saved.venue == venue_index + 1 and saved.wins == 0 and saved.gear.back() == gear_id, "%s：換到下一個場地，裝備存好了（%s）" % [tag, gear_id])


func _take_down(gm: GameManager, id: String, by: SlimeCharacter) -> void:
	for character in gm.characters:
		if character.elite_id == id:
			character.invuln_left = 0.0
			character.receive_hit(by, character.health.max_hp, Vector3.RIGHT)
			_check(not character.is_alive(), "打倒了%s" % character.display_name)
			return
	_check(false, "場上沒有 %s" % id)


## 接在成就之後（同一個訊號，後接的後收到）：分出勝負的那一刻就看有沒有多一場、有沒有存進檔案。
func _watch_plays(gm: GameManager) -> void:
	var tracker := gm.achievements
	var before := tracker.progress.plays
	if _last_plays >= 0 and before != _last_plays:
		print("[leaguetest] 注意：成就的測試存檔在兩場之間被動過（%d → %d），有別的 Godot 在用同一個檔" % [_last_plays, before])
	gm.match_manager.match_ended.connect(func(_winner: SlimeCharacter) -> void:
		_last_plays = tracker.progress.plays
		if _last_plays == before + 1 and AchievementProgress.load_saved().plays == _last_plays:
			_counted += 1
	)


func _story(id: String) -> void:
	await _until(func() -> bool: return get_tree().current_scene is LeagueScreen and get_tree().current_scene.page is LeagueStory)
	var story := (get_tree().current_scene as LeagueScreen).page as LeagueStory if get_tree().current_scene is LeagueScreen else null
	_check(story != null and story.story == id, "放故事：%s" % id)
	if story != null:
		await _press(story.next_button, "故事的「繼續」")


# ---------- 招式卡 ----------

## 這一段用測試專用的多條命（正式的聯賽一條命，倒下就結束，沒有復活）：招式卡死掉、復活都不會掉。
func _test_books() -> void:
	var progress := LeagueProgress.current()
	progress.cards = _ids(["shock", "chain"])
	progress.save()
	LeagueProgress.playing = true
	var rules := progress.match_rules()
	rules.lives = 3
	MatchRules.next = rules
	await _open(MAIN_SCENE_PATH)
	var gm := await _match()
	var bag := gm.player.inventory
	_check(bag.has_book(SkillBook.Type.SHOCK) and bag.has_book(SkillBook.Type.CHAIN), "招式卡開場就有")
	_check(not bag.add(SkillBook.Type.SHOCK), "已經有落地震盪：場上的同一本撿不起來，留給別人")
	_check(bag.add(SkillBook.Type.DOUBLE) and bag.list().size() == 3, "不同的書照樣撿得到")
	gm.player.invuln_left = 0.0
	gm.player.receive_hit(gm.characters[1], gm.player.health.max_hp, Vector3.RIGHT)
	_check(not gm.player.is_alive() and bag.list() == progress.skill_books(), "死掉：撿來的書沒了，招式卡還在")
	_check(gm.match_manager.max_lives() == 3 and gm.match_manager.is_running(), "多條命（測試用）：玩家還有命，倒下一次比賽不結束")
	await _until(func() -> bool: return gm.player.is_alive())
	_check(gm.player.is_alive() and bag.has_book(SkillBook.Type.SHOCK) and bag.has_book(SkillBook.Type.CHAIN), "復活後招式卡照樣有")
	# 招式卡真的有作用：跳斬打中的人被加了長暈眩，打倒人之後有一次免等的跳斬。
	var foe := gm.characters[2]
	foe.invuln_left = 0.0
	foe.respawn(gm.player.global_position + Vector3(1.0, 0.0, 0.0))
	foe.invuln_left = 0.0
	DamageSystem.circle_attack(gm.player, foe.global_position, 1.0, 1)
	_check(is_equal_approx(foe._knockback_stun, Cfg.data.shock_stun_time), "復活後的跳斬還有落地震盪")
	_check(gm.hud._book_icons.size() >= 3 and gm.player.inventory.list().size() == 2, "招式卡列在跳斬鈕上面那一排")


# ---------- 單場練習 ----------

func _test_practice() -> void:
	var progress := LeagueProgress.current()
	progress.cards = _ids(["hp", "slash_damage", "double"])
	progress.gear = _ids(["sword_heavy"])
	progress.venue = 1
	progress.save()
	for venue in LeagueData.VENUES:
		await _open(START_SCENE_PATH)
		var before := FileAccess.get_file_as_bytes(LeagueProgress.TEST_PATH)
		var start := get_tree().current_scene as StartScreen
		await _press_hidden(start.practice_button, "「單場練習」")
		await _press(start.fighter_buttons[venue["fighters"]], "%d 人" % venue["fighters"])
		await _press(start.start_button, "練習的「開始」")
		var gm := await _match()
		var tag := "單場練習 %d 人" % venue["fighters"]
		var plain := LeagueData.base_stats()
		var clean := gm.league == null and gm.player.inventory.list().is_empty()
		for character in gm.characters:
			# 菁英的血、體型本來就不一樣（EliteTest 在查）。
			if not character.elite_id.is_empty():
				continue
			for stat in plain.stat_names():
				clean = clean and character.stats.get(stat) == plain.get(stat)
		_check(clean, "%s：沒吃聯賽的卡片與裝備，一般人都是基本數字" % tag)
		_check(gm.characters.size() == venue["fighters"] and gm.match_manager.rules.kill_target == venue["kills"], "%s：人數與殺數對" % tag)
		_check(
			gm.match_manager.max_lives() == 1 and gm.player.health.max_hp == Cfg.data.one_life_max_hp and gm.characters[-1].health.max_hp == Cfg.data.one_life_max_hp,
			"%s：也是一條命，玩家與一般對手都是一條命的基本血量（%d）" % [tag, gm.player.health.max_hp],
		)
		_check(_elite_ids(gm) == _ids(venue["elites"]), "%s：預設有菁英 %s" % [tag, _elite_ids(gm)])
		_take_down(gm, venue["elites"][0], gm.player)
		_check(gm.match_manager.is_running(), "%s：打倒菁英不會直接贏" % tag)
		_watch_plays(gm)
		var counted := _counted
		var last := gm.characters[-1]
		_clear_field(gm, last)
		last.invuln_left = 0.0
		last.receive_hit(gm.player, last.health.max_hp, Vector3.RIGHT)
		_check(gm.match_manager.winner == gm.player, "%s：只剩自己就贏" % tag)
		await _until(func() -> bool: return gm.hud._result.visible)
		gm.hud._result.skip()
		_check_places(gm, 2, tag)
		_check(gm.hud._result.again_button.text == "再來一局" and not gm.hud._result._league_line.visible, "%s：結算是一般的" % tag)
		_check(FileAccess.get_file_as_bytes(LeagueProgress.TEST_PATH) == before, "%s：贏了不算聯賽的場次，打倒的菁英也不打勾" % tag)
		_check(_counted == counted + 1, "%s：成就照樣累計" % tag)


## 關掉菁英：那一場一個都沒有、人數不變、下次打開還記得；聯賽照樣有。
func _test_practice_elites() -> void:
	for venue in LeagueData.VENUES:
		await _open(START_SCENE_PATH)
		var start := get_tree().current_scene as StartScreen
		await _press_hidden(start.practice_button, "「單場練習」")
		_check(start._elites == (venue == LeagueData.VENUES[0]), "練習的菁英選項：%s" % ("一開始是有" if venue == LeagueData.VENUES[0] else "重開畫面還是上次選的沒有"))
		if venue == LeagueData.VENUES[0]:
			await _press(start.elite_buttons[false], "菁英「沒有」")
			_check(not MatchSetup.load_elites(), "練習的菁英選項：點「沒有」就存好")
		await _press(start.fighter_buttons[venue["fighters"]], "%d 人" % venue["fighters"])
		await _press(start.start_button, "練習的「開始」")
		var gm := await _match()
		_check(_elite_ids(gm).is_empty() and gm.characters.size() == venue["fighters"] and gm.match_manager.rules.kill_target == venue["kills"], "練習 %d 人、不要菁英：一個都沒有，人數不變" % venue["fighters"])
	LeagueProgress.current().mark_story_seen(LeagueProgress.current().pending_story())
	await _open(LEAGUE_SCENE_PATH)
	var map := (await _league()).page as LeagueMap
	await _press(map.fight_button, "練習關掉菁英後的「開打」")
	_check(_elite_ids(await _match()) == _ids(LeagueProgress.current().venue_data()["elites"]), "練習關掉菁英，聯賽照樣有")
	await _open(START_SCENE_PATH)
	var again := get_tree().current_scene as StartScreen
	await _press_hidden(again.practice_button, "「單場練習」")
	await _press(again.elite_buttons[true], "菁英「有」")
	await _press(again.start_button, "練習的「開始」")
	_check(MatchSetup.load_elites() and _elite_ids(await _match()) == _ids(["bull"]), "練習：改回「有」，菁英就回來")


func _elite_ids(gm: GameManager) -> Array[String]:
	var ids: Array[String] = []
	for character in gm.characters:
		if not character.elite_id.is_empty():
			ids.append(character.elite_id)
	return ids


# ---------- 工具 ----------

func _open(path: String) -> void:
	var old_id := get_tree().current_scene.get_instance_id() if get_tree().current_scene != null else 0
	get_tree().change_scene_to_file(path)
	await _until(func() -> bool:
		var scene := get_tree().current_scene
		return scene != null and scene.get_instance_id() != old_id and scene.is_node_ready()
	)


func _league() -> LeagueScreen:
	await _until(func() -> bool: return get_tree().current_scene is LeagueScreen and get_tree().current_scene.page != null)
	await get_tree().process_frame
	return get_tree().current_scene as LeagueScreen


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


## 按之前先確認這顆按鈕真的看得到、在安全區裡、夠高（2532×1170 的 88 像素 = 畫布 54.2）。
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


func _config_print() -> String:
	var text := ""
	for property in Cfg.data.get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and property["name"] != "arena_half_size":
			text += "%s=%s\n" % [property["name"], Cfg.data.get(property["name"])]
	return text


func _broken_files() -> Array[String]:
	return _ids(Array(DirAccess.get_files_at("user://")).filter(func(file: String) -> bool:
		return file.begins_with(LeagueProgress.TEST_PATH.get_file() + LeagueProgress.BROKEN_SUFFIX)
	))


## 只清測試用的檔。
func _clean() -> void:
	for file in _broken_files() + _ids([LeagueProgress.TEST_PATH.get_file(), MatchSetup.TEST_PATH.get_file()]):
		if FileAccess.file_exists("user://" + file):
			DirAccess.remove_absolute("user://" + file)


func _check(ok: bool, what: String) -> void:
	if ok:
		_passes += 1
		print("[leaguetest] PASS %s" % what)
	else:
		_failures.append(what)
		print("[leaguetest] FAIL: %s" % what)
