extends Node
## 成就測試（正常遊玩不會載入）：判定、存檔、真的一場裡只算自己的。可以 headless。
## 用法：godot --headless --path . res://scenes/debug/AchievementTest.tscn -- --achievementtest
##       一定要有 --achievementtest，沒有就不跑（那樣會寫到真的存檔）。

const FLAG := "--achievementtest"
const MATCH_SCENE_PATH := "res://scenes/main/Main.tscn"
const FILE := "user://achievement_test.cfg"
## 每個成就：剛好拿得到的那一場、差一點拿不到的那一場（跟 BASE 不同的欄位）。數字寫死在這裡，門檻被改到就會抓到。
const BASE := {
	"won": false, "time_left": 30.0, "deaths": 3, "slashes": 9, "hits": 0, "best_hit": 1, "crashes": 0,
	"flight": 0.0, "best_streak": 0, "reached_rome": false, "freed": false, "bosses": 0,
}
## "before" 是這一場之前的累積（plays、win_streak、bosses）。
const CASES := {
	"hold": [{"won": true}, {"won": false}],
	"three": [{"won": true, "before": {"win_streak": 2}}, {"won": true, "before": {"win_streak": 1}}],
	"rome": [{"reached_rome": true}, {"won": true}],
	"free": [{"won": true, "reached_rome": true, "freed": true}, {"won": true, "reached_rome": true}],
	"two": [{"best_hit": 2}, {"best_hit": 1}],
	"crash": [{"crashes": 1}, {"crashes": 0}],
	"four": [{"won": true, "bosses": 4}, {"won": true, "bosses": 3}],
	"fly": [{"flight": 80.0}, {"flight": 79.9}],
	"miss": [{"slashes": 10}, {"slashes": 10, "hits": 1}],
	"again": [{"before": {"plays": 49}}, {"before": {"plays": 48}}],
}

var _passes := 0
var _failures: Array[String] = []
var _real_save := PackedByteArray()


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("成就測試要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	_real_save = _bytes(AchievementProgress.SAVE_PATH)
	# 換場景時不跟著不見。
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	_test_rules()
	_test_nearest()
	_test_save()
	await _test_match()
	await _test_one_life()
	_remove(FILE)
	_remove(FILE + AchievementProgress.BROKEN_SUFFIX)
	_remove(AchievementProgress.TEST_PATH)
	_check(_bytes(AchievementProgress.SAVE_PATH) == _real_save, "真的存檔一個位元組都沒動")
	print("[achievementtest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures.size()])
	for failure in _failures:
		print("[achievementtest] FAIL: %s" % failure)
	get_tree().quit(1 if not _failures.is_empty() else 0)


# ---------- 判定 ----------

func _test_rules() -> void:
	_check(Achievements.LIST.size() == 10 and CASES.size() == 10, "清單 10 個，每個都有測試")
	for entry in Achievements.LIST:
		var id: String = entry["id"]
		var pair: Array = CASES[id]
		var progress := AchievementProgress.new()
		_check(id in _play(progress, pair[0]), "%s：剛好到就拿得到" % entry["name"])
		_check(not id in _play(progress, pair[0]), "%s：拿過不會再發一次" % entry["name"])
		_check(not id in _play(AchievementProgress.new(), pair[1]), "%s：差一點拿不到" % entry["name"])
		# 說明裡的數字跟門檻要一樣。
		if int(entry["goal"]) >= 3:
			_check(str(entry["desc"]).contains(str(entry["goal"])), "%s：說明寫的數字跟門檻一樣（%s）" % [entry["name"], entry["desc"]])
	_check(not "three" in _play_all([{"won": true}, {"won": true}, {"won": false}, {"won": true}]), "連贏中間輸一場就重算")
	_check("three" in _play_all([{"won": true}, {"won": true}, {"won": true}]), "連贏三場真的打三場拿得到")
	for losing: Dictionary in [{"time_left": 5.0}, {"deaths": 0}]:
		_check(_play(AchievementProgress.new(), losing).is_empty(), "輸的時候不發要贏才有的：%s" % losing)
	# 拿掉的三個（壓線、一次都沒死、五連殺）：清單裡沒有，條件到了也不發。
	var old_ids := ["clock", "alive", "five"]
	_check(old_ids.all(func(id: String) -> bool: return Achievements.find(id).is_empty()), "壓線、一次都沒死、五連殺不在清單裡了")
	var old_run := _play(AchievementProgress.new(), {"won": true, "time_left": 3.0, "deaths": 0, "best_streak": 5})
	_check(old_run == ["hold"], "舊三個的條件到了也不發，只發「撐住了」（%s）" % [old_run])
	# 四個都打倒：一個一個累積，只會變多；成就頁寫得出幾個／4。
	var hunter := AchievementProgress.new()
	_play(hunter, {"won": true, "bosses": 2})
	_play(hunter, {"bosses": 0})
	var four := Achievements.find("four")
	_check(hunter.bosses == 2 and Achievements.shows_progress(hunter, four) and Achievements.amount(hunter, four) == 2, "四個都打倒：打倒過 2 個記著，別的玩法打一場不會歸零，進度是 2／4")
	_check("four" in _play(hunter, {"won": true, "bosses": 4}) and not Achievements.shows_progress(hunter, four), "四個都打倒：第 4 個打倒就拿到")


func _test_nearest() -> void:
	var progress := AchievementProgress.new()
	_check(Achievements.nearest(progress, 3).is_empty(), "什麼都還沒開始：沒有「快拿到了」")
	progress.plays = 46
	progress.win_streak = 1
	_check(_ids(Achievements.nearest(progress, 3)) == ["again", "three"], "「快拿到了」照完成比例排")
	_check(_ids(Achievements.nearest(progress, 1)) == ["again"], "只要一個就只列最接近的")
	progress.unlock("again")
	_check(_ids(Achievements.nearest(progress, 1)) == ["three"], "拿到的不會再列")


## 打一場，回傳這一場拿到的 id。
func _play(progress: AchievementProgress, changes: Dictionary) -> Array:
	var run := BASE.duplicate()
	run.merge(changes, true)
	for key: String in changes.get("before", {}):
		progress.set(key, changes["before"][key])
	progress.add_run(run)
	return _ids(Achievements.check(progress, run))


func _play_all(runs: Array) -> Array:
	var progress := AchievementProgress.new()
	var all := []
	for run: Dictionary in runs:
		all.append_array(_play(progress, run))
	return all


func _ids(entries: Array[Dictionary]) -> Array:
	return entries.map(func(entry: Dictionary) -> String: return entry["id"])


# ---------- 存檔 ----------

func _test_save() -> void:
	_check(AchievementProgress.path_for_run() == AchievementProgress.TEST_PATH, "測試用的是另一個存檔")
	_remove(FILE)
	var progress := AchievementProgress.load_saved(FILE)
	_check(progress.plays == 0 and progress.got_count() == 0, "沒有存檔（舊版上來的）：從 0 開始")
	_play(progress, {"won": true})
	_check(progress.save(), "存得進去")
	var again := AchievementProgress.load_saved(FILE)
	_check(
		again.plays == 1 and again.win_streak == 1 and again.has("hold") and again.is_unseen("hold"),
		"存了再讀回來一樣",
	)
	again.bosses = 3
	again.save()
	_check(AchievementProgress.load_saved(FILE).bosses == 3, "打倒過幾個頭目存得住")
	# 舊版的存檔：沒有 bosses 那一欄，還留著拿掉的三個成就。
	_write('[totals]\nplays=7\nwin_streak=2\n[got]\nhold=true\nclock=true\nalive=true\nfive=true\n[unseen]\nalive=true\n')
	var old := AchievementProgress.load_saved(FILE)
	_check(old.plays == 7 and old.win_streak == 2 and old.bosses == 0 and old.has("hold") and old.got_count() == 1 and not old.has_unseen(), "舊存檔：場數與連贏留著，沒有的欄位當 0，拿掉的三個成就跳過不算")
	_check(old.save() and AchievementProgress.load_saved(FILE).plays == 7, "舊存檔讀進來之後照常能存")
	again.mark_all_seen()
	again.save()
	_check(not AchievementProgress.load_saved(FILE).has_unseen(), "看過的小紅點存得住")
	# 壞掉的檔。引擎這時會印錯誤，是預期的。
	for text: String in ["\u0001\u0002壞掉", "[totals\nplays=", ""]:
		_write(text)
		var broken := AchievementProgress.load_saved(FILE)
		_check(broken.plays == 0 and broken.got_count() == 0 and broken.save(), "存檔壞掉不會當機，也還存得進去（%s）" % text.c_escape())
	_write('[totals]\nplays="很多"\nwin_streak=-5\n[got]\nhold=true\ntwo="yes"\n沒有這個=true\n')
	var odd := AchievementProgress.load_saved(FILE)
	_check(odd.plays == 0 and odd.win_streak == 0, "數字不合理的欄位當作 0")
	_check(odd.has("hold") and not odd.has("two") and odd.got_count() == 1, "同一份檔裡好的成就留著，奇怪的不收")


# ---------- 真的一場 ----------

## 照 rules 開一場，電腦關掉。
func _open(rules: MatchRules) -> GameManager:
	var old_id := get_tree().current_scene.get_instance_id() if get_tree().current_scene != null else 0
	MatchRules.next = rules
	get_tree().change_scene_to_file(MATCH_SCENE_PATH)
	await _until(func() -> bool: return get_tree().current_scene is GameManager and get_tree().current_scene.get_instance_id() != old_id)
	await _frames(5)
	var gm := get_tree().current_scene as GameManager
	gm.safe_zone.lethal = false
	for character in gm.characters:
		for child in character.get_children():
			if child is AIController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	return gm


## 這一場用測試專用的設定（5 條命、先拿 6 殺贏）：同一個人要反覆打倒、復活來數連殺。
func _test_match() -> void:
	_remove(AchievementProgress.TEST_PATH)
	var gm := await _open(MatchRules.create(4, 6, Cfg.data.arena_diameter, 5))
	var me := gm.player
	var a := gm.characters[1]
	var b := gm.characters[2]
	var stats := gm.achievement_stats
	stats.reset()

	# 電腦對電腦做一輪：全部不能算到自己頭上。
	GameEvents.slash_landed.emit(a, Vector3.ZERO, [b, gm.characters[3]], 0)
	_ready_all(gm)
	b.receive_hit(a, 1, Vector3.RIGHT)
	b.receive_crash(a, gm.characters[3], Vector3.RIGHT, 1)
	await _wait(0.8)
	_ready_all(gm)
	for i in 5:
		if i > 0:
			_ready_all(gm)
		b.receive_hit(a, Cfg.data.max_hp, Vector3.RIGHT)
		await _frames(2)
	var mine := stats.run_of(me)
	var theirs := stats.run_of(a)
	_check(theirs["best_hit"] == 2 and theirs["crashes"] == 1 and theirs["best_streak"] == 5, "電腦自己那一份有記到（%s）" % theirs)
	var clean: bool = mine["best_hit"] == 0 and mine["crashes"] == 0 and mine["best_streak"] == 0 and mine["flight"] == 0.0
	clean = clean and mine["slashes"] == 0
	_check(clean, "電腦做的事沒有算到自己頭上")
	_check(stats.run_of(b)["flight"] > 0.5, "被打飛的距離有量到（%.1f 公尺）" % stats.run_of(b)["flight"])

	# 換自己來一輪。
	stats.reset()
	await _wait(0.2)
	_ready_all(gm)
	for i in 5:
		_ready_all(gm)
		b.receive_hit(me, Cfg.data.max_hp, Vector3.RIGHT)
	_check(stats.run_of(me)["best_streak"] == 5, "五連殺數得到")
	GameEvents.slash_landed.emit(me, Vector3.ZERO, [a, b], 0)
	GameEvents.slash_landed.emit(me, Vector3.ZERO, [], 0)
	b.receive_crash(me, a, Vector3.RIGHT, 1)
	var run := stats.run_of(me)
	_check(run["best_hit"] == 2 and run["crashes"] == 1 and run["hits"] == 1, "自己的一石二鳥、撞成一團有記到")

	# 分出勝負（測試用的殺數目標：差一殺時再打倒一個）：馬上存檔，而且只發一次。
	_ready_all(gm)
	me.kills = gm.match_manager.rules.kill_target - 1
	b.receive_hit(me, Cfg.data.max_hp, Vector3.RIGHT)
	_check(gm.achievements.fresh.is_empty(), "決勝特寫播完才算一場")
	await _until(func() -> bool: return gm.achievements.progress.plays > 0)
	var fresh := _ids(gm.achievements.fresh)
	_check("hold" in fresh and "two" in fresh and "crash" in fresh, "打完一場發出成就（%s）" % "、".join(fresh))
	var saved := AchievementProgress.load_saved()
	_check(saved.plays == 1 and saved.has("hold") and saved.is_unseen("hold"), "還沒看結算就已經存好了")


## 正式規則（一條命）：自己倒下算打完一場、沒贏（連贏中斷）；別人都倒下只剩自己算贏。
func _test_one_life() -> void:
	var gm := await _open(MatchRules.create(4, 0, Cfg.data.arena_diameter, 1))
	var before := gm.achievements.progress.plays
	_check(before == 1 and gm.achievements.progress.win_streak == 1, "一條命：上一場贏的有接著算（%d 場、連贏 %d）" % [before, gm.achievements.progress.win_streak])
	gm.player.invuln_left = 0.0
	gm.player.receive_hit(gm.characters[1], gm.player.health.max_hp, Vector3.RIGHT)
	var progress := gm.achievements.progress
	_check(not gm.match_manager.is_running() and progress.plays == before + 1 and progress.win_streak == 0, "一條命：自己倒下的那一刻就算打完一場，沒贏、連贏中斷")
	_check(not "hold" in _ids(gm.achievements.fresh), "一條命：輸了不發要贏才有的成就")
	var saved := AchievementProgress.load_saved()
	_check(saved.plays == before + 1 and saved.win_streak == 0, "一條命：輸的那一場馬上存好")

	gm = await _open(MatchRules.create(4, 0, Cfg.data.arena_diameter, 1))
	var last := gm.characters[1]
	for character in gm.characters.slice(2):
		character.invuln_left = 0.0
		character.receive_hit(last, character.health.max_hp, Vector3.RIGHT)
	_check(gm.match_manager.is_running() and gm.achievements.progress.plays == before + 1, "一條命：還剩兩個人，還沒算一場")
	last.invuln_left = 0.0
	last.receive_hit(gm.player, last.health.max_hp, Vector3.RIGHT)
	_check(gm.match_manager.winner == gm.player and gm.achievements.fresh.is_empty(), "一條命：只剩自己就贏，決勝特寫播完才算一場")
	await _until(func() -> bool: return gm.achievements.progress.plays > before + 1)
	saved = AchievementProgress.load_saved()
	_check(saved.plays == before + 2 and saved.win_streak == 1 and saved.has("hold"), "一條命：贏了算一場、連贏 1，「撐住了」有拿到")
	_check(not saved.has("rome") and not saved.has("free") and saved.bosses == 0, "不是「打進羅馬」的場次：到羅馬了、自由了不會發，頭目數不動")


## 全部站好、滿血、不無敵，可以馬上再打。
func _ready_all(gm: GameManager) -> void:
	for i in gm.characters.size():
		var character := gm.characters[i]
		character.respawn(Vector3(-4.5 + 3.0 * i, 0.0, 0.0))
		character.invuln_left = 0.0


# ---------- 工具 ----------

func _bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()


func _write(text: String) -> void:
	var file := FileAccess.open(FILE, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(condition: Callable) -> void:
	var deadline := Time.get_ticks_msec() + 15000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		_passes += 1
	else:
		_failures.append(label)
	print("[achievementtest] %s: %s" % ["PASS" if condition else "FAIL", label])
