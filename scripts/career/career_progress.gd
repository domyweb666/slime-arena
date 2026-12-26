class_name CareerProgress
extends RefCounted
## 「打上去」試玩版打到哪：第幾關、有幾個頭盔、買了什麼、現在帶哪一招、穿哪幾件。存在 user://career.cfg，讀寫只在這支。
## 分出勝負就存（輸了也存，頭盔留著）、每買一次與換一次就存。打到一半離開不存，那一場撿的都不算。
## 存檔壞掉的處理跟 LeagueProgress 一樣：大聲報錯、壞的那份另外留著、從頭開始；搬不走就不再存。

const SAVE_PATH := "user://career.cfg"
const TEST_PATH := "user://career_test.cfg"
const BROKEN_SUFFIX := ".broken"
const TEMP_SUFFIX := ".tmp"
const SECTION := "career"
const VERSION := 1
## 超過這個數字只可能是檔案被改過或壞掉。
const NUMBER_MAX := 1000000

const NOTICE_BROKEN := "之前的進度檔壞了，已經另外留了一份。這次從頭開始。"
const NOTICE_BLOCKED := "之前的進度檔壞了，也搬不走，所以這次的進度不會存下來。"
const NOTICE_SAVE_FAILED := "進度沒有存成功，關掉遊戲就會不見。"

## 現在這一場是不是試玩版。從商店「開打」時打開，按聯賽的「開打」、單場練習時關掉。
static var playing := false
static var _current: CareerProgress

## 正要打第幾關（0 起算）。
var stage := 0
## 打贏過最後一關了。
var cleared := false
var helmets := 0
## 打完幾場。
var fights := 0
## 買過的招式、書、裝備。
var owned: Array[String] = []
## 能力 id → 買了幾級。
var levels: Dictionary[String, int] = {}
## 帶著的那一招，空的就是沒有。
var skill := ""
## 哪一格 → 穿哪一件。
var worn: Dictionary[String, String] = {}
## 要讓玩家知道的事（壞檔、存不進去），沒事是空的。
var notice := ""

var _path := ""
var _blocked := false


static func current() -> CareerProgress:
	if _current == null:
		_current = load_saved()
	return _current


## 下次重新讀檔（測試用，等於關掉遊戲再開）。
static func forget() -> void:
	_current = null


static func path_for_run() -> String:
	return SAVE_PATH if AchievementProgress.path_for_run() == AchievementProgress.SAVE_PATH else TEST_PATH


static func load_saved(path := path_for_run()) -> CareerProgress:
	var progress := CareerProgress.new()
	progress._path = path
	progress._load()
	return progress


## 一場都還沒打：不用先逛空手的商店，直接開打。
func is_new() -> bool:
	return fights == 0 and notice.is_empty()


func stage_data() -> Dictionary:
	return CareerData.STAGES[stage]


func is_last_stage() -> bool:
	return stage == CareerData.STAGES.size() - 1


## 接下來換到對戰場景就是這一關。
func start_match() -> void:
	playing = true
	LeagueProgress.playing = false
	RunProgress.playing = false
	MatchRules.next = CareerData.match_rules(stage_data())


func player_stats() -> FighterStats:
	return CareerData.player_stats(levels, worn_gear())


## 身上穿的裝備，照 LeagueData.SLOTS 的順序。
func worn_gear() -> Array[String]:
	var list: Array[String] = []
	for slot in LeagueData.SLOTS:
		if worn.has(slot):
			list.append(worn[slot])
	return list


# ---------- 商店 ----------

## 買過幾次（能力是幾級）。
func bought(id: String) -> int:
	return levels.get(id, 0) if CareerData.kind(id) == CareerData.Kind.ABILITY else int(id in owned)


func is_full(id: String) -> bool:
	return bought(id) >= CareerData.most(id)


func can_buy(id: String) -> bool:
	return not is_full(id) and helmets >= CareerData.price(id, bought(id))


## 正在用：帶著的招式、穿著的裝備、買過的書。
func in_use(id: String) -> bool:
	match CareerData.kind(id):
		CareerData.Kind.SKILL:
			return skill == id
		CareerData.Kind.GEAR:
			return worn.get(LeagueData.gear(id)["slot"], "") == id
	return bought(id) > 0


## 買下來，招式與裝備直接換上。買不起、已經買滿就什麼都不做，回傳 false。
func buy(id: String) -> bool:
	if not can_buy(id):
		return false
	helmets -= CareerData.price(id, bought(id))
	if CareerData.kind(id) == CareerData.Kind.ABILITY:
		levels[id] = bought(id) + 1
	else:
		owned.append(id)
		_put_on(id)
	save()
	return true


## 換成買過的這一招、這一件。沒買過就不換，回傳 false。
func use(id: String) -> bool:
	if not id in owned:
		return false
	_put_on(id)
	save()
	return true


func _put_on(id: String) -> void:
	match CareerData.kind(id):
		CareerData.Kind.SKILL:
			skill = id
		CareerData.Kind.GEAR:
			worn[LeagueData.gear(id)["slot"]] = id


# ---------- 打完一場 ----------

## 分出勝負：頭盔入袋，贏了進下一關（最後一關就是打通，之後留在這一關）。
func record_match(loot: int, won: bool) -> void:
	assert(loot >= 0, "戰利品不會是負的：%d" % loot)
	fights += 1
	helmets += loot
	if won and is_last_stage():
		cleared = true
	elif won:
		stage += 1
	save()


func restart() -> void:
	_clear()
	save()


# ---------- 存檔 ----------

## 先寫到旁邊的暫存檔再換過去，寫到一半被關掉也不會毀掉原本那份。
func save() -> bool:
	if _blocked:
		push_error("[CareerProgress] 壞掉的存檔還在原位（%s），不蓋掉它，這次的進度沒有存" % _path)
		return false
	var file := ConfigFile.new()
	file.set_value(SECTION, "version", VERSION)
	file.set_value(SECTION, "stage", stage)
	file.set_value(SECTION, "cleared", cleared)
	file.set_value(SECTION, "helmets", helmets)
	file.set_value(SECTION, "fights", fights)
	file.set_value(SECTION, "owned", Array(owned, TYPE_NIL, &"", null))
	file.set_value(SECTION, "levels", Dictionary(levels, TYPE_NIL, &"", null, TYPE_NIL, &"", null))
	file.set_value(SECTION, "skill", skill)
	file.set_value(SECTION, "worn", Array(worn_gear(), TYPE_NIL, &"", null))
	var error := file.save(_path + TEMP_SUFFIX)
	if error == OK:
		error = DirAccess.rename_absolute(_path + TEMP_SUFFIX, _path)
	if error != OK:
		push_error("[CareerProgress] 存檔失敗（%s）：%s" % [_path, error_string(error)])
		notice = NOTICE_SAVE_FAILED
		return false
	if notice == NOTICE_SAVE_FAILED:
		notice = ""
	return true


func _clear() -> void:
	stage = 0
	cleared = false
	helmets = 0
	fights = 0
	owned = []
	levels = {}
	skill = ""
	worn = {}


func _load() -> void:
	if not FileAccess.file_exists(_path):
		return
	var file := ConfigFile.new()
	var error := file.load(_path)
	var problem := error_string(error) if error != OK else _read(file)
	if not problem.is_empty():
		_clear()
		_set_aside(problem)


## 把壞檔改名留著，名字帶時間，不會蓋掉更早的那一份。
func _set_aside(problem: String) -> void:
	var kept := "%s%s-%d" % [_path, BROKEN_SUFFIX, int(Time.get_unix_time_from_system())]
	var error := DirAccess.rename_absolute(_path, kept)
	_blocked = error != OK
	notice = NOTICE_BLOCKED if _blocked else NOTICE_BROKEN
	push_error("[CareerProgress] 存檔壞了：%s（%s），從頭開始；壞掉的那份%s" % [
		_path, problem, "搬不走：" + error_string(error) if _blocked else "留在 " + kept,
	])


## 讀進來，有任何一項不對就回傳哪裡不對（整份當作壞掉）。
func _read(file: ConfigFile) -> String:
	if not _is_number(file.get_value(SECTION, "version", null), VERSION, VERSION):
		return "版本不對"
	var limits := {"stage": CareerData.STAGES.size() - 1, "helmets": NUMBER_MAX, "fights": NUMBER_MAX}
	for key: String in limits:
		var number: Variant = file.get_value(SECTION, key, null)
		if not _is_number(number, 0, limits[key]):
			return "%s 不對 %s" % [key, str(number)]
		set(key, number)
	var saved_cleared: Variant = file.get_value(SECTION, "cleared", null)
	if not saved_cleared is bool or (saved_cleared and not is_last_stage()):
		return "有沒有打通不對 %s" % str(saved_cleared)
	cleared = saved_cleared

	var saved_owned: Variant = file.get_value(SECTION, "owned", null)
	if not saved_owned is Array:
		return "買過的東西不是一串名字"
	for id: Variant in saved_owned:
		if not id is String or not CareerData.sells(id) or CareerData.kind(id) == CareerData.Kind.ABILITY or id in owned:
			return "買過的東西不對 %s" % str(id)
		owned.append(id)
	var saved_levels: Variant = file.get_value(SECTION, "levels", null)
	if not saved_levels is Dictionary:
		return "能力不是一張表"
	for id: Variant in saved_levels:
		if not id is String or CareerData.ability(id).is_empty() or not _is_number(saved_levels[id], 1, CareerData.most(id)):
			return "能力不對 %s" % str(id)
		levels[id] = saved_levels[id]
	var saved_skill: Variant = file.get_value(SECTION, "skill", null)
	if not saved_skill is String or (saved_skill != "" and (not saved_skill in owned or CareerData.kind(saved_skill) != CareerData.Kind.SKILL)):
		return "帶著的招式不對 %s" % str(saved_skill)
	skill = saved_skill
	var saved_worn: Variant = file.get_value(SECTION, "worn", null)
	if not saved_worn is Array:
		return "穿著的裝備不是一串名字"
	for id: Variant in saved_worn:
		if not id is String or not id in owned or CareerData.kind(id) != CareerData.Kind.GEAR or worn.has(LeagueData.gear(id)["slot"]):
			return "穿著的裝備不對 %s" % str(id)
		_put_on(id)
	return ""


static func _is_number(value: Variant, least: int, most: int) -> bool:
	return value is int and value >= least and value <= most
