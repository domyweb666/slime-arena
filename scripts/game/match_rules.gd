class_name MatchRules
extends Resource
## 一場比賽的設定：幾個人、先拿幾殺贏（0 = 沒有殺數目標，活到最後才贏）、場地直徑幾公尺、每人幾條命。
## 要指定下一場：換到對戰場景之前設 MatchRules.next（「再來一局」沿用同一份）；沒指定就用 GameConfig 的預設。

## 最少兩個人（一對一）。聯賽、單場練習、命令列 --fighters 照舊最少 OLD_MIN_FIGHTERS 個。
const MIN_FIGHTERS := 2
const OLD_MIN_FIGHTERS := 3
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

@export_group("打進羅馬")
## 這一場是哪一站（RunData.STATIONS 的 id）；空的就不是「打進羅馬」。
@export var run_station := &""
## 場上的機關（Hazard.SCRIPTS 的 id）。
@export var hazards: Array[StringName] = []
## 每個對手是哪一種（RunData.KINDS 的 id），照對手的順序一格一個；空的就都是一般電腦。
@export var enemy_kinds: Array[StringName] = []
## 對手全部同一隊，一起打玩家。
@export var enemies_allied := false
## 觀眾會丟東西。
@export var crowd_drops := false
## 出問號箱、技能書、必殺球。
@export var classic_pickups := true


## least 是最少幾個人：要一對一的自己給 MIN_FIGHTERS。
static func create(fighters: int, kills: int, diameter := DEFAULT_ARENA_DIAMETER, life_count := DEFAULT_LIVES, least := OLD_MIN_FIGHTERS) -> MatchRules:
	assert(least >= MIN_FIGHTERS and fighters >= least and fighters <= MAX_FIGHTERS, "人數要在 %d～%d 之間：%d" % [least, MAX_FIGHTERS, fighters])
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
		var rules := create(next.fighter_count, next.kill_target, next.arena_diameter, next.lives, MIN_FIGHTERS)
		rules.elites = next.elites.duplicate()
		rules.zone_time_scale = next.zone_time_scale
		rules.run_station = next.run_station
		rules.hazards = next.hazards.duplicate()
		rules.enemy_kinds = next.enemy_kinds.duplicate()
		rules.enemies_allied = next.enemies_allied
		rules.crowd_drops = next.crowd_drops
		rules.classic_pickups = next.classic_pickups
		assert(rules.enemy_kinds.size() < rules.fighter_count, "對手的種類比對手還多：%s" % [rules.enemy_kinds])
		assert(rules.elites.size() < rules.fighter_count, "菁英比對手還多：%s" % [rules.elites])
		return rules
	return create(Cfg.data.fighter_count, Cfg.data.kill_target, Cfg.data.arena_diameter)
