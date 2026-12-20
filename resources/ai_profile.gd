class_name AIProfile
extends Resource
## 一隻電腦的打法與參數。每隻電腦各拿一份，AIController 只讀這裡。
## 四種打法練出來的最強版放在 resources/ai/*.tres（tools/ai_train/ 訓練），困難直接用；
## 簡單、普通由它放慢反應、降低準度、少閃一點（DIFFICULTY_TUNING）。
## 直接 AIProfile.new() 拿到的是沒有特色的普通電腦（找最近的人打），自動試玩的單項測試用。

enum Style { HUNTER, AMBUSHER, COLLECTOR, STEADY }

const STYLE_NAMES := {
	Style.HUNTER: "獵人",
	Style.AMBUSHER: "埋伏",
	Style.COLLECTOR: "搶寶",
	Style.STEADY: "穩健",
}
## 命令列、參數檔裡的代號，也是 resources/ai/ 底下的檔名。
const STYLE_IDS := {
	Style.HUNTER: "hunter",
	Style.AMBUSHER: "ambusher",
	Style.COLLECTOR: "collector",
	Style.STEADY: "steady",
}
const STYLE_DIR := "res://resources/ai/"

## 每個參數的合法範圍。反應與瞄準時間的下限是刻意留的：再快就不像人（多米 2026-12-20）。
const LIMITS := {
	"aim_time_min": Vector2(0.2, 2.0),
	"aim_time_max": Vector2(0.2, 3.0),
	"aim_error": Vector2(0.0, 5.0),
	"lead_factor": Vector2(0.0, 1.0),
	"attack_range_ratio": Vector2(0.3, 1.0),
	"hesitation": Vector2(0.0, 3.0),
	"dodge_chance": Vector2(0.0, 1.0),
	"dodge_reaction": Vector2(0.18, 1.5),
	"bomb_dodge_reaction": Vector2(0.18, 1.0),
	"retarget_interval": Vector2(0.2, 5.0),
	"keep_distance_ratio": Vector2(0.2, 1.6),
	"strafe_time": Vector2(0.3, 4.0),
	"pickup_seek": Vector2(0.0, 24.0),
	"low_hp_weight": Vector2(0.0, 20.0),
	"punish_weight": Vector2(0.0, 12.0),
	"engage_patience": Vector2(0.0, 6.0),
	"home_radius": Vector2(1.0, 8.0),
	"ambush_patience": Vector2(2.0, 12.0),
	"ambush_rest": Vector2(0.5, 10.0),
	"loot_fight_range": Vector2(0.0, 7.0),
}
## 難度調整：aim_time_scale／_add 瞄準時間乘多少、加幾秒；aim_error_add 落點多偏幾公尺；lead_scale 預判打幾折；
## dodge_scale 閃避機率打幾折；reaction_add 閃避（含躲炸彈）反應慢幾秒；
## hesitation_add 冷卻好了多愣幾秒才出手；patience_scale 等破綻的時間打幾折（已經會愣了，不再等那麼久）；
## ambush_rest_add 埋伏出來活動多幾秒才回去躲。
## 穩健守在中間最常被打，照一樣的幅度調弱會一直死：閃避折扣開根號，反應與愣住只加 STEADY_EASE 倍。
## 數字是照「像新手的假玩家」的勝率調的（docs/電腦對手訓練報告-2026-12-20.md）。
const DIFFICULTY_TUNING := {
	MatchSetup.Difficulty.EASY: {
		"aim_time_scale": 1.9, "aim_time_add": 0.35, "aim_error_add": 2.4, "lead_scale": 0.1,
		"dodge_scale": 0.1, "reaction_add": 0.32, "hesitation_add": 1.7, "patience_scale": 0.4, "ambush_rest_add": 5.0,
	},
	MatchSetup.Difficulty.NORMAL: {
		"aim_time_scale": 1.55, "aim_time_add": 0.18, "aim_error_add": 1.5, "lead_scale": 0.35,
		"dodge_scale": 0.3, "reaction_add": 0.18, "hesitation_add": 1.0, "patience_scale": 0.6, "ambush_rest_add": 3.0,
	},
	MatchSetup.Difficulty.HARD: {
		"aim_time_scale": 1.0, "aim_time_add": 0.0, "aim_error_add": 0.0, "lead_scale": 1.0,
		"dodge_scale": 1.0, "reaction_add": 0.0, "hesitation_add": 0.0, "patience_scale": 1.0, "ambush_rest_add": 0.0,
	},
}

const STEADY_EASE := 0.4

@export var style := Style.HUNTER
@export_group("出手")
## 瞄準多久才出手（秒，隨機落在這個區間）。
@export var aim_time_min := 0.25
@export var aim_time_max := 0.65
## 落點的隨機偏差（公尺）。越大越不準。
@export var aim_error := 1.4
## 預判對手走位的程度（0 = 只瞄現在位置，1 = 完全預判）。
@export_range(0.0, 1.0) var lead_factor := 0.55
## 進到「最遠射程 × 這個比例」以內才出手。
@export_range(0.3, 1.0) var attack_range_ratio := 0.85
## 能出手之後先愣幾秒才開始瞄準。
@export var hesitation := 0.0
@export_group("閃避")
## 看到落點圈後會閃的機率，以及反應時間。
@export_range(0.0, 1.0) var dodge_chance := 0.45
@export var dodge_reaction := 0.18
## 看到炸彈預告圈罩到自己，過幾秒開始往圈外跑（一定會跑，不擲骰子）。
@export var bomb_dodge_reaction := 0.18
@export_group("走位與挑目標")
## 多久重新挑一次目標。
@export var retarget_interval := 1.2
## 冷卻中想跟目標保持的距離，占最遠射程的比例。
@export var keep_distance_ratio := 1.05
## 繞圈平均幾秒換一次方向。
@export var strafe_time := 2.1
## 冷卻中，這個距離內（公尺）有想要的技能書或問號箱就走過去撿。
@export var pickup_seek := 8.0
## 挑目標時，對方少掉的血（0～1）抵幾公尺距離。獵人很大。
@export var low_hp_weight := 0.0
## 挑目標時，剛跳斬完還在冷卻的人抵幾公尺距離。
@export var punish_weight := 0.0
## 目標沒有破綻（沒在冷卻、沒暈、血還多）時，最多等幾秒才主動出手。穩健很大。
@export var engage_patience := 0.0
@export_group("打法專用")
## 穩健：平常待在離圈心這麼近的範圍內（公尺）。
@export var home_radius := 3.0
## 埋伏：躲在草裡最多等幾秒沒人靠近，就出來主動打；出來打幾秒再回去躲。
@export var ambush_patience := 7.0
@export var ambush_rest := 4.0
## 搶寶：去撿東西的路上，敵人近到幾公尺內才停下來打。
@export var loot_fight_range := 3.5

## 模擬用的覆寫口（sim.gd 每場開打前寫進來）：不是空的就直接用這份名單，不抽打法、不看玩家的難度存檔。
static var sim_lineup: Array[AIProfile] = []


## 抽 count 隻不同打法的電腦（超過四隻才會重複），照難度調好。
static func pick_for_match(count: int, difficulty: MatchSetup.Difficulty) -> Array[AIProfile]:
	if not sim_lineup.is_empty():
		assert(sim_lineup.size() == count, "模擬名單要剛好 %d 隻，收到 %d 隻" % [count, sim_lineup.size()])
		return sim_lineup
	var styles: Array = Style.values()
	styles.shuffle()
	var picked: Array[AIProfile] = []
	for i in count:
		picked.append(load_style(styles[i % styles.size()]).tuned(DIFFICULTY_TUNING[difficulty]))
	return picked


## 讀一種打法練出來的參數（複製一份，改了不會動到檔案）。
static func load_style(which: Style) -> AIProfile:
	var path: String = STYLE_DIR + STYLE_IDS[which] + ".tres"
	var loaded := load(path) as AIProfile
	assert(loaded != null, "讀不到打法參數：%s" % path)
	assert(loaded.style == which, "%s 裡寫的打法不對" % path)
	var problem := loaded.find_problem()
	assert(problem == "", "%s 不合法：%s" % [path, problem])
	return loaded.duplicate() as AIProfile


## 照難度調整一份新的（鍵看 DIFFICULTY_TUNING），調完一律收回合法範圍內。
func tuned(tuning: Dictionary) -> AIProfile:
	var result := duplicate() as AIProfile
	result.aim_time_min = aim_time_min * tuning["aim_time_scale"] + tuning["aim_time_add"]
	result.aim_time_max = aim_time_max * tuning["aim_time_scale"] + tuning["aim_time_add"]
	result.aim_error = aim_error + tuning["aim_error_add"]
	result.lead_factor = lead_factor * tuning["lead_scale"]
	var steady := style == Style.STEADY
	var ease_share := STEADY_EASE if steady else 1.0
	var dodge_scale: float = tuning["dodge_scale"]
	result.dodge_chance = dodge_chance * (sqrt(dodge_scale) if steady else dodge_scale)
	result.dodge_reaction = dodge_reaction + tuning["reaction_add"] * ease_share
	result.bomb_dodge_reaction = bomb_dodge_reaction + tuning["reaction_add"] * ease_share
	result.hesitation = hesitation + tuning["hesitation_add"] * ease_share
	result.engage_patience = engage_patience * tuning["patience_scale"]
	result.ambush_rest = ambush_rest + tuning["ambush_rest_add"]
	for key: String in LIMITS:
		var limit: Vector2 = LIMITS[key]
		result.set(key, clampf(result.get(key), limit.x, limit.y))
	return result


## 參數有沒有超出範圍：沒問題回傳空字串，有問題回傳一句說明。
func find_problem() -> String:
	for key: String in LIMITS:
		var limit: Vector2 = LIMITS[key]
		var value: float = get(key)
		if not is_finite(value) or value < limit.x - 0.0001 or value > limit.y + 0.0001:
			return "%s 要在 %s～%s，收到 %s" % [key, limit.x, limit.y, value]
	if aim_time_min > aim_time_max:
		return "aim_time_min（%s）比 aim_time_max（%s）大" % [aim_time_min, aim_time_max]
	return ""
