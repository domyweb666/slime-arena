class_name AIProfile
extends Resource
## 一隻電腦的打法與參數。每隻電腦各拿一份，AIController 只讀這裡，不再讀 GameConfig 的 ai_*。
## pick_for_match() 每場隨機抽幾種不重複的打法，再照難度調整。

enum Style { HUNTER, AMBUSHER, COLLECTOR, STEADY }

const STYLE_NAMES := {
	Style.HUNTER: "獵人",
	Style.AMBUSHER: "埋伏",
	Style.COLLECTOR: "搶寶",
	Style.STEADY: "穩健",
}

@export var style := Style.HUNTER
@export var aim_time_min := 0.25
@export var aim_time_max := 0.65
@export var aim_error := 1.4
@export_range(0.0, 1.0) var lead_factor := 0.55
@export_range(0.3, 1.0) var attack_range_ratio := 0.85
@export_range(0.0, 1.0) var dodge_chance := 0.45
@export var dodge_reaction := 0.18
@export var retarget_interval := 1.2
@export var bomb_dodge_reaction := 0.15


## 抽 count 隻不同打法的電腦（超過四隻才會重複），照難度調好。
static func pick_for_match(count: int, _difficulty: MatchSetup.Difficulty) -> Array[AIProfile]:
	var styles: Array = Style.values()
	styles.shuffle()
	var picked: Array[AIProfile] = []
	for i in count:
		var profile := AIProfile.new()
		profile.style = styles[i % styles.size()]
		picked.append(profile)
	return picked
