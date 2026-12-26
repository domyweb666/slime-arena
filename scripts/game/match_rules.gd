class_name MatchRules
extends Resource
## 一場比賽的設定：幾個人、先拿幾殺贏（0 = 沒有殺數目標，活到最後才贏）、場地直徑幾公尺、每人幾條命。
## 要指定下一場：換到對戰場景之前設 MatchRules.next（「再來一局」沿用同一份）；沒指定就用 GameConfig 的預設。

const MIN_FIGHTERS := 3
const MAX_FIGHTERS := 10
const MIN_ARENA_DIAMETER := 12.0
const MAX_ARENA_DIAMETER := 40.0
const DEFAULT_ARENA_DIAMETER := 16.0
## lives 寫這個就是照 GameConfig.lives。
const DEFAULT_LIVES := 0

static var next: MatchRules

## 含玩家自己。
@export var fighter_count := 4
@export var kill_target := 6
## 圓形場地的直徑（公尺，牆內面到牆內面）。聯賽是 16、20、24、28。
@export var arena_diameter := DEFAULT_ARENA_DIAMETER
## 每人幾條命。聯賽與單場練習是 1；測試會給很多條做單項檢查。
@export var lives := DEFAULT_LIVES

## 縮圈時刻表的時間乘幾倍（1 = 照 GameConfig，小於 1 圈比較早來）。小場地人少、一場短，圈要早一點來才用得到；聯賽四個場地各寫在 LeagueData.VENUES 的 zone_pace。
@export var zone_time_scale := 1.0

## 這一場的菁英（EliteData 的 id），排在對手的最前面幾個。空的就是沒有。
@export var elites: Array[String] = []


static func create(fighters: int, kills: int, diameter := DEFAULT_ARENA_DIAMETER, life_count := DEFAULT_LIVES) -> MatchRules:
	assert(fighters >= MIN_FIGHTERS and fighters <= MAX_FIGHTERS, "人數要在 %d～%d 之間：%d" % [MIN_FIGHTERS, MAX_FIGHTERS, fighters])
	assert(kills >= 0, "獲勝擊殺數不可以是負的（0 = 沒有殺數目標）：%d" % kills)
	assert(life_count >= 0, "命數不可以是負的：%d" % life_count)
	assert(
		diameter >= MIN_ARENA_DIAMETER and diameter <= MAX_ARENA_DIAMETER,
		"場地直徑要在 %.0f～%.0f 公尺之間：%.1f" % [MIN_ARENA_DIAMETER, MAX_ARENA_DIAMETER, diameter],
	)
	var rules := MatchRules.new()
	rules.fighter_count = fighters
	rules.kill_target = kills
	rules.arena_diameter = diameter
	rules.lives = life_count
	return rules


## 這一場用的設定（每場一份新的，場上改了不會帶到下一場）。
static func for_match() -> MatchRules:
	if next != null:
		var rules := create(next.fighter_count, next.kill_target, next.arena_diameter, next.lives)
		rules.elites = next.elites.duplicate()
		rules.zone_time_scale = next.zone_time_scale
		assert(rules.elites.size() < rules.fighter_count, "菁英比對手還多：%s" % [rules.elites])
		return rules
	return create(Cfg.data.fighter_count, Cfg.data.kill_target, Cfg.data.arena_diameter)
