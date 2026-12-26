class_name CareerData
extends RefCounted
## 「打上去」試玩版的數值表：戰利品、沙坑五關、商店賣什麼、賣多少。要調數字都改這裡。
## 招式的名字與說明在 PlayerSkill.SKILLS，裝備與書的效果在 LeagueData，這裡只寫價格，不另外抄一份。

## 戰利品（頭盔）：自己打倒一般對手、打倒菁英、贏一場各拿幾個。輸了照樣留著。
const LOOT_NORMAL := 1
const LOOT_ELITE := 3
const LOOT_WIN := 2
## 打完一場至少拿幾個（不夠就補到這麼多）：剛開始就輸的人也買得起最便宜的東西。
const LOOT_LEAST := 2

const ARENA_NAME := "沙坑"
const ARENA_DIAMETER := 16.0
## 五關，由前往後打。fighters 含玩家自己；opponent_hp 是一般對手的血；zone_pace 是縮圈時間乘幾倍。
## difficulty 是電腦多強（AIProfile.DIFFICULTY_TUNING 的哪一格）。
const STAGES: Array[Dictionary] = [
	{"fighters": 3, "opponent_hp": 100, "zone_pace": 0.22, "elites": [], "difficulty": MatchSetup.Difficulty.EASY},
	{"fighters": 4, "opponent_hp": 120, "zone_pace": 0.22, "elites": [], "difficulty": MatchSetup.Difficulty.EASY},
	{"fighters": 4, "opponent_hp": 135, "zone_pace": 0.22, "elites": [], "difficulty": MatchSetup.Difficulty.NORMAL},
	{"fighters": 5, "opponent_hp": 150, "zone_pace": 0.22, "elites": [], "difficulty": MatchSetup.Difficulty.HARD},
	{"fighters": 5, "opponent_hp": 160, "zone_pace": 0.22, "elites": ["bull"], "difficulty": MatchSetup.Difficulty.HARD},
]

enum Kind { SKILL, BOOK, GEAR, ABILITY }

## 招式多少錢。招式表多了新的、這裡還沒寫，就用 SKILL_PRICE_DEFAULT。
const SKILL_PRICES: Dictionary[String, int] = {"whirl": 4, "spear": 5, "shield": 6}
const SKILL_PRICE_DEFAULT := 6
## 會改變跳斬的三張卡（LeagueData.CARDS 的 id），買了就一直有效。
const BOOK_PRICES: Dictionary[String, int] = {"shock": 7, "chain": 8, "double": 10}
const GEAR_PRICES: Dictionary[String, int] = {
	"sword_swift": 5, "sword_heavy": 6, "helmet_wall": 5, "helmet_wing": 6, "armor_light": 5, "armor_plate": 7,
}
## 能力：prices 有幾個就能買幾級，第幾個就是買第幾級的錢。效果的寫法跟 LeagueData.CARDS 一樣，一級加一次。
const ABILITIES: Array[Dictionary] = [
	{"id": "hp", "name": "血量", "stat": &"max_hp", "add": {&"max_hp": 15.0}, "prices": [2, 3, 4, 6, 8]},
	{"id": "slash_damage", "name": "跳斬傷害", "stat": &"slash_damage", "add": {&"slash_damage": 5.0}, "prices": [2, 3, 5, 7, 9]},
	{"id": "speed", "name": "跑速", "stat": &"move_speed", "percent": {&"move_speed": 0.04}, "prices": [2, 3, 5, 7]},
	{"id": "slash_wait", "name": "跳斬要等多久", "stat": &"slash_charge_time", "add": {&"slash_charge_time": -0.15}, "prices": [3, 5, 7, 9]},
]


static func ability(id: String) -> Dictionary:
	for entry in ABILITIES:
		if entry["id"] == id:
			return entry
	return {}


## 商店有沒有賣這個。
static func sells(id: String) -> bool:
	return not PlayerSkill.entry(id).is_empty() or BOOK_PRICES.has(id) or GEAR_PRICES.has(id) or not ability(id).is_empty()


static func kind(id: String) -> Kind:
	assert(sells(id), "商店沒有賣：%s" % id)
	if not PlayerSkill.entry(id).is_empty():
		return Kind.SKILL
	if BOOK_PRICES.has(id):
		return Kind.BOOK
	return Kind.GEAR if GEAR_PRICES.has(id) else Kind.ABILITY


## 這個東西的那一行資料（名字、說明、效果）。
static func item(id: String) -> Dictionary:
	match kind(id):
		Kind.SKILL:
			return PlayerSkill.entry(id)
		Kind.BOOK:
			return LeagueData.card(id)
		Kind.GEAR:
			return LeagueData.gear(id)
	return ability(id)


## 最多買幾次：能力看有幾級，其他都是一次。
static func most(id: String) -> int:
	return ability(id)["prices"].size() if kind(id) == Kind.ABILITY else 1


## 已經買了 bought 次，再買一次多少錢。
static func price(id: String, bought := 0) -> int:
	assert(bought < most(id), "%s 已經買滿了" % id)
	match kind(id):
		Kind.SKILL:
			return SKILL_PRICES.get(id, SKILL_PRICE_DEFAULT)
		Kind.BOOK:
			return BOOK_PRICES[id]
		Kind.GEAR:
			return GEAR_PRICES[id]
	return ability(id)["prices"][bought]


## 自己打倒這個人拿幾個頭盔。
static func loot_for(victim: SlimeCharacter) -> int:
	return LOOT_NORMAL if victim.elite_id.is_empty() else LOOT_ELITE


static func match_rules(stage: Dictionary) -> MatchRules:
	var rules := MatchRules.create(stage["fighters"], 0, ARENA_DIAMETER, 1)
	rules.elites.assign(stage["elites"])
	rules.zone_time_scale = stage["zone_pace"]
	return rules


## 帶著這些能力與裝備的屬性。levels 是能力 id → 買了幾級。
static func player_stats(levels: Dictionary[String, int], gear: Array[String]) -> FighterStats:
	var effects: Array[Dictionary] = []
	for id in levels:
		for i in levels[id]:
			effects.append(ability(id))
	for id in gear:
		effects.append(LeagueData.gear(id))
	return LeagueData.stats_with(effects)


## 這些東西裡的書，給 SkillInventory.keep_for_match。
static func books(ids: Array[String]) -> Array[SkillBook.Type]:
	var made: Array[SkillBook.Type] = []
	for id in ids:
		if BOOK_PRICES.has(id):
			made.append(LeagueData.card(id)["book"])
	return made
