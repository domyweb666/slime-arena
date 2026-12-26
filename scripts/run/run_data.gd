class_name RunData
extends RefCounted
## 「打進羅馬」的資料表：四站、規則、牌、對手、觀眾丟的東西。只有資料與查表，要調數字都改這裡。
## 牌的效果在 Perks，規則的效果在 Hazard，對手的行為在 EnemyKind，丟下來的東西在 CrowdDrop。

enum StationKind { FIGHT, REST, BOSS }
enum Rarity { COMMON, RARE, LEGEND }

## 打贏一場補多少、休息補多少（占血量上限）。
const WIN_HEAL := 0.15
const REST_HEAL := 0.4
## 頭盔：打倒一般對手、打倒頭目各拿幾個。
const LOOT_NORMAL := 1
const LOOT_BOSS := 3
const ARENA_DIAMETER := 16.0
const STEPS := 4
const OFFER_COUNT := 3
## 一般人的三選一，每張抽到各稀有度的機會（百分比）。
const RARITY_CHANCE: Dictionary[Rarity, float] = {Rarity.COMMON: 70.0, Rarity.RARE: 25.0, Rarity.LEGEND: 5.0}
const RARITY_NAMES: Dictionary[Rarity, String] = {Rarity.COMMON: "普通", Rarity.RARE: "稀有", Rarity.LEGEND: "傳說"}

## 站：step 是第幾站（1 起算）；fighters 含玩家；opponent_hp 是沒有自己血量的對手用的血；kinds 每個對手一格；
## elites 照 MatchRules.elites（頭目的體型、造型、招式走原本那套）；helmets 贏了多拿幾個；rare 三選一保證一張稀有以上；
## zone_pace 是縮圈時間乘幾倍；difficulty 是電腦多強。
const STATIONS: Array[Dictionary] = [
	{
		"id": &"sand", "step": 1, "kind": StationKind.FIGHT, "name": "沙坑", "line": "沒有特別規則",
		"fighters": 3, "opponent_hp": 100, "hazards": [], "kinds": [&"recruit", &"recruit"], "elites": [], "allied": false,
		"helmets": 0, "rare": false, "zone_pace": 0.4, "difficulty": MatchSetup.Difficulty.EASY,
	},
	{
		"id": &"spikes", "step": 2, "kind": StationKind.FIGHT, "name": "尖刺牆", "line": "撞上牆會扣血，你也一樣",
		"fighters": 4, "opponent_hp": 110, "hazards": [&"spikes"], "kinds": [&"recruit", &"recruit", &"recruit"], "elites": [], "allied": false,
		"helmets": 0, "rare": false, "zone_pace": 0.3, "difficulty": MatchSetup.Difficulty.EASY,
	},
	{
		"id": &"pit", "step": 2, "kind": StationKind.FIGHT, "name": "深坑", "line": "掉進中間的洞就出局",
		"fighters": 4, "opponent_hp": 110, "hazards": [&"pit"], "kinds": [&"recruit", &"recruit", &"recruit"], "elites": [], "allied": false,
		"helmets": 2, "rare": false, "zone_pace": 0.3, "difficulty": MatchSetup.Difficulty.EASY,
	},
	{
		"id": &"hard", "step": 3, "kind": StationKind.FIGHT, "name": "硬仗", "line": "尖刺牆，還有盾兵和炸彈兵",
		"fighters": 5, "opponent_hp": 110, "hazards": [&"spikes"], "kinds": [&"shield", &"bomber", &"recruit", &"recruit"], "elites": [], "allied": false,
		"helmets": 0, "rare": true, "zone_pace": 0.3, "difficulty": MatchSetup.Difficulty.NORMAL,
	},
	{
		"id": &"rest", "step": 3, "kind": StationKind.REST, "name": "休息", "line": "不用打，補一大口血",
	},
	{
		"id": &"boss", "step": 4, "kind": StationKind.BOSS, "name": "瘋牛", "line": "他帶了兩個小兵，三個一起打你",
		"fighters": 4, "opponent_hp": 90, "hazards": [], "kinds": [&"bull", &"recruit", &"recruit"], "elites": ["bull"], "allied": true,
		"helmets": 0, "rare": false, "zone_pace": 0.6, "difficulty": MatchSetup.Difficulty.NORMAL,
	},
]

const HAZARDS: Array[Dictionary] = [
	{"id": &"spikes", "name": "尖刺牆", "line": "撞上牆扣 30 血", "damage": 30},
	{"id": &"pit", "name": "深坑", "line": "掉進洞裡就出局", "diameter": 4.5},
]

const SCHOOLS: Dictionary[StringName, String] = {&"wall": "撞牆", &"crash": "撞人"}
const PERKS: Array[Dictionary] = [
	{"id": &"wall_hurt", "name": "撞牆更痛", "line": "撞牆的人多扣 25 血", "school": &"wall", "rarity": Rarity.COMMON},
	{"id": &"wall_daze", "name": "撞牆會暈", "line": "撞牆的人暈 1 秒", "school": &"wall", "rarity": Rarity.COMMON},
	{"id": &"wall_blast", "name": "撞牆爆炸", "line": "撞牆的人會炸開，波及旁邊的人", "school": &"wall", "rarity": Rarity.RARE},
	{"id": &"wall_triple", "name": "連彈三次", "line": "被砸飛的人在牆上彈三次，每次都算撞牆", "school": &"wall", "rarity": Rarity.LEGEND},
	{"id": &"crash_hurt", "name": "撞人更痛", "line": "被撞到的人多扣 20 血", "school": &"crash", "rarity": Rarity.COMMON},
	{"id": &"crash_far", "name": "撞了還飛", "line": "撞到人不會變慢，再多飛 3 公尺", "school": &"crash", "rarity": Rarity.COMMON},
	{"id": &"crash_chain", "name": "撞倒一串", "line": "被撞飛的人還能再撞下一個", "school": &"crash", "rarity": Rarity.RARE},
	{"id": &"crash_quake", "name": "全場震飛", "line": "一次跳斬撞到 3 個人，全場對手都震飛", "school": &"crash", "rarity": Rarity.LEGEND},
]

## 對手：hp 是 0 就用那一站的 opponent_hp。行為腳本在 EnemyKind.BEHAVIORS。
const KINDS: Array[Dictionary] = [
	{"id": &"recruit", "name": "新兵", "line": "只會普通跳斬", "hp": 0},
	{"id": &"shield", "name": "盾兵", "line": "正面砸不動，砸他背後", "hp": 90},
	{"id": &"bomber", "name": "炸彈兵", "line": "抱著炸彈追你，倒下也會炸", "hp": 50},
	{"id": &"bull", "name": "瘋牛", "line": "引他去撞牆，他會暈", "hp": 420},
	{"id": &"big", "name": "大塊頭", "line": "跳得慢，砸的圈很大", "hp": 200},
	{"id": &"monkey", "name": "瘦猴", "line": "會連跳兩下，一砸就飛", "hp": 85},
	{"id": &"lancer", "name": "矛兵", "line": "落地往前刺，從旁邊打他", "hp": 100},
]

## 觀眾丟的東西。
const DROPS: Array[Dictionary] = [
	{"id": &"chicken", "name": "雞腿", "line": "回血", "heal": 0.25},
	{"id": &"barrel", "name": "木桶", "line": "撞到就炸", "radius": 2.8, "damage": 45},
	{"id": &"drum", "name": "戰鼓", "line": "接下來三次跳斬不用等", "slashes": 3},
]


## 以下查表找不到都回傳空的。
static func station(id: StringName) -> Dictionary:
	return _find(STATIONS, id)


static func hazard(id: StringName) -> Dictionary:
	return _find(HAZARDS, id)


static func perk(id: StringName) -> Dictionary:
	return _find(PERKS, id)


static func kind(id: StringName) -> Dictionary:
	return _find(KINDS, id)


static func drop(id: StringName) -> Dictionary:
	return _find(DROPS, id)


## 第 step 站（1 起算）可以選哪幾個。
static func choices(step: int) -> Array[Dictionary]:
	return STATIONS.filter(func(entry: Dictionary) -> bool: return entry["step"] == step)


static func is_fight(entry: Dictionary) -> bool:
	return entry["kind"] != StationKind.REST


static func match_rules(entry: Dictionary) -> MatchRules:
	assert(is_fight(entry), "這一站不用打：%s" % entry["id"])
	var rules := MatchRules.create(entry["fighters"], 0, ARENA_DIAMETER, 1, MatchRules.MIN_FIGHTERS)
	rules.run_station = entry["id"]
	rules.zone_time_scale = entry["zone_pace"]
	rules.elites.assign(entry["elites"])
	rules.hazards.assign(entry["hazards"])
	rules.enemy_kinds.assign(entry["kinds"])
	rules.enemies_allied = entry["allied"]
	rules.crowd_drops = true
	rules.classic_pickups = false
	return rules


static func player_stats() -> FighterStats:
	return LeagueData.base_stats()


static func loot_for(victim: SlimeCharacter) -> int:
	return LOOT_NORMAL if victim.elite_id.is_empty() else LOOT_BOSS


## 抽三張不一樣、還沒拿過的牌。手上有某一派的牌，至少一張同派；want_rare 就至少一張稀有以上。
static func draw_offer(rng: RandomNumberGenerator, owned: Array[StringName], want_rare := false) -> Array[StringName]:
	var pool := PERKS.filter(func(entry: Dictionary) -> bool: return not entry["id"] in owned)
	assert(pool.size() >= OFFER_COUNT, "牌不夠抽三張")
	var schools := owned.map(func(id: StringName) -> StringName: return perk(id)["school"])
	var picked: Array[Dictionary] = []
	# 先抽一定要有的，再抽剩下的，最後洗牌。
	var same := pool.filter(func(entry: Dictionary) -> bool: return entry["school"] in schools)
	if not same.is_empty():
		_take(rng, same, pool, picked)
	var rares := pool.filter(_is_rare)
	if want_rare and not picked.any(_is_rare) and not rares.is_empty():
		_take(rng, rares, pool, picked)
	while picked.size() < OFFER_COUNT:
		_take(rng, pool, pool, picked)
	var ids: Array[StringName] = []
	while not picked.is_empty():
		ids.append(picked.pop_at(rng.randi_range(0, picked.size() - 1))["id"])
	return ids


static func _is_rare(entry: Dictionary) -> bool:
	return entry["rarity"] != Rarity.COMMON


## 從 from 照稀有度的機會抽一張（某個稀有度沒牌了，機會分給其他的），從 pool 拿走、放進 picked。
static func _take(rng: RandomNumberGenerator, from: Array[Dictionary], pool: Array[Dictionary], picked: Array[Dictionary]) -> void:
	var total := 0.0
	var groups: Dictionary[Rarity, Array] = {}
	for entry in from:
		var rarity: Rarity = entry["rarity"]
		if not groups.has(rarity):
			groups[rarity] = []
			total += RARITY_CHANCE[rarity]
		groups[rarity].append(entry)
	var roll := rng.randf() * total
	var chosen: Array = []
	for rarity in groups:
		chosen = groups[rarity]
		roll -= RARITY_CHANCE[rarity]
		if roll < 0.0:
			break
	var entry: Dictionary = chosen[rng.randi_range(0, chosen.size() - 1)]
	pool.erase(entry)
	picked.append(entry)


static func _find(list: Array[Dictionary], id: StringName) -> Dictionary:
	for entry in list:
		if entry["id"] == id:
			return entry
	return {}
