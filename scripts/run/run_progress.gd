class_name RunProgress
extends RefCounted
## 「打進羅馬」這一趟走到哪：走過的站、現在的血、手上的牌、待選的三張、帶的強化、頭盔，還有跨趟留著的（頭盔總數、打倒過的頭目、看過的故事）。
## 存在 user://run.cfg，讀寫只在這支。每走一步就存。
## 對戰中把 App 整個關掉＝放棄這一趟（多米 2026-12-28 定）：進場時存的狀態是 FIGHT，下次開遊戲讀到 FIGHT 就照倒下記。
## 路線圖、選牌、選強化、商人、怪事這些不是對戰的畫面關掉，回來還在同一個地方。
## 從暫停選單走：「整趟重來」是 start_again()，「放棄這趟」照倒下記（GameManager、RunMatch.give_up）。
## 存檔壞掉的處理跟 CareerProgress 一樣：大聲報錯、壞的那份另外留著、從頭開始；搬不走就不再存。
## 舊版（第一段 version 1、8 站版 version 2）的存檔不算壞：走到一半的那一趟對不上三大關的結構，作廢；
## 跨趟的東西留著（頭盔總數、走過幾趟；第 2 版還有打倒過的頭目、看過的故事）。成就在另一個檔，不受影響。
##
## 一趟是 RunData.ACTS 大關、每大關 RunData.STEPS_PER_ACT 步。這裡的「第幾站」一律是整趟的順序（1 起算，step()）；
## 在第幾大關、那一大關的第幾步問 act()、step_in_act()。路線圖要的東西整理在 RunMapView.build(progress)。

## MAP 看路線圖選站；FIGHT 正在打；PICK 贏了還沒選牌；RESULT 這一趟結束；BOON 打贏第一、二大關的頭目還沒選強化；SHOP 在商人那裡；EVENT 遇到怪事還沒選。
## 存檔存的是這個數字，新的只能加在最後面。
enum State { MAP, FIGHT, PICK, RESULT, BOON, SHOP, EVENT }

const SAVE_PATH := "user://run.cfg"
const TEST_PATH := "user://run_test.cfg"
const BROKEN_SUFFIX := ".broken"
const TEMP_SUFFIX := ".tmp"
const SECTION := "run"
const VERSION := 3
## 舊的版本（1 是第一段、2 是 8 站版）：讀得進來，進行中的那一趟作廢，只留跨趟的東西。
const OLD_VERSIONS: Array[int] = [1, 2]
## 超過這個數字只可能是檔案被改過或壞掉。
const NUMBER_MAX := 1000000
## 存成一串名字的欄位。
const LISTS: Array[String] = ["path", "perks", "offer", "boons", "bosses_beaten", "stories", "bought"]
## 存成是或否的欄位。
const FLAGS: Array[String] = ["won", "bet", "next_drum", "next_helper"]

const NOTICE_BROKEN := "之前的進度檔壞了，已經另外留了一份。這次從頭開始。"
const NOTICE_BLOCKED := "之前的進度檔壞了，也搬不走，所以這次的進度不會存下來。"
const NOTICE_SAVE_FAILED := "進度沒有存成功，關掉遊戲就會不見。"

## 現在這一場是不是「打進羅馬」。
static var playing := false
static var _current: RunProgress

## 這一趟的亂數種子：每趟抽的站（第二大關的頭目）、抽牌、抽強化、怪事都照它算，關掉重開也抽到一樣的。
var run_seed := 1
var state := State.MAP
## 走過的站，照順序。
var path: Array[StringName] = []
## 正在打的站、正在逛的商人站、正在看的怪事站；state 是 FIGHT、SHOP、EVENT 才有。
var station := &""
var hp := 0
## 手上的牌、待選的牌（state 是 PICK 才有，平常三張，牌快抽完時會少）。
var perks: Array[StringName] = []
var offer: Array[StringName] = []
## 這一趟帶的跳斬強化（RunData.BOONS 的 id），照拿到的順序；打贏第一、二大關的頭目各拿一個，不重複。
var boons: Array[StringName] = []
## 第一個強化（沒有是空的）。只給舊的測試與截圖腳本用：設它等於「只帶這一個」。新程式用 boons。
var boon: StringName:
	get:
		return boons[0] if not boons.is_empty() else &""
	set(value):
		boons.clear()
		if value != &"":
			boons.append(value)
## 賭徒：下一場要自己打倒幾個人的賭注下了沒。
var bet := false
## 下一場開打就有戰鼓（前幾次跳斬不用等）、下一場有一個新兵幫忙。打完那一場就沒了。
var next_drum := false
var next_helper := false
## 商人站：這次進來已經買了哪幾樣（RunData.GOODS 的 id）、兩張牌是哪兩張（[普通, 稀有以上]，沒牌可賣那格是空的）。state 是 SHOP 才有。
var bought: Array[StringName] = []
var shop_cards: Array[StringName] = []
## 這一趟拿到幾個頭盔、這一趟打倒幾個人；手上現在有幾個頭盔可以花（一趟結束也留著，商人花的是這個）。
var helmets := 0
var takedowns := 0
var helmets_total := 0
## 走完幾趟（輸贏都算）；最近結束的那一趟有沒有贏。
var runs := 0
var won := false
## 打倒過的頭目（RunData.KINDS 的 id，含瘋牛）、看過的故事（RunData.STORIES 的 id）。跨趟留著。
var bosses_beaten: Array[StringName] = []
var stories: Array[StringName] = []
## 要讓玩家知道的事（壞檔、存不進去），沒事是空的。
var notice := ""
## 剛剛贏或休息補了幾滴血，給畫面用，不存。
var healed := 0
## 這次開遊戲讀到「上次對戰中離開」，那一趟已經照倒下記了。給結算頁用，不存。
var left_mid_fight := false

var _path := ""
var _blocked := false
## 這一趟的每一站（RunData.draw_route），用到才算；種子換了就重算。
var _route: Array[Array] = []
var _route_seed := -1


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


## 接下來是整趟的第幾站（1 起算，1～RunData.STEPS）；走完了就停在最後一站。
func step() -> int:
	return mini(path.size() + 1, RunData.STEPS)


## 接下來那一站在第幾大關（0 起算）、是那一大關的第幾步（1 起算）。
func act() -> int:
	return RunData.act_at(step())


func step_in_act() -> int:
	return RunData.step_at(step())


## 這一趟的每一站（RunData.STEPS 格）：每站一格，裡面是那一站可以選的一筆或兩筆。
func route() -> Array[Array]:
	if run_seed != _route_seed:
		_route = RunData.draw_route(run_seed)
		_route_seed = run_seed
	return _route


## 這一趟第 which 大關（0 起算）的頭目站。
func boss_station(which: int) -> Dictionary:
	return lineup((which + 1) * RunData.STEPS_PER_ACT)[0]


## 這個頭目（RunData.KINDS 的 id：bull、wall、spear、champion）以前打倒過沒有。跨趟留著、存在存檔裡；
## 打贏頭目站的那一刻記（finish_fight）。路線圖頭像上的勾問這個。
func has_beaten(boss: StringName) -> bool:
	return boss in bosses_beaten


## 打倒過幾個不一樣的頭目（成就「四個都打倒」）。
func beaten_count() -> int:
	return bosses_beaten.size()


## 這一趟整趟的第 which 站（1 起算）可以選哪幾個。
func lineup(which: int) -> Array[Dictionary]:
	var open: Array[Dictionary] = []
	open.assign(route()[which - 1])
	return open


## 現在可以去的站。不在路線圖上（正在打、選牌、商人、怪事、結算）就沒有。
func choices() -> Array[Dictionary]:
	return lineup(step()) if state == State.MAP else ([] as Array[Dictionary])


## 走進一站。要打的：state 變成 FIGHT，接下來換到對戰場景就是這一場；休息：補血，直接往下一站；
## 商人、怪事：state 變成 SHOP、EVENT，離開或選完才往下一站。不能去就回傳 false。
func enter(id: StringName) -> bool:
	if not choices().any(func(entry: Dictionary) -> bool: return entry["id"] == id):
		return false
	var entry := RunData.station(id)
	healed = 0
	match entry["kind"]:
		RunData.StationKind.REST:
			_heal(RunData.REST_HEAL)
			path.append(id)
			save()
			return true
		RunData.StationKind.SHOP:
			station = id
			state = State.SHOP
			bought = []
			shop_cards = RunData.draw_shop_cards(_rng(), perks)
			save()
			return true
		RunData.StationKind.EVENT:
			station = id
			state = State.EVENT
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
	_settle_bet(downed)
	next_drum = false
	next_helper = false
	if not victory:
		_end_run(false)
		save()
		return
	hp = clampi(hp_left, 1, max_hp())
	path.append(entry["id"])
	var leader: StringName = entry["kinds"][0]
	if entry["kind"] == RunData.StationKind.BOSS and not leader in bosses_beaten:
		bosses_beaten.append(leader)
	if path.size() >= RunData.STEPS:
		_end_run(true)
	else:
		_heal(RunData.heal_of(entry))
		# 頭目站選強化（五個都拿過就沒得選）；不給牌的站直接回路線圖；其他三張牌選一張。
		if entry.get("boon", false):
			state = State.BOON
			if boon_offer().is_empty():
				state = State.MAP
		elif entry.get("no_card", false):
			state = State.MAP
		else:
			_offer_cards(entry["rare"])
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


## 打贏頭目後擺出來選的強化（照種子與剛打完的那一大關，關掉重開一樣；已經帶著的不會再出現）。不是在選強化就沒有。
func boon_offer() -> Array[StringName]:
	if state != State.BOON or path.is_empty():
		return []
	return RunData.draw_boons(run_seed, RunData.station(path[-1])["act"], boons)


## 選一個強化，這一趟帶著（跟之前拿的一起帶）。不在擺出來的裡面就回傳 false。
func pick_boon(id: StringName) -> bool:
	if not id in boon_offer():
		return false
	boons.append(id)
	state = State.MAP
	save()
	return true


## 再來一趟：從第一站開始，頭盔總數、打倒過的頭目、看過的故事留著。
func start_again() -> void:
	_begin_run()
	save()


# ---------- 商人 ----------

## 商人現在擺的四樣（RunData.GOODS 的每一筆再加上）：price 這次賣幾個頭盔；perk 這一格是哪張牌（不是牌就是空的）；
## sold 買過了；empty 這一格沒東西賣（牌抽完了）；can_buy 現在買得起、買得了。不在商人站就是空的。
func shop_goods() -> Array[Dictionary]:
	var goods: Array[Dictionary] = []
	if state != State.SHOP:
		return goods
	for entry in RunData.GOODS:
		var good := entry.duplicate()
		var card := _shop_card(entry["id"])
		good["perk"] = card
		good["empty"] = entry["id"] in [&"card_common", &"card_rare"] and card == &""
		if card != &"" and RunData.perk(card)["rarity"] == RunData.Rarity.LEGEND:
			good["price"] = entry.get("price_legend", entry["price"])
		good["sold"] = entry["id"] in bought
		good["can_buy"] = not good["sold"] and not good["empty"] and helmets_total >= good["price"]
		goods.append(good)
	return goods


## 買一樣。買不起、買過了、沒東西、不在商人站都回傳 false。
func buy(id: StringName) -> bool:
	for good in shop_goods():
		if good["id"] != id:
			continue
		if not good["can_buy"]:
			return false
		helmets_total -= good["price"]
		bought.append(id)
		healed = 0
		match id:
			&"card_common", &"card_rare":
				perks.append(good["perk"])
			&"chicken":
				_heal(RunData.drop(&"chicken")["heal"])
			&"drum":
				next_drum = true
		save()
		return true
	return false


## 離開商人站，往下一站。
func leave_shop() -> bool:
	if state != State.SHOP:
		return false
	path.append(station)
	station = &""
	bought = []
	shop_cards = []
	state = State.MAP
	save()
	return true


func _shop_card(good_id: StringName) -> StringName:
	var slot := [&"card_common", &"card_rare"].find(good_id)
	return shop_cards[slot] if slot >= 0 and slot < shop_cards.size() else &""


# ---------- 怪事 ----------

## 這一趟第 which 大關遇到的怪事（RunData.EVENTS 的一筆）；不給就是現在這一大關的。
func event(which := -1) -> Dictionary:
	return RunData.event(RunData.draw_event(run_seed, act() if which < 0 else which))


## 這個選項（0 或 1）現在選不選得了：老兵那一下會讓你倒下就不能挨、手上沒牌就不能換。
func can_choose(option: int) -> bool:
	if state != State.EVENT or option < 0 or option > 1:
		return false
	var data := event()
	if option == 0 and data["id"] == &"veteran":
		return hp > data["hp_cost"]
	if option == 0 and data["id"] == &"trader":
		return not perks.is_empty()
	return true


## 怪事選一個，選完往下一站（老兵、換牌會先去選牌）。card 是「換牌的人」要交出去的那張。選不了就回傳 false。
func choose_event(option: int, card := &"") -> bool:
	if not can_choose(option):
		return false
	var data := event()
	var id: StringName = data["id"]
	if id == &"trader" and option == 0 and not card in perks:
		return false
	path.append(station)
	station = &""
	state = State.MAP
	healed = 0
	match [id, option]:
		[&"veteran", 0]:
			hp -= data["hp_cost"]
			_offer_cards(true)
		[&"gambler", 0]:
			bet = true
		[&"gift", 0]:
			_heal(RunData.drop(&"chicken")["heal"])
		[&"gift", 1]:
			next_drum = true
		[&"trader", 0]:
			perks.erase(card)
			_offer_cards(false, [card])
		[&"follower", 0]:
			next_helper = true
	save()
	return true


## 賭徒：下了注的那一場打完就算。做到多拿，沒做到扣（不夠就扣到 0）。
func _settle_bet(downed: int) -> void:
	if not bet:
		return
	bet = false
	var data := RunData.event(&"gambler")
	if downed >= data["goal"]:
		_add_helmets(data["win"])
	else:
		helmets_total = maxi(helmets_total - (data["lose"] as int), 0)


# ---------- 故事 ----------

## 現在該放哪一段故事（RunData.STORIES 的 id）；沒有就是空的。每段只放第一次，放完呼叫 mark_story。
func pending_story() -> StringName:
	for entry in RunData.STORIES:
		if entry["id"] in stories:
			continue
		var before: Array = entry["before"]
		if before.is_empty() and state == State.RESULT and won:
			return entry["id"]
		if not before.is_empty() and state == State.MAP and path.size() == (before[0] as int) * RunData.STEPS_PER_ACT + (before[1] as int) - 1:
			return entry["id"]
	return &""


func mark_story(id: StringName) -> void:
	assert(not RunData.story(id).is_empty(), "沒有這段故事：%s" % id)
	if not id in stories:
		stories.append(id)
		save()


# ---------- 自己用的 ----------

func _begin_run() -> void:
	run_seed = randi_range(1, NUMBER_MAX)
	state = State.MAP
	path = []
	station = &""
	hp = max_hp()
	perks = []
	offer = []
	boons = []
	bet = false
	next_drum = false
	next_helper = false
	bought = []
	shop_cards = []
	helmets = 0
	takedowns = 0
	won = false
	healed = 0


func _end_run(victory: bool) -> void:
	state = State.RESULT
	station = &""
	offer = []
	won = victory
	runs += 1


func _heal(share: float) -> void:
	var before := hp
	hp = mini(hp + roundi(max_hp() * share), max_hp())
	healed = hp - before


func _add_helmets(count: int) -> void:
	helmets += count
	helmets_total += count


## 擺牌出來選；牌抽完了（一張都沒有）就直接回路線圖。
func _offer_cards(want_rare: bool, banned: Array[StringName] = []) -> void:
	offer = RunData.draw_offer(_rng(), perks, want_rare, banned)
	state = State.MAP if offer.is_empty() else State.PICK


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
	for key: String in ["run_seed", "hp", "helmets", "takedowns", "helmets_total", "runs"]:
		file.set_value(SECTION, key, get(key))
	for key in FLAGS:
		file.set_value(SECTION, key, get(key))
	file.set_value(SECTION, "state", int(state))
	file.set_value(SECTION, "station", String(station))
	for key: String in LISTS + (["shop_cards"] as Array[String]):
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
		bosses_beaten = []
		stories = []
		_begin_run()
		_set_aside(problem)
		return
	# 上次是在對戰中離開的（App 被關掉、閃退、沒電）：算放棄這一趟，照倒下記。那一場打倒人的頭盔沒記到，不算。
	if state == State.FIGHT:
		left_mid_fight = true
		bet = false
		next_drum = false
		next_helper = false
		_end_run(false)
		save()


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
	var version: Variant = file.get_value(SECTION, "version", null)
	if version is int and version in OLD_VERSIONS:
		return _read_old(file, version)
	if not _is_number(version, VERSION, VERSION):
		return "版本不對"
	var least := {"run_seed": 1, "hp": 1, "helmets": 0, "takedowns": 0, "helmets_total": 0, "runs": 0}
	for key: String in least:
		var number: Variant = file.get_value(SECTION, key, null)
		if not _is_number(number, least[key], NUMBER_MAX):
			return "%s 不對 %s" % [key, str(number)]
		set(key, number)
	# 之後把血量上限調低，舊存檔不算壞，壓到上限就好。
	hp = mini(hp, max_hp())
	var saved_state: Variant = file.get_value(SECTION, "state", null)
	if not _is_number(saved_state, 0, State.size() - 1):
		return "狀態不對 %s" % str(saved_state)
	state = saved_state as State
	for key in FLAGS:
		var flag: Variant = file.get_value(SECTION, key, null)
		if not flag is bool:
			return "%s 不對 %s" % [key, str(flag)]
		set(key, flag)
	if won and state != State.RESULT:
		return "還沒結束卻贏了"
	for key: String in LISTS + (["shop_cards"] as Array[String]):
		var saved: Variant = file.get_value(SECTION, key, null)
		if not saved is Array:
			return "%s 不是一串名字" % key
		var ids: Array[StringName] = []
		for id: Variant in saved:
			# 商人那兩格可以都是空的，其他的名字不會重複。
			if not id is String or (StringName(id) in ids and key != "shop_cards"):
				return "%s 不對 %s" % [key, str(id)]
			ids.append(StringName(id))
		set(key, ids)
	var text: Variant = file.get_value(SECTION, "station", null)
	if not text is String:
		return "station 不對 %s" % str(text)
	station = StringName(text)
	return _find_mismatch()


## 舊版的存檔：走到一半的那一趟作廢（對不上三大關），跨趟的留著：頭盔總數、走過幾趟，第 2 版還有打倒過的頭目、看過的故事。
## 頭盔總數、走過幾趟不對才算壞檔；頭目與故事那兩串裡不認得的名字直接丟掉，不因為它整份作廢。
func _read_old(file: ConfigFile, version: int) -> String:
	var kept := {}
	for key: String in ["helmets_total", "runs"]:
		var number: Variant = file.get_value(SECTION, key, null)
		if not _is_number(number, 0, NUMBER_MAX):
			return "舊存檔的 %s 不對 %s" % [key, str(number)]
		kept[key] = number
	var beaten: Array[StringName] = []
	var told: Array[StringName] = []
	if version >= 2:
		for name: Variant in _old_names(file, "bosses_beaten"):
			if RunData.is_boss_kind(name) and not name in beaten:
				beaten.append(name)
		for name: Variant in _old_names(file, "stories"):
			if not RunData.story(name).is_empty() and not name in told:
				told.append(name)
	_begin_run()
	helmets_total = kept["helmets_total"]
	runs = kept["runs"]
	bosses_beaten = beaten
	stories = told
	if not save():
		push_error("[RunProgress] 舊存檔讀進來了，但是新的存不回去")
	return ""


## 舊存檔裡的一串名字；不是一串、裡面不是字的都當成沒有。
static func _old_names(file: ConfigFile, key: String) -> Array[StringName]:
	var names: Array[StringName] = []
	var saved: Variant = file.get_value(SECTION, key, null)
	if saved is Array:
		for name: Variant in saved:
			if name is String:
				names.append(StringName(name))
	return names


## 每一項單獨看都對，合起來也要說得通。
func _find_mismatch() -> String:
	for id in bosses_beaten:
		if not RunData.is_boss_kind(id):
			return "打倒過的頭目不對 %s" % id
	for id in stories:
		if RunData.story(id).is_empty():
			return "看過的故事不對 %s" % id
	# 走過的站要是這一趟路線上的。
	var most_cards := 0
	var boon_stations := 0
	for i in path.size():
		if i >= RunData.STEPS:
			return "走過的站太多"
		var entry := RunData.station(path[i])
		if entry.is_empty() or not lineup(i + 1).has(entry):
			return "走過的站不對 %s" % path[i]
		boon_stations += int(entry.get("boon", false))
		# 這一站最多讓手上多幾張牌：打贏選一張（不給牌的站、頭目站沒有），商人兩張，怪事一張。
		match entry["kind"]:
			RunData.StationKind.FIGHT:
				most_cards += int(not entry.get("no_card", false))
			RunData.StationKind.SHOP:
				most_cards += 2
			RunData.StationKind.EVENT:
				most_cards += 1
	if (path.size() == RunData.STEPS) != won:
		return "走了 %d 站，跟有沒有贏對不上" % path.size()
	for id in perks + offer:
		if RunData.perk(id).is_empty() or (id in perks and id in offer):
			return "牌不對 %s" % id
	if state == State.SHOP:
		most_cards += 2
	if perks.size() > most_cards - int(state == State.PICK):
		return "手上的牌有 %d 張，比拿得到的還多" % perks.size()
	if state == State.PICK:
		if offer.is_empty() or offer.size() > RunData.OFFER_COUNT:
			return "待選的牌有 %d 張" % offer.size()
		if path.is_empty() or not RunData.station(path[-1])["kind"] in [RunData.StationKind.FIGHT, RunData.StationKind.EVENT]:
			return "這一站完了不會有牌選"
		if RunData.station(path[-1]).get("no_card", false):
			return "這一站打贏不給牌"
	elif not offer.is_empty():
		return "沒有在選牌，卻有待選的牌"
	if state == State.BOON and (path.is_empty() or not RunData.station(path[-1]).get("boon", false)):
		return "這一站完了不會有強化選"
	for id in boons:
		if RunData.boon(id).is_empty():
			return "強化不對 %s" % id
	# 每打贏一個給強化的頭目站最多多一個；正在選的那一個還沒拿到。
	if boons.size() > boon_stations - int(state == State.BOON):
		return "強化有 %d 個，比拿得到的還多" % boons.size()
	return _find_stop_mismatch()


## 正在打、正在逛、正在看的那一站，還有商人站的東西。
func _find_stop_mismatch() -> String:
	var wanted := {State.FIGHT: [RunData.StationKind.FIGHT, RunData.StationKind.BOSS], State.SHOP: [RunData.StationKind.SHOP], State.EVENT: [RunData.StationKind.EVENT]}
	if not wanted.has(state):
		if station != &"":
			return "沒有停在哪一站，卻有站名 %s" % station
	else:
		var entry := RunData.station(station)
		if entry.is_empty() or path.size() >= RunData.STEPS or not lineup(path.size() + 1).has(entry) or not entry["kind"] in wanted[state]:
			return "停在的站不對 %s" % station
	if state != State.SHOP:
		return "" if bought.is_empty() and shop_cards.is_empty() else "不在商人站，卻有商人的東西"
	if shop_cards.size() != 2:
		return "商人的牌有 %d 格" % shop_cards.size()
	for id in shop_cards:
		if id != &"" and RunData.perk(id).is_empty():
			return "商人的牌不對 %s" % id
	for id in bought:
		if RunData.good(id).is_empty():
			return "買過的東西不對 %s" % id
	return ""


static func _is_number(value: Variant, least: int, most: int) -> bool:
	return value is int and value >= least and value <= most
