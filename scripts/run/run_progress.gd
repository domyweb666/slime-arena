class_name RunProgress
extends RefCounted
## 「打進羅馬」這一趟走到哪：走過的站、現在的血、手上的牌、待選的三張、頭盔。存在 user://run.cfg，讀寫只在這支。
## 每走一步就存。打到一半把 App 整個關掉：存的還是進場前的血，回來只能重打那一場。
## 從暫停選單走不會這樣：「整趟重來」是 start_again()，「放棄這趟」照倒下記（GameManager、RunMatch.give_up）。
## 存檔壞掉的處理跟 CareerProgress 一樣：大聲報錯、壞的那份另外留著、從頭開始；搬不走就不再存。

## MAP 看路線圖選站；FIGHT 正在打（或打到一半離開，要重打 station）；PICK 贏了還沒選牌；RESULT 這一趟結束。
enum State { MAP, FIGHT, PICK, RESULT }

const SAVE_PATH := "user://run.cfg"
const TEST_PATH := "user://run_test.cfg"
const BROKEN_SUFFIX := ".broken"
const TEMP_SUFFIX := ".tmp"
const SECTION := "run"
const VERSION := 1
## 超過這個數字只可能是檔案被改過或壞掉。
const NUMBER_MAX := 1000000

const NOTICE_BROKEN := "之前的進度檔壞了，已經另外留了一份。這次從頭開始。"
const NOTICE_BLOCKED := "之前的進度檔壞了，也搬不走，所以這次的進度不會存下來。"
const NOTICE_SAVE_FAILED := "進度沒有存成功，關掉遊戲就會不見。"

## 現在這一場是不是「打進羅馬」。
static var playing := false
static var _current: RunProgress

## 這一趟的亂數種子：抽牌照它算，關掉重開也抽到一樣的。
var run_seed := 1
var state := State.MAP
## 走過的站，照順序。
var path: Array[StringName] = []
## 正在打的站；state 是 FIGHT 才有。
var station := &""
var hp := 0
## 手上的牌、待選的三張（state 是 PICK 才有）。
var perks: Array[StringName] = []
var offer: Array[StringName] = []
## 這一趟拿到幾個頭盔、這一趟打倒幾個人、從以前到現在總共幾個頭盔（一趟結束也留著）。
var helmets := 0
var takedowns := 0
var helmets_total := 0
## 走完幾趟（輸贏都算）；最近結束的那一趟有沒有贏。
var runs := 0
var won := false
## 要讓玩家知道的事（壞檔、存不進去），沒事是空的。
var notice := ""
## 剛剛贏或休息補了幾滴血，給畫面用，不存。
var healed := 0

var _path := ""
var _blocked := false


static func current() -> RunProgress:
	if _current == null:
		_current = load_saved()
	return _current


## 下次重新讀檔（測試用，等於關掉遊戲再開）。
static func forget() -> void:
	_current = null


static func path_for_run() -> String:
	return SAVE_PATH if AchievementProgress.path_for_run() == AchievementProgress.SAVE_PATH else TEST_PATH


static func load_saved(save_path := path_for_run()) -> RunProgress:
	var progress := RunProgress.new()
	progress._path = save_path
	progress._begin_run()
	progress._load()
	return progress


func max_hp() -> int:
	return RunData.player_stats().max_hp


## 接下來是第幾站（1 起算）；走完了就停在最後一站。
func step() -> int:
	return mini(path.size() + 1, RunData.STEPS)


## 現在可以去的站。打到一半離開的，只能回去重打那一場；不在路線圖上就沒有。
func choices() -> Array[Dictionary]:
	if state == State.FIGHT:
		return [RunData.station(station)]
	return RunData.choices(step()) if state == State.MAP else []


## 走進一站。要打的：state 變成 FIGHT，接下來換到對戰場景就是這一場；休息：補血，直接往下一站。不能去就回傳 false。
func enter(id: StringName) -> bool:
	if not choices().any(func(entry: Dictionary) -> bool: return entry["id"] == id):
		return false
	var entry := RunData.station(id)
	healed = 0
	if not RunData.is_fight(entry):
		_heal(RunData.REST_HEAL)
		path.append(id)
		save()
		return true
	station = id
	state = State.FIGHT
	save()
	playing = true
	LeagueProgress.playing = false
	CareerProgress.playing = false
	MatchRules.next = RunData.match_rules(entry)
	return true


## 這一場分出勝負。hp_left 是剩幾滴血；gained 是打倒人拿到的頭盔（輸了也留著），站上多給的在這裡加。
func finish_fight(victory: bool, hp_left: int, gained: int, downed := 0) -> void:
	assert(state == State.FIGHT, "沒有在打，不能記勝負")
	assert(gained >= 0 and downed >= 0, "頭盔與打倒數不會是負的：%d、%d" % [gained, downed])
	var entry := RunData.station(station)
	station = &""
	healed = 0
	takedowns += downed
	_add_helmets(gained + (entry["helmets"] as int if victory else 0))
	if not victory:
		_end_run(false)
	else:
		hp = clampi(hp_left, 1, max_hp())
		path.append(entry["id"])
		if path.size() >= RunData.STEPS:
			_end_run(true)
		else:
			_heal(RunData.WIN_HEAL)
			offer = RunData.draw_offer(_rng(), perks, entry["rare"])
			state = State.PICK
	save()


## 三張裡拿一張。不在三張裡就回傳 false。
func pick(id: StringName) -> bool:
	if state != State.PICK or not id in offer:
		return false
	perks.append(id)
	offer = []
	state = State.MAP
	save()
	return true


## 再來一趟：從第一站開始，頭盔總數留著。
func start_again() -> void:
	_begin_run()
	save()


func _begin_run() -> void:
	run_seed = randi_range(1, NUMBER_MAX)
	state = State.MAP
	path = []
	station = &""
	hp = max_hp()
	perks = []
	offer = []
	helmets = 0
	takedowns = 0
	won = false
	healed = 0


func _end_run(victory: bool) -> void:
	state = State.RESULT
	won = victory
	runs += 1


func _heal(share: float) -> void:
	var before := hp
	hp = mini(hp + roundi(max_hp() * share), max_hp())
	healed = hp - before


func _add_helmets(count: int) -> void:
	helmets += count
	helmets_total += count


## 同一趟、同一站抽出來的都一樣。
func _rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, path.size()])
	return rng


# ---------- 存檔 ----------

## 先寫到旁邊的暫存檔再換過去，寫到一半被關掉也不會毀掉原本那份。
func save() -> bool:
	if _blocked:
		push_error("[RunProgress] 壞掉的存檔還在原位（%s），不蓋掉它，這次的進度沒有存" % _path)
		return false
	var file := ConfigFile.new()
	file.set_value(SECTION, "version", VERSION)
	for key: String in ["run_seed", "hp", "helmets", "takedowns", "helmets_total", "runs", "won"]:
		file.set_value(SECTION, key, get(key))
	file.set_value(SECTION, "state", int(state))
	file.set_value(SECTION, "station", String(station))
	for key: String in ["path", "perks", "offer"]:
		file.set_value(SECTION, key, (get(key) as Array).map(func(id: StringName) -> String: return String(id)))
	var error := file.save(_path + TEMP_SUFFIX)
	if error == OK:
		error = DirAccess.rename_absolute(_path + TEMP_SUFFIX, _path)
	if error != OK:
		push_error("[RunProgress] 存檔失敗（%s）：%s" % [_path, error_string(error)])
		notice = NOTICE_SAVE_FAILED
		return false
	if notice == NOTICE_SAVE_FAILED:
		notice = ""
	return true


func _load() -> void:
	if not FileAccess.file_exists(_path):
		return
	var file := ConfigFile.new()
	var error := file.load(_path)
	var problem := error_string(error) if error != OK else _read(file)
	if not problem.is_empty():
		helmets_total = 0
		runs = 0
		_begin_run()
		_set_aside(problem)


## 把壞檔改名留著，名字帶時間，不會蓋掉更早的那一份。
func _set_aside(problem: String) -> void:
	var kept := "%s%s-%d" % [_path, BROKEN_SUFFIX, int(Time.get_unix_time_from_system())]
	var error := DirAccess.rename_absolute(_path, kept)
	_blocked = error != OK
	notice = NOTICE_BLOCKED if _blocked else NOTICE_BROKEN
	push_error("[RunProgress] 存檔壞了：%s（%s），從頭開始；壞掉的那份%s" % [
		_path, problem, "搬不走：" + error_string(error) if _blocked else "留在 " + kept,
	])


## 讀進來，有任何一項不對就回傳哪裡不對（整份當作壞掉）。
func _read(file: ConfigFile) -> String:
	if not _is_number(file.get_value(SECTION, "version", null), VERSION, VERSION):
		return "版本不對"
	var least := {"run_seed": 1, "hp": 1, "helmets": 0, "takedowns": 0, "helmets_total": 0, "runs": 0}
	for key: String in least:
		var number: Variant = file.get_value(SECTION, key, null)
		if not _is_number(number, least[key], NUMBER_MAX):
			return "%s 不對 %s" % [key, str(number)]
		set(key, number)
	if helmets > helmets_total:
		return "頭盔總數比這一趟的還少"
	# 之後把血量上限調低，舊存檔不算壞，壓到上限就好。
	hp = mini(hp, max_hp())
	var saved_state: Variant = file.get_value(SECTION, "state", null)
	if not _is_number(saved_state, 0, State.size() - 1):
		return "狀態不對 %s" % str(saved_state)
	state = saved_state as State
	var saved_won: Variant = file.get_value(SECTION, "won", null)
	if not saved_won is bool or (saved_won and state != State.RESULT):
		return "有沒有贏不對 %s" % str(saved_won)
	won = saved_won
	for key: String in ["path", "perks", "offer"]:
		var saved: Variant = file.get_value(SECTION, key, null)
		if not saved is Array:
			return "%s 不是一串名字" % key
		var ids: Array[StringName] = []
		for id: Variant in saved:
			if not id is String or StringName(id) in ids:
				return "%s 不對 %s" % [key, str(id)]
			ids.append(StringName(id))
		set(key, ids)
	return _find_mismatch(file.get_value(SECTION, "station", null))


## 每一項單獨看都對，合起來也要說得通。
func _find_mismatch(saved_station: Variant) -> String:
	var fights := 0
	for i in path.size():
		var entry := RunData.station(path[i])
		if entry.is_empty() or entry["step"] != i + 1:
			return "走過的站不對 %s" % path[i]
		fights += int(RunData.is_fight(entry))
	if (path.size() == RunData.STEPS) != won:
		return "走了 %d 站，跟有沒有贏對不上" % path.size()
	for id in perks + offer:
		if RunData.perk(id).is_empty() or (id in perks and id in offer):
			return "牌不對 %s" % id
	if offer.size() != (RunData.OFFER_COUNT if state == State.PICK else 0):
		return "待選的牌有 %d 張" % offer.size()
	# 贏一場選一張，還沒選的那一場與頭目那一場沒有牌。
	if perks.size() != fights - int(state == State.PICK) - int(won):
		return "手上的牌有 %d 張，跟打贏的場數對不上" % perks.size()
	if state == State.PICK and not RunData.is_fight(RunData.station(path[-1])):
		return "休息完不會有牌選"
	if not saved_station is String:
		return "正在打的站不對 %s" % str(saved_station)
	station = StringName(saved_station)
	if state != State.FIGHT:
		return "" if station == &"" else "沒有在打，卻有正在打的站"
	var fighting := RunData.station(station)
	if fighting.is_empty() or fighting["step"] != path.size() + 1 or not RunData.is_fight(fighting):
		return "正在打的站不對 %s" % station
	return ""


static func _is_number(value: Variant, least: int, most: int) -> bool:
	return value is int and value >= least and value <= most
