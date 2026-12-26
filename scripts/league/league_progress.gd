class_name LeagueProgress
extends RefCounted
## 聯賽打到哪：場地、贏幾場、拿到的卡片與裝備、還沒選的那三張卡、看過哪些故事。存在 user://league.cfg，讀寫只在這支。
## 每贏一場、每選一次就存。打到一半離開不存，等於沒打；輸了也不變，重打同一場。
## 打倒過的菁英（beaten）：一場分出勝負時才記，輸了也算；打到一半離開不記，跟上面同一個規矩。只有聯賽算，從頭開始也不會清掉。
## 存檔壞掉：大聲報錯，把壞的那份另外留著，從頭開始，聯賽畫面會寫出來（notice）。壞檔搬不走就不再存，免得蓋掉它。
## 跑測試、截圖時一律用另一個檔（跟成就存檔同一套判斷）。

enum Step { STORY, CARD, GEAR, MAP }

const SAVE_PATH := "user://league.cfg"
const TEST_PATH := "user://league_test.cfg"
const BROKEN_SUFFIX := ".broken"
const TEMP_SUFFIX := ".tmp"
const SECTION := "league"
const VERSION := 1
const MAX_WINS := 99
## 故事：開場、每次升級（到哪個場地）、破關。
const STORY_START := "start"
const STORY_END := "end"

const NOTICE_BROKEN := "之前的進度檔壞了，已經另外留了一份。這次從頭開始。"
const NOTICE_BLOCKED := "之前的進度檔壞了，也搬不走，所以這次的進度不會存下來。"
const NOTICE_SAVE_FAILED := "進度沒有存成功，關掉遊戲就會不見。"

## 現在這一場是不是聯賽。按「開打」時打開，按「單場練習」時關掉。
static var playing := false
static var _current: LeagueProgress

var venue := 0
## 在這個場地贏了幾場。
var wins := 0
var finished := false
var cards: Array[String] = []
## 每次升級選的裝備，照 LeagueData.SLOTS 的順序。
var gear: Array[String] = []
## 贏了還沒選的三張卡；空的就是沒有要選的。
var offered: Array[String] = []
var seen: Array[String] = []
## 自己在聯賽打倒過的菁英（EliteData 的 id）。
var beaten: Array[String] = []
## 要讓玩家知道的事（壞檔、存不進去），沒事是空的。
var notice := ""

var _path := ""
var _blocked := false
## 這一場打倒、還沒分出勝負所以還沒存的菁英，以及是哪一場（MatchManager 的 instance id）。
var _downed: Array[String] = []
var _downed_match := 0


## 整個遊戲共用一份，第一次用到才讀檔。
static func current() -> LeagueProgress:
	if _current == null:
		_current = load_saved()
		if not GameEvents.character_died.is_connected(_on_character_died):
			GameEvents.character_died.connect(_on_character_died)
	return _current


## 下次重新讀檔（測試用，等於關掉遊戲再開）。
static func forget() -> void:
	_current = null


static func path_for_run() -> String:
	return SAVE_PATH if AchievementProgress.path_for_run() == AchievementProgress.SAVE_PATH else TEST_PATH


static func load_saved(path := path_for_run()) -> LeagueProgress:
	var progress := LeagueProgress.new()
	progress._path = path
	progress._load()
	return progress


func venue_data() -> Dictionary:
	return LeagueData.VENUES[venue]


func is_last_venue() -> bool:
	return venue == LeagueData.VENUES.size() - 1


func wins_left() -> int:
	return maxi(venue_data()["win_goal"] - wins, 0)


func match_rules() -> MatchRules:
	return LeagueData.match_rules(venue_data())


func player_stats() -> FighterStats:
	return LeagueData.player_stats(cards, gear)


## 招式卡：整場都有的技能書。
func skill_books() -> Array[SkillBook.Type]:
	var books: Array[SkillBook.Type] = []
	for id in cards:
		var entry := LeagueData.card(id)
		if entry.has("book"):
			books.append(entry["book"])
	return books


## 還沒看過的故事；都看過就是空字串。
func pending_story() -> String:
	var story := LeagueData.VENUES[venue]["id"] as String if venue > 0 else STORY_START
	if finished:
		story = STORY_END
	return "" if story in seen else story


## 進聯賽畫面要先做哪件事。
func next_step() -> Step:
	if not offered.is_empty():
		return Step.CARD
	if not finished and wins_left() == 0:
		return Step.GEAR
	if not pending_story().is_empty():
		return Step.STORY
	return Step.MAP


## 這次升級要選哪一格的裝備。
func gear_slot() -> String:
	return LeagueData.SLOTS[venue]


## 贏了一場：抽好三張卡一起存，關掉再開還是同樣三張。最後一場直接破關，不再給卡。
func record_win() -> void:
	if finished or not offered.is_empty() or wins_left() == 0:
		push_error("[LeagueProgress] 上一場的東西還沒選完就又贏了一場，這一場不算")
		return
	wins += 1
	if is_last_venue() and wins_left() == 0:
		finished = true
	else:
		offered = LeagueData.draw_offer(cards, gear)
	save()


func pick_card(id: String) -> void:
	assert(id in offered, "這張卡不在三張裡面：%s" % id)
	cards.append(id)
	offered = []
	save()


## 選裝備，換到下一個場地。
func pick_gear(id: String) -> void:
	assert(next_step() == Step.GEAR and LeagueData.gear(id).get("slot") == gear_slot(), "現在不能選這件裝備：%s" % id)
	gear.append(id)
	venue += 1
	wins = 0
	save()


## 聯賽裡自己打倒了菁英：先記著，等這一場分出勝負。算誰打倒的跟擊殺數同一套。
## 比 MatchManager 早收到（GameManager 先叫 current() 才建它），所以決勝那一殺在這裡還算比賽中。
static func _on_character_died(victim: SlimeCharacter, killer: SlimeCharacter) -> void:
	if victim.elite_id.is_empty() or killer == null or not killer.is_local_player:
		return
	var game := victim.get_tree().current_scene as GameManager
	if game == null or game.league == null or not game.match_manager.is_running():
		return
	game.league._note_downed(victim.elite_id, game.match_manager)


func _note_downed(id: String, match_manager: MatchManager) -> void:
	if _downed_match != match_manager.get_instance_id():
		_downed_match = match_manager.get_instance_id()
		_downed = []
		# 跟勝場一樣，決勝特寫一開始就存。
		match_manager.decisive_kill.connect(_keep_downed.unbind(3))
		match_manager.match_ended.connect(_keep_downed.unbind(1))
	if not id in _downed:
		_downed.append(id)


func _keep_downed() -> void:
	var fresh := _downed.filter(func(id: String) -> bool: return not id in beaten)
	_downed = []
	if not fresh.is_empty():
		beaten.append_array(fresh)
		save()


func mark_story_seen(story: String) -> void:
	if not story in seen:
		seen.append(story)
		save()


## 從頭開始：場地、卡片、裝備全部清掉。打倒過的菁英留著。
func restart() -> void:
	var kept := beaten
	_clear()
	beaten = kept
	save()


## 先寫到旁邊的暫存檔再換過去，寫到一半被關掉也不會毀掉原本那份。
func save() -> bool:
	if _blocked:
		push_error("[LeagueProgress] 壞掉的存檔還在原位（%s），不蓋掉它，這次的進度沒有存" % _path)
		return false
	var file := ConfigFile.new()
	file.set_value(SECTION, "version", VERSION)
	file.set_value(SECTION, "venue", LeagueData.VENUES[venue]["id"])
	file.set_value(SECTION, "wins", wins)
	file.set_value(SECTION, "finished", finished)
	file.set_value(SECTION, "cards", Array(cards, TYPE_NIL, &"", null))
	file.set_value(SECTION, "gear", Array(gear, TYPE_NIL, &"", null))
	file.set_value(SECTION, "offered", Array(offered, TYPE_NIL, &"", null))
	file.set_value(SECTION, "seen", Array(seen, TYPE_NIL, &"", null))
	file.set_value(SECTION, "beaten", Array(beaten, TYPE_NIL, &"", null))
	var error := file.save(_path + TEMP_SUFFIX)
	if error == OK:
		error = DirAccess.rename_absolute(_path + TEMP_SUFFIX, _path)
	if error != OK:
		push_error("[LeagueProgress] 存檔失敗（%s）：%s" % [_path, error_string(error)])
		notice = NOTICE_SAVE_FAILED
		return false
	if notice == NOTICE_SAVE_FAILED:
		notice = ""
	return true


func _clear() -> void:
	venue = 0
	wins = 0
	finished = false
	cards = []
	gear = []
	offered = []
	seen = []
	beaten = []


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
	push_error("[LeagueProgress] 存檔壞了：%s（%s），從頭開始；壞掉的那份%s" % [
		_path, problem, "搬不走：" + error_string(error) if _blocked else "留在 " + kept,
	])


## 讀進來，有任何一項不對就回傳哪裡不對（整份當作壞掉）。
func _read(file: ConfigFile) -> String:
	if file.get_value(SECTION, "version", null) != VERSION:
		return "版本不對"
	var venue_id: Variant = file.get_value(SECTION, "venue", null)
	venue = LeagueData.venue_index(venue_id) if venue_id is String else -1
	if venue < 0:
		return "不認得的場地 %s" % str(venue_id)
	var saved_wins: Variant = file.get_value(SECTION, "wins", null)
	if not saved_wins is int or saved_wins < 0 or saved_wins > MAX_WINS:
		return "勝場不對 %s" % str(saved_wins)
	wins = saved_wins
	var saved_finished: Variant = file.get_value(SECTION, "finished", null)
	if not saved_finished is bool or (saved_finished and not is_last_venue()):
		return "有沒有破關不對 %s" % str(saved_finished)
	finished = saved_finished
	if is_last_venue() and wins_left() == 0 and not finished:
		return "最後一個場地打贏了卻沒有破關"
	for key: String in ["cards", "gear", "offered", "seen"]:
		var list: Variant = file.get_value(SECTION, key, null)
		if not list is Array or not list.all(func(item: Variant) -> bool: return item is String):
			return "%s 不是一串名字" % key
		(get(key) as Array[String]).assign(list)
	for i in cards.size():
		cards[i] = LeagueData.RETIRED_CARDS.get(cards[i], cards[i])
	for i in offered.size():
		if LeagueData.RETIRED_CARDS.has(offered[i]):
			offered[i] = _replacement(LeagueData.RETIRED_CARDS[offered[i]])
	for id in cards + offered:
		if LeagueData.card(id).is_empty():
			return "不認得的卡片 %s" % id
	if not offered.is_empty() and (offered.size() != LeagueData.OFFER_COUNT or offered.any(func(id: String) -> bool: return offered.count(id) > 1)):
		return "要選的三張卡不對 %s" % [offered]
	if gear.size() != venue:
		return "裝備數量不對 %s" % [gear]
	for i in gear.size():
		if LeagueData.gear(gear[i]).get("slot") != LeagueData.SLOTS[i]:
			return "裝備不對 %s" % gear[i]
	_read_beaten(file.get_value(SECTION, "beaten", []))
	return ""


## 還沒選的三張裡有拿掉的卡：換成 wanted，三張裡已經有了就換別張（三張不能重複）。
func _replacement(wanted: String) -> String:
	if not wanted in offered:
		return wanted
	for entry in LeagueData.CARDS:
		if not entry["id"] in offered and LeagueData.can_offer(entry, cards, []):
			return entry["id"]
	return wanted


## 舊存檔沒有這一欄，就是還沒打倒過。這一欄壞了只丟掉看不懂的，不為了打勾把整份進度當壞檔。
func _read_beaten(list: Variant) -> void:
	if not list is Array:
		push_error("[LeagueProgress] 打倒過的菁英不是一串名字：%s，當作沒打倒過" % str(list))
		return
	for id: Variant in list:
		if not id is String or EliteData.entry(id).is_empty():
			push_error("[LeagueProgress] 打倒過的菁英裡有不認得的：%s，不算" % str(id))
		elif not id in beaten:
			beaten.append(id)
