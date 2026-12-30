class_name AIProfile
extends Resource
## 一隻電腦的打法與參數。每隻電腦各拿一份，AIController 只讀這裡。
## 四種打法練出來的最強版放在 resources/ai/*.tres（tools/ai_train/ 訓練），困難直接用；
## 其他難度由它放慢反應、降低準度、少閃一點（DIFFICULTY_TUNING）。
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
	"dodge_reaction": Vector2(0.2, 1.5),
	"bomb_dodge_reaction": Vector2(0.2, 1.0),
	"retarget_interval": Vector2(0.2, 5.0),
	"keep_distance_ratio": Vector2(0.2, 1.6),
	"strafe_time": Vector2(0.3, 4.0),
	"pickup_seek": Vector2(0.0, 24.0),
	"low_hp_weight": Vector2(0.0, 20.0),
	"punish_weight": Vector2(0.0, 12.0),
	"engage_patience": Vector2(0.0, 6.0),
	"home_radius": Vector2(1.0, 8.0),
	"loot_fight_range": Vector2(0.0, 7.0),
	"punish_chance": Vector2(0.0, 1.0),
	"escape_chance": Vector2(0.0, 1.0),
	"max_on_target": Vector2(1.0, 9.0),
	"daze_interval": Vector2(1.0, 60.0),
	"daze_time": Vector2(0.0, 4.0),
}
## 難度調整：aim_time_scale／_add 瞄準時間乘多少、加幾秒；aim_error_add 落點多偏幾公尺；lead_scale 預判打幾折；
## dodge_scale 閃避機率打幾折；reaction_add 閃避（含躲炸彈）反應慢幾秒；
## hesitation_add 冷卻好了多愣幾秒才出手；patience_scale 等破綻的時間打幾折（已經會愣了，不再等那麼久）；
## punish_chance 別人跳斬打空、落地收招時，馬上跳過去罰他的機率；escape_scale 被圍時跳開的機率打幾折；
## max_on_target 同一個人最多被幾隻同時盯上；daze_interval、daze_time 平均每隔幾秒發呆幾秒（0 = 不發呆）。
## 穩健守在中間最常被打，照一樣的幅度調弱會一直死：閃避折扣開根號，反應與愣住只加 STEADY_EASE 倍。
## 數字原本是照「像新手的假玩家」的勝率調的（docs/電腦對手訓練報告-2026-12-20.md）；
## 2026-12-25 改成一條命、三下就倒之後，照聯賽四個場地的代打玩家勝率重調過（docs/聯賽平衡-一條命-2026-12-25.md）：
## 普通、困難、決賽出手更慢更偏，困難與決賽更會閃；簡單跟著再慢再偏一點，才維持一級比一級準。單場練習的難度也是讀這張表，一起變。
const DIFFICULTY_TUNING := {
	MatchSetup.Difficulty.EASY: {
		"aim_time_scale": 1.7, "aim_time_add": 0.5, "aim_error_add": 1.45, "lead_scale": 0.35,
		"dodge_scale": 0.1, "reaction_add": 0.3, "hesitation_add": 1.6, "patience_scale": 0.4,
		"punish_chance": 0.15, "escape_scale": 0.0, "max_on_target": 2.0, "daze_interval": 9.0, "daze_time": 1.2,
	},
	MatchSetup.Difficulty.NORMAL: {
		"aim_time_scale": 1.6, "aim_time_add": 0.5, "aim_error_add": 1.35, "lead_scale": 0.42,
		"dodge_scale": 0.2, "reaction_add": 0.2, "hesitation_add": 1.8, "patience_scale": 0.5,
		"punish_chance": 0.3, "escape_scale": 0.35, "max_on_target": 2.0, "daze_interval": 60.0, "daze_time": 0.0,
	},
	MatchSetup.Difficulty.HARD: {
		"aim_time_scale": 1.5, "aim_time_add": 0.47, "aim_error_add": 1.3, "lead_scale": 0.46,
		"dodge_scale": 0.35, "reaction_add": 0.15, "hesitation_add": 1.7, "patience_scale": 0.6,
		"punish_chance": 0.45, "escape_scale": 0.7, "max_on_target": 2.0, "daze_interval": 60.0, "daze_time": 0.0,
	},
	MatchSetup.Difficulty.FINAL: {
		"aim_time_scale": 1.35, "aim_time_add": 0.13, "aim_error_add": 0.85, "lead_scale": 0.58,
		"dodge_scale": 0.6, "reaction_add": 0.1, "hesitation_add": 1.4, "patience_scale": 0.7,
		"punish_chance": 0.6, "escape_scale": 1.0, "max_on_target": 2.0, "daze_interval": 60.0, "daze_time": 0.0,
	},
}

const STEADY_EASE := 0.4

## 強度階（打進羅馬的對手用，疊在難度表之後）：0、1、2 對應第一、二、三大關。關卡在站的資料寫 "ai_tier": 1 就是第 1 級，不寫是第 0 級。
## dodge_scale／dodge_floor 閃避機率乘幾倍、至少多少；hesitation_scale／hesitation_cap 冷卻好了愣幾秒：乘幾倍、最多幾秒；
## lead_scale 預判乘幾倍；aim_time_scale、aim_error_scale 瞄準時間與落點偏差乘幾倍；reaction_add 閃避反應加幾秒（負的是變快）；
## punish_add／punish_floor 罰打空的機率加多少、至少多少；open_wait_scale 目標落地硬直、暈著、剛砸空時，愣的時間只剩幾成；
## slam_chance 出手時把落點挪到「會把人往尖刺牆、洞、火、木桶、圈外砸」那一側的機率；snatch_chance 自己滿血也去搶雞腿的機率；
## team_gap 同隊有人跳出去之後，其他人隔幾秒才能再出手（TeamTurns）。同時出手的名額不分級，一律 2 個。
## 第 0 級全部用倍數、不設下限：簡單難度的站（第 1～3 站）只會強一點點。
const TIERS: Array[Dictionary] = [
	{
		"dodge_scale": 1.3, "dodge_floor": 0.0, "hesitation_scale": 0.75, "hesitation_cap": 3.0, "lead_scale": 1.25,
		"aim_time_scale": 1.0, "aim_error_scale": 1.0, "reaction_add": 0.0, "punish_add": 0.1, "punish_floor": 0.0,
		"open_wait_scale": 0.6, "slam_chance": 0.3, "snatch_chance": 0.2, "team_gap": 3.2,
	},
	{
		"dodge_scale": 1.3, "dodge_floor": 0.3, "hesitation_scale": 0.75, "hesitation_cap": 1.0, "lead_scale": 1.6,
		"aim_time_scale": 0.9, "aim_error_scale": 0.85, "reaction_add": -0.05, "punish_add": 0.1, "punish_floor": 0.5,
		"open_wait_scale": 0.35, "slam_chance": 0.6, "snatch_chance": 0.45, "team_gap": 2.9,
	},
	{
		"dodge_scale": 1.3, "dodge_floor": 0.45, "hesitation_scale": 0.75, "hesitation_cap": 0.5, "lead_scale": 2.0,
		"aim_time_scale": 0.75, "aim_error_scale": 0.7, "reaction_add": -0.1, "punish_add": 0.1, "punish_floor": 0.7,
		"open_wait_scale": 0.0, "slam_chance": 0.9, "snatch_chance": 0.75, "team_gap": 2.5,
	},
]
## 量測用：命令列（-- 後面）加 --ai-tier=0～2，這次執行每一站都用這一級，不看站的資料。
const TIER_FLAG := "--ai-tier="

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
@export var dodge_reaction := 0.2
## 看到炸彈預告圈罩到自己，過幾秒開始往圈外跑（一定會跑，不擲骰子）。
@export var bomb_dodge_reaction := 0.2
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
## 附近有人跳斬打空：趁他落地收招馬上跳過去罰他的機率（難度表直接給）。
@export_range(0.0, 1.0) var punish_chance := 0.4
@export_group("打法專用")
## 穩健：平常待在離圈心這麼近的範圍內（公尺）。
@export var home_radius := 3.0
## 搶寶：去撿東西的路上，敵人近到幾公尺內才停下來打。
@export var loot_fight_range := 3.5
@export_group("人多時")
## 被好幾個人圍住時，先跳開的機率。
@export_range(0.0, 1.0) var escape_chance := 0.7
## 同一個人已經被這麼多隻電腦盯上，就去找別人。
@export var max_on_target := 3.0
## 穩健守的地方從圈心偏多少（長度 0～1；1 = 偏到圈邊附近）。
@export var home_offset := Vector2.ZERO
@export_group("發呆")
## 平均每隔幾秒站著不動幾秒，被打到就醒。daze_time 是 0 就不發呆。
@export var daze_interval := 60.0
@export var daze_time := 0.0

@export_group("強度階")
## 下面三個由 for_tier 填；預設值是「沒有分級」（聯賽、單場練習、代打玩家），行為跟分級之前一樣。
## 目標落地硬直、暈著、剛砸空時，hesitation 只剩幾成。
@export_range(0.0, 1.0) var open_wait_scale := 1.0
## 出手時挑「把人往危險的地方砸」的落點的機率。
@export_range(0.0, 1.0) var slam_chance := 0.0
## 自己滿血也去搶雞腿的機率；負的是完全不理雞腿。
@export var snatch_chance := -1.0

## 每隻電腦各自隨機乘上 VARIED_SCALE 範圍裡的倍數（只動個性，不動反應快慢），同一種打法的兩隻才不會一模一樣。
const VARIED_KEYS: Array[String] = [
	"aim_error", "attack_range_ratio", "retarget_interval", "keep_distance_ratio", "strafe_time",
	"low_hp_weight", "punish_weight", "daze_interval",
]
const VARIED_SCALE := Vector2(0.8, 1.2)

## 模擬用的覆寫口（sim.gd 每場開打前寫進來）：不是空的就直接用這份名單，不抽打法、不看玩家的難度存檔。
static var sim_lineup: Array[AIProfile] = []


## 抽 count 隻不同打法的電腦（超過四隻才會重複），照難度調好，每隻再各自變動一點。
static func pick_for_match(count: int, difficulty: MatchSetup.Difficulty) -> Array[AIProfile]:
	if not sim_lineup.is_empty():
		assert(sim_lineup.size() == count, "模擬名單要剛好 %d 隻，收到 %d 隻" % [count, sim_lineup.size()])
		return sim_lineup
	return pick_tuned(count, DIFFICULTY_TUNING[difficulty])


static func pick_tuned(count: int, tuning: Dictionary) -> Array[AIProfile]:
	var styles: Array = Style.values()
	styles.shuffle()
	var picked: Array[AIProfile] = []
	for i in count:
		var profile := load_style(styles[i % styles.size()]).tuned(tuning)
		profile._vary()
		if count > styles.size():
			profile.home_offset = Vector2.from_angle(randf() * TAU) * sqrt(randf())
		picked.append(profile)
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


func _vary() -> void:
	for key in VARIED_KEYS:
		set(key, get(key) * randf_range(VARIED_SCALE.x, VARIED_SCALE.y))
	_clamp_to_limits()


func _clamp_to_limits() -> void:
	for key: String in LIMITS:
		var limit: Vector2 = LIMITS[key]
		set(key, clampf(get(key), limit.x, limit.y))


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
	result.punish_chance = tuning["punish_chance"]
	result.escape_chance = escape_chance * tuning["escape_scale"]
	result.max_on_target = tuning["max_on_target"]
	result.daze_interval = tuning["daze_interval"]
	result.daze_time = tuning["daze_time"]
	result._clamp_to_limits()
	return result


## 這一站的對手用第幾級：站的資料有 "ai_tier" 就照它，沒有是第 0 級；命令列有 --ai-tier= 就一律照命令列。
static func station_tier(station: Dictionary) -> int:
	var tier := int(station.get("ai_tier", 0))
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(TIER_FLAG):
			tier = argument.trim_prefix(TIER_FLAG).to_int()
	assert(tier >= 0 and tier < TIERS.size(), "強度階要是 0～%d，收到 %d" % [TIERS.size() - 1, tier])
	return clampi(tier, 0, TIERS.size() - 1)


## 照強度階調一份新的（已經照難度調過的拿來再調），調完收回合法範圍內。
func for_tier(tier: int) -> AIProfile:
	var data: Dictionary = TIERS[tier]
	var result := duplicate() as AIProfile
	result.dodge_chance = maxf(dodge_chance * data["dodge_scale"], data["dodge_floor"])
	result.hesitation = minf(hesitation * data["hesitation_scale"], data["hesitation_cap"])
	result.lead_factor = lead_factor * data["lead_scale"]
	result.aim_time_min = aim_time_min * data["aim_time_scale"]
	result.aim_time_max = aim_time_max * data["aim_time_scale"]
	result.aim_error = aim_error * data["aim_error_scale"]
	result.dodge_reaction = dodge_reaction + data["reaction_add"]
	result.punish_chance = maxf(punish_chance + data["punish_add"], data["punish_floor"])
	result.open_wait_scale = data["open_wait_scale"]
	result.slam_chance = data["slam_chance"]
	result.snatch_chance = data["snatch_chance"]
	result._clamp_to_limits()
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
