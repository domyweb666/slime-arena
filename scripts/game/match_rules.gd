class_name MatchRules
extends Resource
## 一場比賽的設定：幾個人、先拿幾殺贏。
## 要指定下一場：換到對戰場景之前設 MatchRules.next（「再來一局」沿用同一份）；沒指定就用 GameConfig 的預設。

const MIN_FIGHTERS := 4
const MAX_FIGHTERS := 10

static var next: MatchRules

## 含玩家自己。
@export var fighter_count := 4
@export var kill_target := 6


static func create(fighters: int, kills: int) -> MatchRules:
	assert(fighters >= MIN_FIGHTERS and fighters <= MAX_FIGHTERS, "人數要在 %d～%d 之間：%d" % [MIN_FIGHTERS, MAX_FIGHTERS, fighters])
	assert(kills >= 1, "獲勝擊殺數至少要 1：%d" % kills)
	var rules := MatchRules.new()
	rules.fighter_count = fighters
	rules.kill_target = kills
	return rules


## 這一場用的設定（每場一份新的，場上改了不會帶到下一場）。
static func for_match() -> MatchRules:
	if next != null:
		return create(next.fighter_count, next.kill_target)
	return create(Cfg.data.fighter_count, Cfg.data.kill_target)
