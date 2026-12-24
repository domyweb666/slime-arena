class_name Achievements
extends RefCounted
## 成就：清單與判定。不碰畫面、不碰檔案（存檔在 AchievementProgress，畫面在 AchievementPage 與結算）。
## 加一個成就：LIST 加一行。stat 用 values_of() 算得出來的名字、goal 是要到多少，icon 是 AchievementBadge 認得的圖案。
## 順序就是成就頁的排法，一排 5 個。

## 「壓線」：贏的那一刻時間剩不到這麼多秒。
const CLOSE_CALL_SECONDS := 10.0
## 「全部打空」：一場至少跳這麼多下才算。
const MISS_MIN_SLASHES := 10

const LIST: Array[Dictionary] = [
	{"id": "hold", "name": "撐住了", "desc": "贏一場", "icon": "hold", "stat": "won", "goal": 1},
	{"id": "three", "name": "連贏三場", "desc": "連續贏 3 場", "icon": "three", "stat": "win_streak", "goal": 3},
	{"id": "clock", "name": "壓線", "desc": "剩不到 10 秒才贏", "icon": "clock", "stat": "close_call", "goal": 1},
	{"id": "alive", "name": "一次都沒死", "desc": "整場沒被打倒就贏", "icon": "alive", "stat": "deathless", "goal": 1},
	{"id": "two", "name": "一石二鳥", "desc": "一下砸中兩個", "icon": "two", "stat": "best_hit", "goal": 2},
	{"id": "crash", "name": "撞成一團", "desc": "打飛的人又撞到別人", "icon": "crash", "stat": "crashes", "goal": 1},
	{"id": "five", "name": "五連殺", "desc": "很快連續打倒 5 個", "icon": "five", "stat": "best_streak", "goal": 5},
	{"id": "fly", "name": "飛最遠", "desc": "一場被打飛 80 公尺", "icon": "fly", "stat": "flight", "goal": 80},
	{"id": "miss", "name": "全部打空", "desc": "一場跳 10 下以上沒打中任何人", "icon": "miss", "stat": "all_missed", "goal": 1},
	{"id": "again", "name": "再一場就好", "desc": "玩 50 場", "icon": "again", "stat": "plays", "goal": 50},
]
## 一場一場累積的：成就頁與「快拿到了」畫得出進度。
const COUNTED: Array[String] = ["win_streak", "plays"]


## 一場打完、progress 已經把這一場加進去之後呼叫：回傳這一場才拿到的（照清單順序），並記進 progress。
## run 是 AchievementStats.run_of(自己)。
static func check(progress: AchievementProgress, run: Dictionary) -> Array[Dictionary]:
	var values := values_of(progress, run)
	var fresh: Array[Dictionary] = []
	for entry in LIST:
		if progress.has(entry["id"]):
			continue
		if float(values[entry["stat"]]) >= float(entry["goal"]):
			progress.unlock(entry["id"])
			fresh.append(entry)
	return fresh


## 這一場每個 stat 的數字。
static func values_of(progress: AchievementProgress, run: Dictionary) -> Dictionary:
	var won: bool = run["won"]
	var values := counted_values(progress)
	values["won"] = int(won)
	values["close_call"] = int(won and float(run["time_left"]) < CLOSE_CALL_SECONDS)
	values["deathless"] = int(won and int(run["deaths"]) == 0)
	values["all_missed"] = int(int(run["slashes"]) >= MISS_MIN_SLASHES and int(run["hits"]) == 0)
	for stat: String in ["best_hit", "crashes", "best_streak", "flight"]:
		values[stat] = run[stat]
	return values


## 累積型現在的數字。
static func counted_values(progress: AchievementProgress) -> Dictionary:
	return {"win_streak": progress.win_streak, "plays": progress.plays}


static func find(id: String) -> Dictionary:
	for entry in LIST:
		if entry["id"] == id:
			return entry
	return {}


## 這個成就畫不畫得出進度（累積型、而且還沒拿到）。
static func shows_progress(progress: AchievementProgress, entry: Dictionary) -> bool:
	return entry["stat"] in COUNTED and not progress.has(entry["id"])


## 累積型現在幾分之幾，不超過目標。
static func amount(progress: AchievementProgress, entry: Dictionary) -> int:
	return mini(int(counted_values(progress)[entry["stat"]]), int(entry["goal"]))


## 「快拿到了」：還沒拿到、已經有進度的累積型，完成比例高的排前面，最多 count 個。
static func nearest(progress: AchievementProgress, count: int) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for entry in LIST:
		if shows_progress(progress, entry) and amount(progress, entry) > 0:
			list.append(entry)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(amount(progress, a)) / float(a["goal"]) > float(amount(progress, b)) / float(b["goal"])
	)
	return list.slice(0, count)
