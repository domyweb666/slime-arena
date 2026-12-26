class_name LeagueData
extends RefCounted
## 聯賽的數值表：四個場地、卡片、裝備。要調數字都改這裡，別的檔不要另外寫一份。
## 規格在 docs/羅馬競技場改造計畫-2026-12-24.md。

## 四個場地，由下往上打。win_goal 是贏幾場升級（最後一個場地是贏幾場破關）。每人一條命（lives 1）、沒有殺數目標（kills 0），活到最後一個才贏。
## opponent_hp 是一般對手的血：都是挨三下跳斬倒（跳斬 50），玩家基礎 150 也是三下。
## zone_pace 是縮圈時刻表的時間乘幾倍（GameConfig 的時刻表第一圈 45 秒才縮；一場只有十幾到三十幾秒，圈要早很多才用得到。第一圈開始縮是沙坑 10 秒、木造 13.5 秒、石造 19 秒、羅馬 22.5 秒）。
## difficulty 是這個場地的電腦多強（AIProfile.DIFFICULTY_TUNING 的哪一格），調 AI 的人改這一欄。
const VENUES: Array[Dictionary] = [
	{
		"id": "pit", "name": "鄉下沙坑", "fighters": 4, "kills": 0, "diameter": 16.0, "lives": 1, "win_goal": 2, "opponent_hp": 125, "zone_pace": 0.18, "elites": ["bull"],
		"difficulty": MatchSetup.Difficulty.EASY,
	},
	{
		"id": "wood", "name": "木造鬥場", "fighters": 6, "kills": 0, "diameter": 20.0, "lives": 1, "win_goal": 2, "opponent_hp": 125, "zone_pace": 0.24, "elites": ["net", "spin"],
		"difficulty": MatchSetup.Difficulty.NORMAL,
	},
	{
		"id": "stone", "name": "石造競技場", "fighters": 8, "kills": 0, "diameter": 24.0, "lives": 1, "win_goal": 3, "opponent_hp": 130, "zone_pace": 0.34, "elites": ["wall", "triple"],
		"difficulty": MatchSetup.Difficulty.HARD,
	},
	{
		"id": "rome", "name": "羅馬大競技場", "fighters": 10, "kills": 0, "diameter": 28.0, "lives": 1, "win_goal": 1, "opponent_hp": 130, "zone_pace": 0.42, "elites": ["crack", "spear", "champion"],
		"difficulty": MatchSetup.Difficulty.FINAL,
	},
]

## 效果的寫法（卡片與裝備共用）："add" 直接加減，"percent" 是原本數值的幾成；同一項的幾成先加在一起再乘。
## stat 是卡片上「現在幾、選了變幾」看哪一項屬性。weight 越大越常抽到；most 是最多拿幾張（0 = 不限）。
const CARDS: Array[Dictionary] = [
	{"id": "hp", "name": "血量 +20", "desc": "多挨幾下才會倒", "stat": &"max_hp", "add": {&"max_hp": 20.0}, "weight": 3, "most": 0},
	{"id": "slash_damage", "name": "跳斬傷害 +10", "desc": "跳過去砸得更痛", "stat": &"slash_damage", "add": {&"slash_damage": 10.0}, "weight": 3, "most": 0},
	{"id": "slash_range", "name": "跳斬距離 +10%", "desc": "可以跳得更遠", "stat": &"slash_range", "percent": {&"slash_range": 0.1}, "weight": 3, "most": 0},
	{"id": "slash_radius", "name": "跳斬範圍 +10%", "desc": "落地打到的圈更大", "stat": &"slash_radius", "percent": {&"slash_radius": 0.1}, "weight": 3, "most": 0},
	{"id": "slash_wait", "name": "跳斬少等 0.25 秒", "desc": "更快可以再跳一次", "stat": &"slash_charge_time", "add": {&"slash_charge_time": -0.25}, "weight": 3, "most": 0},
	{"id": "speed", "name": "跑速 +5%", "desc": "追得上，也躲得開", "stat": &"move_speed", "percent": {&"move_speed": 0.05}, "weight": 3, "most": 3},
	{"id": "heal", "name": "打倒對手回 15 血", "desc": "每打倒一個人就補血", "stat": &"kill_heal", "add": {&"kill_heal": 15.0}, "weight": 3, "most": 0},
	{"id": "slash_charge", "name": "跳斬多存 1 次", "desc": "都存滿的話，可以連著跳三次", "stat": &"slash_charges", "add": {&"slash_charges": 1.0}, "weight": 1, "most": 1},
	{"id": "shock", "name": "落地震盪", "desc": "被你跳斬打中的人會暈住", "book": SkillBook.Type.SHOCK, "weight": 1, "most": 1},
	{"id": "double", "name": "第二段斬", "desc": "跳斬落地後，可以馬上再跳一次", "book": SkillBook.Type.DOUBLE, "weight": 1, "most": 1},
	{"id": "chain", "name": "連鎖", "desc": "用跳斬打倒人，跳斬次數全部補滿", "book": SkillBook.Type.CHAIN, "weight": 1, "most": 1},
]
const OFFER_COUNT := 3
## 屬性怎麼寫給玩家看。
const STAT_FORMATS: Dictionary[StringName, String] = {
	&"max_hp": "%.0f", &"slash_damage": "%.0f", &"slash_charges": "%.0f 次", &"slash_range": "%.1f 公尺", &"slash_radius": "%.2f 公尺",
	&"slash_charge_time": "%.2f 秒", &"move_speed": "%.2f", &"kill_heal": "%.0f",
}
## 跳斬最短要等幾秒。
const SLASH_WAIT_MIN := 1.2
## 拿掉的卡 → 換成哪一張。舊存檔裡還有，讀檔時換掉（2026-12-26 普攻拿掉）。
const RETIRED_CARDS: Dictionary[String, String] = {"attack_damage": "slash_damage"}

const SLOT_SWORD := "sword"
const SLOT_HELMET := "helmet"
const SLOT_ARMOR := "armor"
## 第幾次升級拿哪一格的裝備。
const SLOTS: Array[String] = [SLOT_SWORD, SLOT_HELMET, SLOT_ARMOR]
const SLOT_NAMES: Dictionary[String, String] = {SLOT_SWORD: "大劍", SLOT_HELMET: "頭盔", SLOT_ARMOR: "護甲"}
const GEAR: Array[Dictionary] = [
	{"id": "sword_heavy", "slot": SLOT_SWORD, "name": "重劍", "lines": ["跳斬傷害 +10", "跳斬多等 0.2 秒"], "add": {&"slash_damage": 10.0, &"slash_charge_time": 0.2}},
	{"id": "sword_swift", "slot": SLOT_SWORD, "name": "輕劍", "lines": ["跳斬少等 0.2 秒", "跑速 +3%"], "add": {&"slash_charge_time": -0.2}, "percent": {&"move_speed": 0.03}},
	{"id": "helmet_wall", "slot": SLOT_HELMET, "name": "鐵面頭盔", "lines": ["血量 +30"], "add": {&"max_hp": 30.0}},
	{"id": "helmet_wing", "slot": SLOT_HELMET, "name": "飛翼頭盔", "lines": ["跳斬距離 +15%"], "percent": {&"slash_range": 0.15}},
	{"id": "armor_plate", "slot": SLOT_ARMOR, "name": "鐵甲", "lines": ["血量 +40", "跑速 -3%"], "add": {&"max_hp": 40.0}, "percent": {&"move_speed": -0.03}},
	{"id": "armor_light", "slot": SLOT_ARMOR, "name": "皮甲", "lines": ["跑速 +6%", "跳斬距離 +10%"], "percent": {&"move_speed": 0.06, &"slash_range": 0.1}},
]


static func venue_index(id: String) -> int:
	for i in VENUES.size():
		if VENUES[i]["id"] == id:
			return i
	return -1


## 找不到就是空的。
static func card(id: String) -> Dictionary:
	return _find(CARDS, id)


static func gear(id: String) -> Dictionary:
	return _find(GEAR, id)


static func gear_choices(slot: String) -> Array[Dictionary]:
	return GEAR.filter(func(entry: Dictionary) -> bool: return entry["slot"] == slot)


## 玩家帶著這些卡片與裝備上場的屬性。每次都從 GameConfig 重新算一份，不會改到 Cfg.data。
static func player_stats(cards: Array[String], gear_ids: Array[String]) -> FighterStats:
	var effects: Array[Dictionary] = []
	for id in cards:
		effects.append(card(id))
	for id in gear_ids:
		effects.append(gear(id))
	assert(not effects.has({}), "聯賽裡有不認得的卡片或裝備：%s／%s" % [cards, gear_ids])
	return stats_with(effects)


## 基本屬性加上這些效果（"add"、"percent"），同一個效果放幾次就算幾次。
static func stats_with(effects: Array[Dictionary]) -> FighterStats:
	var stats := base_stats()
	var added: Dictionary[StringName, float] = {}
	var percents: Dictionary[StringName, float] = {}
	for effect in effects:
		for stat: StringName in effect.get("add", {}):
			added[stat] = added.get(stat, 0.0) + effect["add"][stat]
		for stat: StringName in effect.get("percent", {}):
			percents[stat] = percents.get(stat, 0.0) + effect["percent"][stat]
	for stat: StringName in stats.stat_names():
		var base: float = stats.get(stat)
		var value: float = base * (1.0 + percents.get(stat, 0.0)) + added.get(stat, 0.0)
		stats.set(stat, roundi(value) if stats.get(stat) is int else value)
	stats.slash_charge_time = maxf(stats.slash_charge_time, SLASH_WAIT_MIN)
	return stats


## with_elites 關掉就沒有菁英，那幾個位子換成一般對手，人數不變（單場練習的選項，聯賽一律有）。
static func match_rules(venue: Dictionary, with_elites := true) -> MatchRules:
	var rules := MatchRules.create(venue["fighters"], venue["kills"], venue["diameter"], venue["lives"])
	if with_elites:
		rules.elites.assign(venue["elites"])
	rules.zone_time_scale = venue["zone_pace"]
	return rules


## 一條命的對戰每個人的基本屬性：跟 GameConfig 一樣，只有血量換成一條命用的那個數字。
static func base_stats() -> FighterStats:
	var stats := FighterStats.from_config(Cfg.data)
	stats.max_hp = Cfg.data.one_life_max_hp
	return stats


static func opponent_stats(venue: Dictionary) -> FighterStats:
	var stats := base_stats()
	stats.max_hp = venue["opponent_hp"]
	return stats


## 這張卡現在還抽得到嗎：招式卡、多存一次各一張、跑速三張；跳斬再等下去會比最短還短就不再出（卡上寫少等 0.25 秒就要真的少 0.25 秒）。
## 還沒選大劍時替輕劍留 0.2 秒（卡片先把等待時間降到底，那把劍就白拿了）。
static func can_offer(entry: Dictionary, cards: Array[String], gear_ids: Array[String]) -> bool:
	if entry["most"] > 0 and cards.count(entry["id"]) >= entry["most"]:
		return false
	if entry["id"] == "slash_wait":
		var chose_sword := gear_ids.any(func(id: String) -> bool: return gear(id)["slot"] == SLOT_SWORD)
		var reserved := 0.0 if chose_sword else 0.2
		var step: float = -entry["add"][&"slash_charge_time"]
		return player_stats(cards, gear_ids).slash_charge_time - reserved - step > SLASH_WAIT_MIN - 0.001
	return true


## 抽三張不一樣的，照 weight 決定多常出現。
static func draw_offer(cards: Array[String], gear_ids: Array[String]) -> Array[String]:
	var pool := CARDS.filter(func(entry: Dictionary) -> bool: return can_offer(entry, cards, gear_ids))
	assert(pool.size() >= OFFER_COUNT, "卡池不夠抽三張")
	var picked: Array[String] = []
	while picked.size() < OFFER_COUNT:
		var total := 0
		for entry in pool:
			total += entry["weight"]
		var roll := randi_range(1, total)
		for entry in pool:
			roll -= entry["weight"]
			if roll <= 0:
				picked.append(entry["id"])
				pool.erase(entry)
				break
	return picked


static func _find(list: Array[Dictionary], id: String) -> Dictionary:
	for entry in list:
		if entry["id"] == id:
			return entry
	return {}
