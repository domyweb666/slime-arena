extends Node
## 全 AI 對戰模擬（量節奏用，正常遊玩不會載入）。
## 用法：godot --headless --fixed-fps 60 --path . -- --sim --sim-matches=30 --pickup-mode=books
## 四隻都由 AIController 控制（玩家那一格也換成 AI，由 GameManager 處理），一場接一場自動重開，
## 第 i 場的全域亂數種子固定是 i（三種模式用同一串種子）；--sim-seed=N 從 N 起算（平行跑、每批換種子用）。
## 電腦的打法：預設每場抽四種、普通難度（不看玩家存檔的難度）；--sim-difficulty=easy|normal|hard 換難度；
## --sim-profiles=檔案路徑 每一格自己指定（JSON：{"matches": [[四格], …]}，第 i 場用第 i 組、用完從頭輪）。
## 一格寫 {"style": "hunter", "difficulty": "hard", "params": {"aim_error": 0.5}, "tuning": {"dodge_scale": 0.5}, "label": "隨便取"}：
## 從 resources/ai/ 那種打法的參數開始，params 蓋掉個別參數，再照 difficulty 調（tuning 可以蓋掉難度表的個別數字）。
## "style": "plain" 是沒有特色的普通電腦（AIProfile 的預設值）。除了 style 都可以不寫，difficulty 不寫就是 hard。
## 規則跟正式對戰一樣：第一格（代打玩家）一倒下這場就結束。每場的 duration 是秒數、ended_by 是怎麼結束的、
## player_place 是第一格的名次、player_won 是他有沒有贏。
## --sim-venue=pit|wood|stone|rome 照聯賽的場地打（人數、殺數、大小、命數、對手血量、電腦強度）：第一格是代打玩家 PROXY，
## 帶這一級合理的卡片與裝備（VENUE_KIT，每場照遊戲裡的抽卡規則隨機抽三選一再隨機選）。--sim-proxy=rookie 換成像新手的代打玩家。
## --sim-kit=hp,hp,sword_heavy 代打玩家固定帶這幾張卡、這幾件裝備（比哪張卡強；none = 都不帶）。
## --sim-career=1～5 改打試玩版「打上去」的那一關（CareerData.STAGES），第一格是代打玩家（--sim-proxy 照樣能換）。
## --sim-career-owned=whirl,shock,sword_heavy,hp,hp 他買過的東西：招式帶最後一招、裝備每格穿最後一件、能力寫幾次就是幾級；不寫就是什麼都沒買。
## 每場多 career 一欄：第幾關、買了什麼、玩家親手打倒幾個（takedowns）、拿到幾個頭盔（loot）。--sim-override 可以改 "stage"（fighters、opponent_hp、zone_pace）與 "tuning"。
## --sim-run=站的 id（RunData.STATIONS，不含休息）改打「打進羅馬」的那一站，第一格是代打玩家（--sim-proxy 照樣能換）。
## --sim-run-cards=wall_hurt,crash_far 他手上的牌；--sim-run-hp=數字 他進場時剩幾滴血（不寫就是滿的）。
## --sim-run-boon=boon_chain 他帶的跳斬強化（RunData.BOONS 的 id）；不寫就是沒帶。
## --sim-run-cards=random:5 每場照種子抽 5 張（每張都是三選一再隨機拿一張，第 3 張起保證有稀有，跟整趟模擬一路拿牌差不多）；
## --sim-run-boon=random 每場照種子隨機帶一個強化。量「走到這一站的人手上大概有什麼」用。
## --sim-run-kinds=big,recruit,recruit 換掉那一站的對手（RunData.KINDS 的 id），寫幾個就幾個對手，其他照那一站。
## --sim-run-move=damage=28,wait=10:14 只在這次模擬改那一站帶隊的人或頭目的招式參數（EliteData 那一招本來就有的名字；兩個數字的用冒號隔開）。
## 開場都算完之後才蓋上去，所以圍攻那一站的打折不會再套一次，給的就是最後的數字。
## --sim-run-difficulty=easy|normal|hard|final 只在這次模擬改那一站電腦的強度（不寫就照那一站）。
## --sim-tour=趟數 整趟連著打（不用寫 --sim-matches）：代打玩家從第一大關第 1 站打到第三大關的頭目（共 RunData.STEPS 站），倒下就換下一趟。照 RunProgress 的規則走：
## 血帶到下一站、打贏補血、休息補血、每站打贏三選一隨機拿一張、打贏第一二大關的頭目各隨機拿一個強化；第二大關的頭目照種子抽。
## --sim-tour-path=random|fight|rest 有兩條路時怎麼選：隨機（預設）、能打就打、有不用打的路就走。
## 商人：買得起就依序買稀有牌、普通牌、雞腿（血不滿才買），頭盔只算這一趟賺的；怪事：貴族的禮物拿雞腿，其他一律選第二個（不要）。戰鼓不拿。
## 彙總的 tour 有通關率、acts 每一大關走到幾趟贏幾趟、倒在第幾站（整趟的順序）、通關時平均剩幾滴血、每一站打了幾場贏幾場與進場時平均幾滴血；run_rows 是每一趟。
## 每場多 run 一欄：哪一站、有沒有贏、剩幾滴血、打倒幾個、拿到幾個頭盔；彙總的 run 有贏的比例、贏的場平均剩血、一場幾秒。
## run 還有 hp_in 進場幾滴血、hurt 這一場被誰扣了幾滴（對手種類、move 招式、zone 圈外與規則、bomb 炸彈）、foes 每個對手打完剩幾滴。
## run 另外記代打玩家「連著挨打」最長幾秒：held_longest 是連續被打飛、暈著或被網住（跳不起來）的最長一段，
## held_locked_longest 只算被打飛與暈著（完全不能動），held_net_longest 是有被網住的那幾段裡最長的；彙總給最大值與平均。
## --sim-override=檔案路徑 這次模擬改數字，不動檔案（JSON：{"venue": {"lives": 8}, "tuning": {"aim_error_add": 1.0}, "config": {"respawn_delay": 1.5}, "elite": {"bull": {"damage": 35, "wait": [8, 12]}}}）。
## --sim-play-on=1 只給量測用：代打玩家倒下後不結束，其他人繼續打到剩一個（量「打到剩一人」的全長）。這時 ended_by 一律不是 player_down，
## 代打玩家活幾秒看 player_down_at（沒倒下是 -1），名次與 player_won 照樣算。
## --sim-out=名字 結果改寫到 .autotest/sim_<名字>.json（平行跑才不會互相蓋掉）。任何參數不合法都報錯結束。
## 加 --sim-cooldown=秒數 可以只在這次模擬改跳斬冷卻（比較不同冷卻用，不動設定檔）。跑完把每場明細與彙總寫到
## .autotest/sim_<模式>.json 後結束程式。
## 不加 --headless（有畫面）時，另外每 15 秒遊戲時間截一張圖到 .autotest/sim_<模式>_<秒>.png，
## 結果改寫到 .autotest/sim_<模式>_windowed.json（不蓋掉 headless 的結果）。
## 這裡只聽 GameEvents、讀狀態，不改任何戰鬥、道具、AI 的行為。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const OUT_DIR := "res://.autotest/"
const SIM_FLAG := "--sim"
const MATCHES_FLAG := "--sim-matches"
## 比較冷卻用：--sim-cooldown=秒數 只在這次模擬改跳斬冷卻，結果檔名多帶 _cd秒數。
const COOLDOWN_FLAG := "--sim-cooldown"
const SEED_FLAG := "--sim-seed"
const DIFFICULTY_FLAG := "--sim-difficulty"
const PROFILES_FLAG := "--sim-profiles"
const OUT_FLAG := "--sim-out"
const VENUE_FLAG := "--sim-venue"
const PROXY_FLAG := "--sim-proxy"
const KIT_FLAG := "--sim-kit"
const OVERRIDE_FLAG := "--sim-override"
const PLAY_ON_FLAG := "--sim-play-on"
const CAREER_FLAG := "--sim-career"
const CAREER_OWNED_FLAG := "--sim-career-owned"
const RUN_FLAG := "--sim-run"
const RUN_CARDS_FLAG := "--sim-run-cards"
const RUN_HP_FLAG := "--sim-run-hp"
const RUN_KINDS_FLAG := "--sim-run-kinds"
const RUN_BOON_FLAG := "--sim-run-boon"
const RUN_MOVE_FLAG := "--sim-run-move"
const RUN_DIFFICULTY_FLAG := "--sim-run-difficulty"
## --sim-run-cards=random:N、--sim-run-boon=random 的那個字；最多抽幾張；第幾張起（0 起算）三選一保證有稀有（整趟裡第 3 站硬仗起才有保證）。
const RUN_RANDOM := "random"
const RUN_RANDOM_MAX := 10
const RUN_RANDOM_RARE_FROM := 2
const TOUR_FLAG := "--sim-tour"
const TOUR_PATH_FLAG := "--sim-tour-path"
const TOUR_PATHS: Array[String] = ["random", "fight", "rest"]
## 整趟模擬自己的進度檔（不碰玩家的存檔）；最多幾趟。
const TOUR_SAVE := "user://sim_tour.cfg"
const TOUR_MAX := 1000
const VALUE_FLAGS: Array[String] = [RUN_DIFFICULTY_FLAG, TOUR_FLAG, TOUR_PATH_FLAG, RUN_FLAG, RUN_CARDS_FLAG, RUN_HP_FLAG, RUN_KINDS_FLAG, RUN_BOON_FLAG, RUN_MOVE_FLAG, MATCHES_FLAG, COOLDOWN_FLAG, SEED_FLAG, DIFFICULTY_FLAG, PROFILES_FLAG, OUT_FLAG, VENUE_FLAG, PROXY_FLAG, KIT_FLAG, OVERRIDE_FLAG, PLAY_ON_FLAG, CAREER_FLAG, CAREER_OWNED_FLAG]
const AUTOTEST_FLAG := "--autotest"
## 代打玩家：固定的打法，四個場地都一樣，拿來比難度。middle 是中等玩家，rookie 是第一次玩的人。只是近似，沒有拿真人比過。
const PROXY := {
	"middle": {
		"aim_time_min": 0.45, "aim_time_max": 0.95, "aim_error": 1.6, "lead_factor": 0.35, "hesitation": 0.45,
		"dodge_chance": 0.3, "dodge_reaction": 0.36, "bomb_dodge_reaction": 0.36, "retarget_interval": 1.5,
		"punish_chance": 0.35, "low_hp_weight": 3.0, "escape_chance": 0.4,
	},
	"rookie": {
		"aim_time_min": 0.5, "aim_time_max": 1.1, "aim_error": 2.0, "lead_factor": 0.2, "hesitation": 0.5,
		"dodge_chance": 0.15, "dodge_reaction": 0.4, "bomb_dodge_reaction": 0.4, "retarget_interval": 2.0,
		"punish_chance": 0.1, "escape_chance": 0.1,
	},
}
## 打到這個場地時手上有幾張卡（最少、最多）、幾件裝備。
const VENUE_KIT := {"pit": [0, 1, 0], "wood": [2, 3, 1], "stone": [4, 6, 2], "rome": [7, 7, 3]}
## 「擠成一團」：這麼近之內有幾個人（含自己），每幀取最擠的那一團。
const CLUMP_DISTANCE := 4.0
const PLAIN_STYLE := "plain"
const SEAT_KEYS: Array[String] = ["style", "difficulty", "params", "tuning", "label"]
## 「想走卻走不動」：搖桿推超過這麼多、速度卻低於 STUCK_SPEED。跟故意站著不動分開算。
const BLOCKED_INPUT := 0.5
## 血剩這個比例以下算殘血（跟 AIController.LOW_HP_RATIO 一樣，再挨一下就倒）。
const LOW_HP_RATIO := 0.5
## 「被圍毆」：活著、而且其他活著的人（至少兩個）全部以他為目標。
const GANG_MIN := 2
const MAX_MATCHES := 10000
const BAD_ARGUMENT_EXIT_CODE := 2
const FAILED_EXIT_CODE := 1
## 對戰結束後等多久（遊戲秒）再重開：要比 HUD 跳結算的 1.2 秒久，
## 不然 HUD 那個 await 會在自己被釋放後才醒來報錯。
const RESTART_DELAY := 1.6
## 加時賽保險：一場超過這麼久（遊戲秒）還沒分勝負就中止、標記起來。
const MATCH_TIME_CAP := 900.0
## 有畫面時每隔幾秒截一張圖。
const SHOT_INTERVAL := 15.0
## 「長空檔」：兩次命中之間超過這麼久。
const LONG_HIT_GAP := 5.0
## 「沒事做」：兩次主動行動之間超過這麼久。
const LONG_IDLE := 4.0
## 卡住偵測：自由狀態下速度低於這個值，連續超過 STUCK_MIN 秒就記一筆。
const STUCK_SPEED := 0.3
const STUCK_MIN := 2.0
## 比賽一半的時間點：90 秒，比賽提早結束就用該場一半。
const HALF_TIME := 90.0
const MODE_NAMES := {
	GameConfig.PickupMode.BOOKS_ONLY: "books",
	GameConfig.PickupMode.BOTH: "both",
	GameConfig.PickupMode.ITEMS_ONLY: "items",
}
const GROUNDED_STATES := [
	SlimeCharacter.State.FREE, SlimeCharacter.State.WINDUP,
	SlimeCharacter.State.RECOVERY, SlimeCharacter.State.STUNNED,
]

## 場景重載後這個腳本會重生，跨場的東西用 static 帶過去。
static var _parsed := false
static var _total := 0
## 目前第幾場（1 起算），也是這一場的亂數種子。
static var _index := 0
static var _results: Array[Dictionary] = []
static var _run_started_ms := 0
## 有給 --sim-cooldown 時是「_cd秒數」，加在結果檔名上。
static var _cooldown_tag := ""
## 第一場的種子、--sim-out 給的名字（空的就照模式取名）、沒給名單時的難度。
static var _first_seed := 1
static var _out_name := ""
static var _difficulty := MatchSetup.Difficulty.NORMAL
## --sim-profiles 讀進來、驗過的名單：每筆是四個 AIProfile；同一個位置的名稱在 _lineup_labels。
static var _lineups: Array = []
static var _lineup_labels: Array = []
## --sim-venue：這個場地的資料、代打玩家的打法；--sim-override 改過的難度調整（空的就照難度表）。
static var _venue := {}
static var _proxy := "middle"
## --sim-career：試玩版的哪一關（0 起算，-1 是沒有）、那一關的資料、代打玩家的進度（只拿來算身上有什麼，不讀也不寫存檔）。
static var _career_index := -1
static var _stage := {}
static var _career: CareerProgress
## --sim-run：哪一站（空的就不是）、代打玩家的牌、進場時的血（0 是滿的）。
static var _run_station := {}
static var _run_cards: Array[StringName] = []
static var _run_hp := 0
## --sim-run-boon：代打玩家帶的跳斬強化（空的是沒帶）。
static var _run_boon := &""
## 整趟連打時這一場帶的強化（一趟最多兩個）；單站模擬用上面那一個。
static var _run_boons: Array[StringName] = []
## --sim-run-cards=random:N 每場抽幾張（0 是照寫的牌）；--sim-run-boon=random 每場隨機帶一個強化。
static var _run_random_cards := 0
static var _run_random_boon := false
## --sim-run-move：帶隊的人或頭目的招式要改的參數（空的是不改）、命令列原本怎麼寫的。
static var _run_move := {}
static var _run_move_text := ""
## --sim-tour：整趟連著打的進度（null 就不是）、要跑幾趟、有兩條路時怎麼選、跑完的每一趟、打過的每一場。
static var _tour: RunProgress
static var _tour_total := 0
static var _tour_path := "random"
static var _tour_runs: Array[Dictionary] = []
static var _tour_fights: Array[Dictionary] = []
## --sim-kit 指定的卡片與裝備；沒指定就每場照 VENUE_KIT 抽。
static var _fixed_kit: PackedStringArray = []
static var _tuning := {}
## --sim-override 改過的菁英招式參數：id → {參數: 數字}。
static var _elite_changes := {}
## --sim-play-on：代打玩家倒下後繼續打完。
static var _play_on := false

var _gm: GameManager
var _cfg: GameConfig
var _match: MatchManager
var _chars: Array[SlimeCharacter] = []
var _windowed := false
var _ended := false
var _restarting := false
var _clock := 0.0
var _frames := 0
var _delta_min := INF
var _delta_max := 0.0
var _slowmo_frames := 0
var _match_started_ms := 0
var _next_shot := SHOT_INTERVAL
var _duration := 0.0
var _overtime := false
var _aborted := false
var _after_end := 0.0
## 決勝那一下的 slash_landed 已經記過了（它在 match_ended 之後才發）。
var _final_landing_seen := false

# 全場計數
var _slashes := 0
var _hit_landings := 0
var _victims_total := 0
var _hit_times: Array[float] = []
var _slash_kills := 0
var _zone_deaths := 0
## 死在圈外（圈外扣血）幾次、其中幾次是被打出圈（算打飛他的人的擊殺，也算在 slash_kills 裡）。
var _zone_outs := 0
var _ring_out_kills := 0
## 每筆 [時間, 擊殺者編號]
var _kill_log: Array = []
## 菁英的招式：id → 出幾次、有打中人的次數、總傷害。
var _moves := {}
var _move_landed := {}
## 打進羅馬：代打玩家這一場被誰扣了幾滴血（對手的種類 → 血；招式打的另外記在 move，圈外與規則扣的記在 zone，炸彈記在 bomb）。
var _run_hurt := {}
var _cards: Array[String] = []
var _gear: Array[String] = []
## 試玩版：代打玩家這場打倒人拿到幾個頭盔。
var _career_loot := 0
var _run_loot := 0
## 突然死亡把血改成一擊就倒之前，代打玩家剩幾滴（沒進突然死亡是 -1）；整趟模擬帶到下一站的是這個數字（跟 RunMatch 一樣）。
var _hp_before_sudden := -1
## 打進羅馬：代打玩家連著挨打（被打飛、暈著、被網住）到現在幾秒、這一段有沒有被網住、只算不能動的到現在幾秒，與各自最長的一段。
var _held_run := 0.0
var _held_netted := false
var _locked_run := 0.0
var _held_longest := 0.0
var _held_net_longest := 0.0
var _held_locked_longest := 0.0
## 每一格：活著時有幾隻電腦盯著他（人 × 秒）、最多同時幾隻；全場最擠的一團有幾個人（人 × 秒）。
var _watched_sum: Array[float] = []
var _watched_max: Array[int] = []
var _clump_sum := 0.0
var _kills: Array[int] = []
var _leader := -1
var _lead_changes := 0
var _books := 0
var _boxes := 0
var _item_used := {}
var _item_lost_on_death := {}
var _item_hold_times := {}
var _shield_blocks := 0
var _mine_triggers := 0
var _quake_uses := 0
var _quake_pushed := 0
var _grown_casts := 0
var _grown_hit_landings := 0
var _grown_victims := 0
# 必殺球與三連斬
var _orbs_warned := 0
var _orbs_spawned := 0
var _orb_hits := 0
var _orbs_broken := 0
var _orb_break_times: Array[float] = []
var _finishers_gained := 0
var _finisher_landings := 0
var _finisher_hit_landings := 0
var _finisher_kills := 0
## 三連斬怎麼沒的：用完／時間到／死掉（Finisher.EndReason 的小寫名字）。
var _finisher_ended := {"used": 0, "timeout": 0, "death": 0}
## 每次三連斬從拿到到沒了幾秒；拿到的時間照角色記。
var _finisher_hold_times: Array[float] = []
var _finisher_since := {}

# 每隻角色
var _anchor: Array[float] = []
var _life_start: Array[float] = []
var _alive_time: Array[float] = []
var _idle_intervals: Array = []
var _idle_censored: Array = []
var _idle_long_time: Array[float] = []
var _held_type: Array[int] = []
var _held_since: Array[float] = []
var _prev_state: Array[int] = []
var _prev_pos: Array[Vector3] = []
var _stuck_run: Array[float] = []
var _stuck_longest: Array[float] = []
var _stuck_long_total: Array[float] = []
var _stuck_long_count: Array[int] = []
var _deaths: Array[int] = []
## 打法驗收用，一隻一格：自己弄死自己（出圈，不算誰的擊殺）、撿了幾個、出手幾下、
## 出手時目標是殘血的幾下、打中幾個人、其中殘血幾個、離圈心距離 × 秒數、被幾下出手瞄準、被圍毆幾秒與最長一次、
## 想走卻走不動最長幾秒、看得到的殘血敵人在場時出手幾下。
var _ais: Array[AIController] = []
var _self_deaths: Array[int] = []
var _pickups: Array[int] = []
var _cast_count: Array[int] = []
var _casts_low_available: Array[int] = []
var _casts_at_low: Array[int] = []
var _victim_count: Array[int] = []
var _victims_low: Array[int] = []
var _center_time: Array[float] = []
var _aimed_by: Array[int] = []
var _others_casts_alive: Array[int] = []
var _gang_time: Array[float] = []
var _gang_run: Array[float] = []
var _gang_longest: Array[float] = []
var _gang_possible_time: Array[float] = []
var _blocked_run: Array[float] = []
var _blocked_longest: Array[float] = []
var _prev_hp: Array[float] = []

# 地上的書與箱子：instance id → { kind, t }
var _pickups_on_field := {}
var _book_wait: Array[float] = []
var _box_wait: Array[float] = []


## GameManager 建場景前呼叫：驗參數（只驗一次）、決定這是第幾場、固定亂數種子。
## 參數不合法就報錯、結束程式並回傳 false。
func prepare_match() -> bool:
	if not _parsed:
		if not _parse_arguments():
			return false
		_parsed = true
		_run_started_ms = Time.get_ticks_msec()
	_index += 1
	seed(_match_seed())
	if _tour != null:
		_tour_enter_fight()
	elif _run_random_cards > 0 or _run_random_boon:
		_draw_run_kit()
	if not _venue.is_empty():
		_prepare_venue()
	elif _career != null:
		MatchRules.next = CareerData.match_rules(_stage)
		AIProfile.sim_lineup = _proxy_lineup(_stage["fighters"])
	elif not _run_station.is_empty():
		MatchRules.next = RunData.match_rules(_run_station)
		AIProfile.sim_lineup = _proxy_lineup(_run_station["fighters"])
	elif _lineups.is_empty():
		AIProfile.sim_lineup = []
		AIProfile.sim_lineup = AIProfile.pick_for_match(MatchRules.for_match().fighter_count, _difficulty)
	else:
		AIProfile.sim_lineup.assign(_lineups[(_index - 1) % _lineups.size()])
	return true


## 聯賽場地的一場：第一格代打玩家，其他照這個場地的難度抽。
func _prepare_venue() -> void:
	MatchRules.next = LeagueData.match_rules(_venue)
	AIProfile.sim_lineup = _proxy_lineup(_venue["fighters"])
	if not _fixed_kit.is_empty():
		for id in _fixed_kit:
			if not LeagueData.card(id).is_empty():
				_cards.append(id)
			elif not LeagueData.gear(id).is_empty():
				_gear.append(id)
		return
	var kit: Array = VENUE_KIT[_venue["id"]]
	for i in kit[2]:
		_gear.append(LeagueData.gear_choices(LeagueData.SLOTS[i]).pick_random()["id"])
	for i in randi_range(kit[0], kit[1]):
		_cards.append(LeagueData.draw_offer(_cards, _gear).pick_random())


## 第一格代打玩家，其他照 _tuning 抽。
func _proxy_lineup(fighters: int) -> Array[AIProfile]:
	var proxy := AIProfile.new()
	for key: String in PROXY[_proxy]:
		proxy.set(key, PROXY[_proxy][key])
	var lineup: Array[AIProfile] = [proxy]
	lineup.append_array(AIProfile.pick_tuned(fighters - 1, _tuning))
	return lineup


## 讀 --sim-career 與 --sim-career-owned。沒問題回傳空字串，有問題回傳說明。
func _read_career(stage_text: String, owned_text: String) -> String:
	if not stage_text.is_valid_int() or stage_text.to_int() < 1 or stage_text.to_int() > CareerData.STAGES.size():
		return "--sim-career 要是 1～%d，收到：%s" % [CareerData.STAGES.size(), stage_text]
	_career_index = stage_text.to_int() - 1
	_stage = CareerData.STAGES[_career_index].duplicate()
	_tuning = AIProfile.DIFFICULTY_TUNING[_stage["difficulty"]].duplicate()
	_career = CareerProgress.new()
	for id in owned_text.split(",", false):
		if not CareerData.sells(id):
			return "--sim-career-owned 商店沒有賣：%s" % id
		if CareerData.kind(id) != CareerData.Kind.ABILITY:
			_career.owned.append(id)
			_career._put_on(id)
			continue
		_career.levels[id] = _career.levels.get(id, 0) + 1
		if _career.levels[id] > CareerData.most(id):
			return "--sim-career-owned 的 %s 最多 %d 級" % [id, CareerData.most(id)]
	return ""


## 讀 --sim-run 那三個。沒問題回傳空字串，有問題回傳說明。
func _read_run(station_text: String, cards_text: String, hp_text: String) -> String:
	_run_station = RunData.station(station_text)
	if _run_station.is_empty() or not RunData.is_fight(_run_station):
		return "--sim-run 沒有這一站，或不用打：%s" % station_text
	_tuning = AIProfile.DIFFICULTY_TUNING[_run_station["difficulty"]].duplicate()
	if cards_text.begins_with(RUN_RANDOM + ":"):
		var count_text := cards_text.trim_prefix(RUN_RANDOM + ":")
		if not count_text.is_valid_int() or count_text.to_int() < 1 or count_text.to_int() > RUN_RANDOM_MAX:
			return "--sim-run-cards=random:N 的 N 要是 1～%d，收到：%s" % [RUN_RANDOM_MAX, cards_text]
		_run_random_cards = count_text.to_int()
		cards_text = ""
	for id in cards_text.split(",", false):
		if RunData.perk(id).is_empty() or StringName(id) in _run_cards:
			return "--sim-run-cards 沒有這張牌，或寫了兩次：%s" % id
		_run_cards.append(StringName(id))
	if hp_text != "":
		var most := RunData.player_stats().max_hp
		if not hp_text.is_valid_int() or hp_text.to_int() < 1 or hp_text.to_int() > most:
			return "--sim-run-hp 要是 1～%d，收到：%s" % [most, hp_text]
		_run_hp = hp_text.to_int()
	return ""


## 讀 --sim-run-kinds，換掉這一站的對手。沒問題回傳空字串，有問題回傳說明。
func _read_run_kinds(text: String) -> String:
	var kinds: Array[StringName] = []
	for id in text.split(","):
		if RunData.kind(id).is_empty():
			return "--sim-run-kinds 沒有這種對手：%s" % id
		kinds.append(StringName(id))
	if kinds.size() + 1 < MatchRules.MIN_FIGHTERS or kinds.size() + 1 > MatchRules.MAX_FIGHTERS:
		return "--sim-run-kinds 對手要 %d～%d 個，收到 %d 個" % [MatchRules.MIN_FIGHTERS - 1, MatchRules.MAX_FIGHTERS - 1, kinds.size()]
	_run_station = _run_station.duplicate()
	_run_station["kinds"] = kinds
	_run_station["fighters"] = kinds.size() + 1
	return ""


## 讀 --sim-run-move，記下帶隊的人或頭目的招式要改的參數。沒問題回傳空字串，有問題回傳說明。
func _read_run_move(text: String) -> String:
	var elites: Array = _run_station["elites"]
	if elites.is_empty():
		return "--sim-run-move：這一站沒有帶隊的人或頭目"
	var base: Dictionary = EliteData.entry(elites[0])["move"]
	for part in text.split(","):
		var pair := part.split("=")
		if pair.size() != 2 or not base.has(pair[0]):
			return "--sim-run-move：%s 的招式沒有這個參數，或寫法不對：%s" % [elites[0], part]
		var old: Variant = base[pair[0]]
		var ends := pair[1].split(":")
		if old is Vector2 and ends.size() == 2 and ends[0].is_valid_float() and ends[1].is_valid_float():
			_run_move[pair[0]] = Vector2(ends[0].to_float(), ends[1].to_float())
		elif old is int and pair[1].is_valid_int():
			_run_move[pair[0]] = pair[1].to_int()
		elif old is float and pair[1].is_valid_float():
			_run_move[pair[0]] = pair[1].to_float()
		else:
			return "--sim-run-move：%s 的寫法不對（原本是 %s）：%s" % [pair[0], old, pair[1]]
	_run_move_text = text
	return ""


## 讀 --sim-override，改這次模擬用的數字。沒問題回傳空字串，有問題回傳說明。
func _apply_overrides(path: String) -> String:
	var root: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not root is Dictionary:
		return "%s 讀不到，或不是合法的 JSON 物件" % path
	for part: String in root:
		for key: String in root[part]:
			var value: Variant = root[part][key]
			match part:
				"venue" when _venue.has(key):
					_venue[key] = int(value) if _venue[key] is int else value
				"stage" when _stage.has(key) and value is float:
					_stage[key] = int(value) if _stage[key] is int else value
				"tuning" when _tuning.has(key) and value is float:
					_tuning[key] = value
				"config" when key in Cfg.data:
					# 陣列（縮圈時刻表那種）要照原本的型別放進去，直接 set 會被型別擋掉。
					if Cfg.data.get(key) is Array and value is Array:
						Cfg.data.get(key).assign(value)
					else:
						Cfg.data.set(key, value)
				"elite" when not EliteData.entry(key).is_empty() and value is Dictionary:
					var problem := _read_elite_changes(key, value)
					if problem != "":
						return problem
				_:
					return "不認得的項目：%s.%s" % [part, key]
	return ""


## 一個菁英要改的參數：名字要是本來就有的，兩個數字的（wait）寫成陣列。
func _read_elite_changes(id: String, changes: Dictionary) -> String:
	var data: Dictionary = EliteData.entry(id)["move"]
	var read := {}
	for key: String in changes:
		var value: Variant = changes[key]
		if not data.has(key):
			return "%s 沒有這個參數：%s" % [id, key]
		if data[key] is Vector2 and value is Array and value.size() == 2:
			read[key] = Vector2(value[0], value[1])
		elif value is float and (data[key] is int or data[key] is float):
			read[key] = int(value) if data[key] is int else value
		else:
			return "%s.%s 的寫法不對：%s" % [id, key, value]
	_elite_changes[id] = read
	return ""


## --sim-run-cards=random:N、--sim-run-boon=random：這一場的牌與強化照種子抽。
func _draw_run_kit() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_match_seed(), "run_kit"])
	if _run_random_cards > 0:
		_run_cards = []
		for i in _run_random_cards:
			var offer := RunData.draw_offer(rng, _run_cards, i >= RUN_RANDOM_RARE_FROM)
			if offer.is_empty():
				break
			_run_cards.append(offer[rng.randi_range(0, offer.size() - 1)])
	if _run_random_boon:
		_run_boon = RunData.BOONS[rng.randi_range(0, RunData.BOONS.size() - 1)]["id"]


## 這一場的亂數種子。
func _match_seed() -> int:
	return _first_seed + _index - 1


func _parse_arguments() -> bool:
	var arguments := OS.get_cmdline_user_args()
	if not (SIM_FLAG in arguments):
		return _reject("有 --sim 開頭的參數但沒有 --sim 本身：%s" % [arguments])
	if AUTOTEST_FLAG in arguments:
		return _reject("--sim 不能跟 --autotest 一起用")
	var values := {}
	for argument in arguments:
		if argument == SIM_FLAG or not argument.begins_with(SIM_FLAG):
			continue
		var flag := argument.get_slice("=", 0)
		if not flag in VALUE_FLAGS or not argument.contains("="):
			return _reject("不認得的模擬參數：%s（只有 --sim 與 %s，後面都要接 =值）" % [argument, "、".join(VALUE_FLAGS)])
		if values.has(flag):
			return _reject("%s 給了不只一次" % flag)
		values[flag] = argument.trim_prefix(flag + "=")
	if values.has(TOUR_PATH_FLAG) and not values.has(TOUR_FLAG):
		return _reject("--sim-tour-path 要跟 --sim-tour 一起用")
	if values.has(TOUR_FLAG):
		var tour_problem := _read_tour(values)
		if tour_problem != "":
			return _reject(tour_problem)
		# 一趟最多打 RunData.STEPS 場；跑滿趟數就停（_next_match）。
		values[MATCHES_FLAG] = str(_tour_total * RunData.STEPS)
	if values.has(RUN_DIFFICULTY_FLAG) and not values.has(RUN_FLAG):
		return _reject("--sim-run-difficulty 要跟 --sim-run 一起用")
	if not values.has(MATCHES_FLAG):
		return _reject("模擬要指定場數：--sim-matches=N")
	var count_text: String = values[MATCHES_FLAG]
	if not count_text.is_valid_int() or count_text.to_int() < 1 or count_text.to_int() > MAX_MATCHES:
		return _reject("--sim-matches 要是 1～%d 的整數，收到：%s" % [MAX_MATCHES, count_text])
	_total = count_text.to_int()
	if values.has(COOLDOWN_FLAG):
		var cooldown_text: String = values[COOLDOWN_FLAG]
		if not cooldown_text.is_valid_float() or cooldown_text.to_float() < 0.5 or cooldown_text.to_float() > 10.0:
			return _reject("--sim-cooldown 要是 0.5～10 的秒數，收到：%s" % cooldown_text)
		Cfg.data.slash_cooldown = cooldown_text.to_float()
		_cooldown_tag = "_cd" + cooldown_text
	if values.has(SEED_FLAG):
		var seed_text: String = values[SEED_FLAG]
		if not seed_text.is_valid_int() or seed_text.to_int() < 1:
			return _reject("--sim-seed 要是 1 以上的整數，收到：%s" % seed_text)
		_first_seed = seed_text.to_int()
	if values.has(OUT_FLAG):
		_out_name = values[OUT_FLAG]
		if RegEx.create_from_string("^[A-Za-z0-9_-]+$").search(_out_name) == null:
			return _reject("--sim-out 只能用英文、數字、底線、減號，收到：%s" % _out_name)
	if values.has(DIFFICULTY_FLAG):
		if values.has(PROFILES_FLAG):
			return _reject("--sim-difficulty 跟 --sim-profiles 不能一起用（難度寫在名單裡）")
		var found: Variant = MatchSetup.DIFFICULTY_IDS.find_key(values[DIFFICULTY_FLAG])
		if found == null:
			return _reject("--sim-difficulty 要是 easy、normal 或 hard，收到：%s" % values[DIFFICULTY_FLAG])
		_difficulty = found
	if values.has(VENUE_FLAG):
		if values.has(PROFILES_FLAG) or values.has(DIFFICULTY_FLAG):
			return _reject("--sim-venue 不能跟 --sim-profiles、--sim-difficulty 一起用")
		var index := LeagueData.venue_index(values[VENUE_FLAG])
		if index < 0:
			return _reject("--sim-venue 沒有這個場地：%s" % values[VENUE_FLAG])
		_venue = LeagueData.VENUES[index].duplicate()
		_tuning = AIProfile.DIFFICULTY_TUNING[_venue["difficulty"]].duplicate()
	if values.has(PROXY_FLAG):
		_proxy = values[PROXY_FLAG]
		if not PROXY.has(_proxy):
			return _reject("--sim-proxy 要是 %s，收到：%s" % ["、".join(PROXY.keys()), _proxy])
	if values.has(KIT_FLAG):
		_fixed_kit = values[KIT_FLAG].split(",")
		for id in _fixed_kit:
			if id != "none" and LeagueData.card(id).is_empty() and LeagueData.gear(id).is_empty():
				return _reject("--sim-kit 不認得：%s" % id)
	if values.has(CAREER_OWNED_FLAG) and not values.has(CAREER_FLAG):
		return _reject("--sim-career-owned 要跟 --sim-career 一起用")
	if values.has(CAREER_FLAG):
		for other: String in [VENUE_FLAG, PROFILES_FLAG, DIFFICULTY_FLAG, KIT_FLAG]:
			if values.has(other):
				return _reject("--sim-career 不能跟 %s 一起用" % other)
		var career_problem := _read_career(values[CAREER_FLAG], values.get(CAREER_OWNED_FLAG, ""))
		if career_problem != "":
			return _reject(career_problem)
	if not values.has(RUN_FLAG) and (values.has(RUN_CARDS_FLAG) or values.has(RUN_HP_FLAG) or values.has(RUN_KINDS_FLAG) or values.has(RUN_BOON_FLAG) or values.has(RUN_MOVE_FLAG)):
		return _reject("--sim-run-cards、--sim-run-hp、--sim-run-kinds、--sim-run-boon、--sim-run-move 要跟 --sim-run 一起用")
	if values.has(RUN_FLAG):
		for other: String in [VENUE_FLAG, PROFILES_FLAG, DIFFICULTY_FLAG, KIT_FLAG, CAREER_FLAG]:
			if values.has(other):
				return _reject("--sim-run 不能跟 %s 一起用" % other)
		var run_problem := _read_run(values[RUN_FLAG], values.get(RUN_CARDS_FLAG, ""), values.get(RUN_HP_FLAG, ""))
		if run_problem == "" and values.has(RUN_DIFFICULTY_FLAG):
			var level: Variant = MatchSetup.DIFFICULTY_IDS.find_key(values[RUN_DIFFICULTY_FLAG])
			if level == null:
				run_problem = "--sim-run-difficulty 要是 easy、normal、hard 或 final，收到：%s" % values[RUN_DIFFICULTY_FLAG]
			else:
				_tuning = AIProfile.DIFFICULTY_TUNING[level].duplicate()
		if run_problem == "" and values.has(RUN_KINDS_FLAG):
			run_problem = _read_run_kinds(values[RUN_KINDS_FLAG])
		if run_problem == "" and values.has(RUN_BOON_FLAG):
			if values[RUN_BOON_FLAG] == RUN_RANDOM:
				_run_random_boon = true
			elif not Boons.is_known(values[RUN_BOON_FLAG]):
				run_problem = "--sim-run-boon 沒有這個強化：%s" % values[RUN_BOON_FLAG]
			else:
				_run_boon = StringName(values[RUN_BOON_FLAG])
		if run_problem == "" and values.has(RUN_MOVE_FLAG):
			run_problem = _read_run_move(values[RUN_MOVE_FLAG])
		if run_problem != "":
			return _reject(run_problem)
	if values.has(OVERRIDE_FLAG):
		if _venue.is_empty() and _career == null:
			return _reject("--sim-override 要跟 --sim-venue 或 --sim-career 一起用")
		var override_problem := _apply_overrides(values[OVERRIDE_FLAG])
		if override_problem != "":
			return _reject("--sim-override：" + override_problem)
	if values.has(PLAY_ON_FLAG):
		if values[PLAY_ON_FLAG] != "1":
			return _reject("--sim-play-on 只能寫 =1，收到：%s" % values[PLAY_ON_FLAG])
		_play_on = true
	if values.has(PROFILES_FLAG):
		var problem := _load_lineups(values[PROFILES_FLAG])
		if problem != "":
			return _reject("--sim-profiles：" + problem)
	# 有畫面的那一場是拿來截圖的，截圖檔名只帶秒數，多場會互相蓋掉。
	if DisplayServer.get_name() != "headless" and _total != 1:
		return _reject("有畫面（沒加 --headless）時只能跑一場：--sim-matches=1")
	return true


## 讀 --sim-profiles 的名單，整份驗過才用。沒問題回傳空字串，有問題回傳說明。
func _load_lineups(path: String) -> String:
	if not FileAccess.file_exists(path):
		return "找不到檔案：%s" % path
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return "%s 第 %d 行不是合法的 JSON：%s" % [path, json.get_error_line(), json.get_error_message()]
	var root: Variant = json.data
	if not root is Dictionary or not root.get("matches") is Array or root["matches"].is_empty():
		return "最外層要是 {\"matches\": [[四格], …]}，而且至少一組"
	var seats := MatchRules.for_match().fighter_count
	for m: int in root["matches"].size():
		var lineup: Variant = root["matches"][m]
		if not lineup is Array or lineup.size() != seats:
			return "第 %d 組要剛好 %d 格" % [m + 1, seats]
		var profiles: Array[AIProfile] = []
		var labels: Array[String] = []
		for i: int in seats:
			var seat: Variant = lineup[i]
			var where := "第 %d 組第 %d 格" % [m + 1, i + 1]
			if not seat is Dictionary:
				return where + "要是物件"
			var problem := _read_seat(seat, profiles)
			if problem != "":
				return where + problem
			labels.append(str(seat.get("label", seat["style"])))
		_lineups.append(profiles)
		_lineup_labels.append(labels)
	return ""


## 讀一格，合法就把調好的 AIProfile 加進 into。沒問題回傳空字串，有問題回傳說明。
func _read_seat(seat: Dictionary, into: Array[AIProfile]) -> String:
	for key: Variant in seat:
		if not key in SEAT_KEYS:
			return "不認得的欄位：%s" % key
	var profile: AIProfile
	if seat.get("style") == PLAIN_STYLE:
		profile = AIProfile.new()
	else:
		var style: Variant = AIProfile.STYLE_IDS.find_key(seat.get("style"))
		if style == null:
			return "的 style 不認得：%s" % seat.get("style")
		profile = AIProfile.load_style(style)
	var difficulty: Variant = MatchSetup.DIFFICULTY_IDS.find_key(seat.get("difficulty", "hard"))
	if difficulty == null:
		return "的 difficulty 不認得：%s" % seat["difficulty"]
	var tuning: Dictionary = AIProfile.DIFFICULTY_TUNING[difficulty].duplicate()
	for part: String in ["params", "tuning"]:
		var overrides: Variant = seat.get(part, {})
		if not overrides is Dictionary:
			return "的 %s 要是物件" % part
		for key: Variant in overrides:
			if not (AIProfile.LIMITS if part == "params" else tuning).has(key):
				return "的 %s 沒有這個參數：%s" % [part, key]
			if not overrides[key] is float:
				return "的 %s.%s 要是數字" % [part, key]
			if part == "params":
				profile.set(key, overrides[key])
			else:
				tuning[key] = overrides[key]
	var problem := profile.find_problem()
	if problem != "":
		return "參數不合法：" + problem
	into.append(profile.tuned(tuning))
	return ""


func _reject(message: String) -> bool:
	push_error("[sim] 參數不合法：" + message)
	# 這時這個節點還沒進場景樹（get_tree() 是 null），從主迴圈拿 SceneTree 來結束。
	(Engine.get_main_loop() as SceneTree).quit(BAD_ARGUMENT_EXIT_CODE)
	return false


func _ready() -> void:
	_gm = get_parent() as GameManager
	assert(_gm != null, "Sim 必須掛在 GameManager 底下")
	_cfg = Cfg.data
	_match = _gm.match_manager
	_chars = _gm.characters
	if _play_on:
		# 沒有「玩家」，MatchManager 就照一般規則打到剩一個。
		_match.player = null
	assert(MODE_NAMES.has(_cfg.pickup_mode), "不認得的撿取模式：%d" % _cfg.pickup_mode)
	_windowed = DisplayServer.get_name() != "headless"
	# 比所有人都早跑：每幀先推時鐘、記下大家這一幀開始時的狀態。
	process_priority = -100
	_match_started_ms = Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	for character in _chars:
		assert(not character.is_local_player, "模擬時不該有本機玩家")
		var ai := _find_ai(character)
		assert(ai != null, "模擬時每一隻都要有 AIController：%s" % character.display_name)
		_ais.append(ai)
		for table: Array in [_self_deaths, _pickups, _cast_count, _casts_low_available, _casts_at_low, _victim_count, _victims_low, _aimed_by, _others_casts_alive]:
			table.append(0)
		for table: Array in [_center_time, _gang_time, _gang_run, _gang_longest, _gang_possible_time, _blocked_run, _blocked_longest]:
			table.append(0.0)
		_watched_sum.append(0.0)
		_watched_max.append(0)
		if not _venue.is_empty() or _career != null:
			_equip(character)
		elif not _run_station.is_empty() and character == _chars[0]:
			for id in _run_cards:
				character.perks.add(id)
			Boons.apply_all(character, _run_boons if _tour != null else [_run_boon])
			if _run_hp > 0:
				character.health.hp = _run_hp
		if not _run_move.is_empty() and not character.elite_id.is_empty():
			character.signature.data = character.signature.data.duplicate()
			character.signature.data.merge(_run_move, true)
		if not _run_station.is_empty() and character == _chars[0]:
			# 遊戲裡是 RunMatch.setup 做的，模擬沒有 RunMatch。
			RunMatch.soften_foes(_run_station, character)
		_prev_hp.append(character.health.ratio())
		_kills.append(0)
		_deaths.append(0)
		_anchor.append(0.0)
		_life_start.append(0.0)
		_alive_time.append(0.0)
		_idle_intervals.append([])
		_idle_censored.append([])
		_idle_long_time.append(0.0)
		_held_type.append(-1)
		_held_since.append(0.0)
		_prev_state.append(character.state)
		_prev_pos.append(character.global_position)
		_stuck_run.append(0.0)
		_stuck_longest.append(0.0)
		_stuck_long_total.append(0.0)
		_stuck_long_count.append(0)
	# 沒畫面就不用更新 HUD 與動作：快兩倍多，結果一模一樣。
	if not _windowed:
		_gm.hud.process_mode = Node.PROCESS_MODE_DISABLED
		for character in _chars:
			character.visual._player.active = false
	for type in PowerItem.all_types():
		_item_used[type] = 0
		_item_lost_on_death[type] = 0
		_item_hold_times[type] = []
	GameEvents.slash_started.connect(_on_slash_started)
	GameEvents.slash_landed.connect(_on_slash_landed)
	GameEvents.move_started.connect(func(who: SlimeCharacter) -> void:
		var row: Dictionary = _moves.get_or_add(who.elite_id, {"casts": 0, "hits": 0, "damage": 0})
		row["casts"] += 1
		_move_landed[who] = false
	)
	GameEvents.move_hit.connect(func(who: SlimeCharacter, _victim: SlimeCharacter, damage: int, _lethal: bool) -> void:
		_moves[who.elite_id]["damage"] += damage
		_moves[who.elite_id]["hits"] += int(not _move_landed[who])
		_move_landed[who] = true
	)
	if not _run_station.is_empty():
		GameEvents.character_hit.connect(func(victim: SlimeCharacter, attacker: SlimeCharacter, damage: int, _lethal: bool) -> void:
			if victim == _chars[0]:
				_add_run_hurt(String(attacker.kind.id) if attacker != null and attacker.kind != null else "none", damage)
		)
		GameEvents.move_hit.connect(func(_who: SlimeCharacter, victim: SlimeCharacter, damage: int, _lethal: bool) -> void:
			if victim == _chars[0]:
				_add_run_hurt("move", damage)
		)
		GameEvents.zone_burned.connect(func(victim: SlimeCharacter, damage: int) -> void:
			if victim == _chars[0]:
				_add_run_hurt("zone", damage)
		)
		GameEvents.bomb_damaged.connect(func(victim: SlimeCharacter, damage: int) -> void:
			if victim == _chars[0]:
				_add_run_hurt("bomb", damage)
		)
	GameEvents.character_died.connect(_on_character_died)
	GameEvents.zone_killed.connect(_on_zone_killed)
	GameEvents.character_respawned.connect(_on_character_respawned)
	GameEvents.book_acquired.connect(_on_book_acquired)
	GameEvents.item_acquired.connect(_on_item_acquired)
	GameEvents.item_used.connect(_on_item_used)
	GameEvents.shield_blocked.connect(_on_shield_blocked)
	GameEvents.mine_triggered.connect(_on_mine_triggered)
	_match.match_ended.connect(_on_match_ended)
	_match.death_resolved.connect(func(victim: SlimeCharacter, killer: SlimeCharacter, _out: bool) -> void:
		if killer == _chars[0] and victim != killer:
			_career_loot += CareerData.loot_for(victim)
			_run_loot += RunData.loot_for(victim)
	)
	# 模擬沒有自己的成就，結算畫面算不出來，也不用看：不讓 HUD 跳結算。
	_match.match_ended.disconnect(_gm.hud._on_match_ended)
	_match.sudden_death_started.connect(func(_fighters: Array[SlimeCharacter]) -> void:
		_overtime = true
		_hp_before_sudden = _chars[0].health.hp
	)
	var director := _gm.finisher_director
	director.orb_warned.connect(_on_orb_warned)
	director.orb_spawned.connect(_on_orb_spawned)
	director.orb_struck.connect(_on_orb_struck)
	director.finisher_gained.connect(_on_finisher_gained)
	director.finisher_ended.connect(_on_finisher_ended)
	GameEvents.slash_landed.connect(_on_finisher_landed)
	print("[sim] 第 %d/%d 場開始（模式 %s，種子 %d）" % [_index, _total, _mode_name(), _match_seed()])


## 聯賽場地、試玩版：第一格換上卡片與裝備的屬性，其他人換上這個場地的對手血量。
func _equip(character: SlimeCharacter) -> void:
	if character == _chars[0] and _career != null:
		character.stats = _career.player_stats()
		character.inventory.keep_for_match(CareerData.books(_career.owned))
		PlayerSkill.equip(character, _career.skill)
	elif character == _chars[0]:
		character.stats = LeagueData.player_stats(_cards, _gear)
		var books: Array[SkillBook.Type] = []
		for id in _cards:
			if LeagueData.card(id).has("book"):
				books.append(LeagueData.card(id)["book"])
		character.inventory.keep_for_match(books)
	else:
		character.stats = LeagueData.opponent_stats(_venue if _career == null else _stage)
		if not character.elite_id.is_empty():
			EliteData.apply_stats(character.stats, character.elite_id)
			character.signature.data = _elite_data(character.elite_id)
	character.health.setup(character.stats.max_hp)


## 這個菁英這次用的招式參數：--sim-override 的 elite 改過的蓋上去。
func _elite_data(id: String) -> Dictionary:
	var data: Dictionary = EliteData.entry(id)["move"].duplicate()
	data.merge(_elite_changes.get(id, {}), true)
	return data


func _find_ai(character: SlimeCharacter) -> AIController:
	for child in character.get_children():
		if child is AIController:
			return child
	return null


func _process(delta: float) -> void:
	if _ended:
		_after_end += delta
		if _after_end >= RESTART_DELAY and not _restarting:
			_restarting = true
			_next_match()
		return
	_clock += delta
	_frames += 1
	_delta_min = minf(_delta_min, delta)
	_delta_max = maxf(_delta_max, delta)
	if not is_equal_approx(Engine.time_scale, 1.0):
		_slowmo_frames += 1
	for i in _chars.size():
		var character := _chars[i]
		_track_stuck(i, character, delta)
		_prev_state[i] = character.state
		_prev_pos[i] = character.global_position
		_track_style(i, character, delta)
		_prev_hp[i] = character.health.ratio()
	_track_pickups_on_field()
	_track_clump(delta)
	if not _run_station.is_empty():
		_track_held(delta)
	if _windowed and _clock >= _next_shot:
		_shoot(int(round(_next_shot)))
		_next_shot += SHOT_INTERVAL
	if _clock > MATCH_TIME_CAP:
		push_error("[sim] 第 %d 場超過 %.0f 秒還沒結束（加時賽卡住？），中止這一場" % [_index, MATCH_TIME_CAP])
		_aborted = true
		_finish_match()


# ---------- 事件 ----------

func _on_slash_started(character: SlimeCharacter, _target: Vector3) -> void:
	if _ignored():
		return
	_slashes += 1
	_action(character)
	_count_aim(_chars.find(character))


func _on_slash_landed(attacker: SlimeCharacter, _center: Vector3, victims: Array, _kills_count: int) -> void:
	if _ended:
		return
	# 比賽已經分出勝負：只收決勝那一下的落地（它在 match_ended 之後才發），同一幀別人的落地不算。
	if _match.state == MatchManager.State.ENDED:
		if _final_landing_seen or attacker != _match.winner or _kills_count <= 0:
			return
		_final_landing_seen = true
	# 三連斬那幾下攻擊圈本來就放大，扣掉三連斬的倍數才看得出有沒有「變大」。
	var finisher_scale := _cfg.finisher_radius_scale if attacker.slash.last_cast_was_finisher() else 1.0
	var grown := attacker.slash.cast_radius() > _cfg.slash_radius * finisher_scale + 0.001
	if grown:
		_grown_casts += 1
	if victims.is_empty():
		return
	_hit_landings += 1
	_victims_total += victims.size()
	var hitter := _chars.find(attacker)
	for victim: SlimeCharacter in victims:
		_victim_count[hitter] += 1
		# 這一幀開始時的血（被打之前）。
		if _prev_hp[_chars.find(victim)] <= LOW_HP_RATIO:
			_victims_low[hitter] += 1
	_hit_times.append(_clock)
	if grown:
		_grown_hit_landings += 1
		_grown_victims += victims.size()


func _on_zone_killed(_victim: SlimeCharacter, killer: SlimeCharacter) -> void:
	if _ended or _match.state == MatchManager.State.ENDED:
		return
	_zone_outs += 1
	if killer != null:
		_ring_out_kills += 1


func _on_character_died(victim: SlimeCharacter, killer: SlimeCharacter) -> void:
	if _ended:
		return
	# 比賽已經分出勝負：只收決勝那一殺（MatchManager 有替他加到擊殺數的那一次），與讓這場結束的代打玩家倒下（掉出圈時沒有擊殺者）。
	var player_fall := _match.ended_by_player_down and victim == _match.player
	if _match.state == MatchManager.State.ENDED and not player_fall:
		if killer == null or killer.kills <= _kills[_chars.find(killer)]:
			return
	var v := _chars.find(victim)
	assert(v >= 0, "死掉的角色不在名單裡")
	_deaths[v] += 1
	if killer == null:
		_zone_deaths += 1
		_self_deaths[v] += 1
	else:
		var k := _chars.find(killer)
		assert(k >= 0, "擊殺者不在名單裡")
		_slash_kills += 1
		_kills[k] += victim.kill_worth
		_kill_log.append([_clock, k])
		_update_leader()
	# 身上的道具死掉就沒了。
	if _held_type[v] >= 0:
		_item_lost_on_death[_held_type[v]] += 1
		_held_type[v] = -1
	_close_life(v)


func _on_character_respawned(character: SlimeCharacter) -> void:
	if _ignored():
		return
	var i := _chars.find(character)
	_anchor[i] = _clock
	_life_start[i] = _clock


func _on_book_acquired(character: SlimeCharacter, _book_type: int) -> void:
	if _ignored():
		return
	_books += 1
	_pickups[_chars.find(character)] += 1
	_action(character)


func _on_item_acquired(character: SlimeCharacter, item_type: int) -> void:
	if _ignored():
		return
	_boxes += 1
	var i := _chars.find(character)
	_pickups[i] += 1
	_held_type[i] = item_type
	_held_since[i] = _clock
	_action(character)


func _on_item_used(character: SlimeCharacter, item_type: int) -> void:
	if _ignored():
		return
	var i := _chars.find(character)
	_item_used[item_type] += 1
	(_item_hold_times[item_type] as Array).append(_clock - _held_since[i])
	_held_type[i] = -1
	_action(character)
	if item_type == PowerItem.Type.QUAKE:
		_quake_uses += 1
		_count_quake_pushes(i)


func _on_shield_blocked(_defender: SlimeCharacter, _attacker: SlimeCharacter) -> void:
	if not _ignored():
		_shield_blocks += 1


func _on_mine_triggered(_victim: SlimeCharacter, _placer: SlimeCharacter, _at: Vector3) -> void:
	if not _ignored():
		_mine_triggers += 1


func _on_orb_warned(_point: Vector3) -> void:
	if not _ignored():
		_orbs_warned += 1


func _on_orb_spawned(_orb: FinisherOrb) -> void:
	if not _ignored():
		_orbs_spawned += 1


func _on_orb_struck(_orb: FinisherOrb, _attacker: SlimeCharacter, hits_left: int) -> void:
	if _ignored():
		return
	_orb_hits += 1
	if hits_left <= 0:
		_orbs_broken += 1
		_orb_break_times.append(_clock)


func _on_finisher_gained(character: SlimeCharacter) -> void:
	if _ignored():
		return
	_finishers_gained += 1
	_finisher_since[character] = _clock


func _on_finisher_ended(character: SlimeCharacter, reason: int) -> void:
	if _ignored():
		return
	_finisher_ended[Finisher.EndReason.keys()[reason].to_lower()] += 1
	if _finisher_since.has(character):
		_finisher_hold_times.append(_clock - float(_finisher_since[character]))
		_finisher_since.erase(character)


## 三連斬那幾下落地：幾下、幾下有打中人、打死幾個（決勝那一下在分出勝負之後才發，照樣算）。
func _on_finisher_landed(attacker: SlimeCharacter, _center: Vector3, victims: Array, kills_count: int) -> void:
	if _ended or not attacker.slash.last_cast_was_finisher():
		return
	_finisher_landings += 1
	if not victims.is_empty():
		_finisher_hit_landings += 1
	_finisher_kills += kills_count


## MatchManager 比我們早接上 character_died，決勝那一殺會在我們記到之前就發 match_ended；
## 延到這一幀最後再收尾，那一殺（同一下打中的其他人也一樣）才會記進來。
func _on_match_ended(_winner: SlimeCharacter) -> void:
	_finish_match.call_deferred()


# ---------- 量測細節 ----------

## 已經收尾，或比賽已經分出勝負（收尾延到這一幀最後，這段時間的事件不算進這一場）。
func _ignored() -> bool:
	return _ended or _match.state == MatchManager.State.ENDED


## 主動行動（出手、用道具、撿書、撿箱子）：結束上一段「沒事做」。
func _action(character: SlimeCharacter) -> void:
	var i := _chars.find(character)
	assert(i >= 0, "行動的角色不在名單裡")
	if _anchor[i] < 0.0:
		push_error("[sim] %s 死著卻有主動行動" % character.display_name)
		return
	var gap := _clock - _anchor[i]
	(_idle_intervals[i] as Array).append(gap)
	if gap > LONG_IDLE:
		_idle_long_time[i] += gap
	_anchor[i] = _clock


## 這條命結束（死亡或比賽結束）：最後一段沒等到下一個行動的空檔另外記。
func _close_life(i: int) -> void:
	if _anchor[i] < 0.0:
		return
	var gap := _clock - _anchor[i]
	(_idle_censored[i] as Array).append(gap)
	if gap > LONG_IDLE:
		_idle_long_time[i] += gap
	_alive_time[i] += _clock - _life_start[i]
	_anchor[i] = -1.0


## 擊殺數唯一最高的人換了才算換人；同分不算。
func _update_leader() -> void:
	var best := -1
	var best_kills := -1
	var tied := false
	for i in _kills.size():
		if _kills[i] > best_kills:
			best_kills = _kills[i]
			best = i
			tied = false
		elif _kills[i] == best_kills:
			tied = true
	if tied or best == _leader:
		return
	if _leader >= 0:
		_lead_changes += 1
	_leader = best


## 震地剛用掉：數有幾個人這一幀開始時站在地上、在範圍內，現在變成被擊飛。
func _count_quake_pushes(user: int) -> void:
	var center := _prev_pos[user]
	for i in _chars.size():
		if i == user:
			continue
		if _chars[i].state != SlimeCharacter.State.KNOCKBACK:
			continue
		if not (_prev_state[i] in GROUNDED_STATES):
			continue
		var offset := _prev_pos[i] - center
		offset.y = 0.0
		if offset.length() <= _cfg.quake_radius + 0.05:
			_quake_pushed += 1


## 這一下瞄的是誰：殘血的人在場時有沒有挑他、每個人被幾下出手瞄準。
func _count_aim(caster: int) -> void:
	_cast_count[caster] += 1
	var target := _ais[caster]._target
	var low_seen := false
	for i in _chars.size():
		if i == caster or not _chars[i].is_alive():
			continue
		_others_casts_alive[i] += 1
		if _chars[i] == target:
			_aimed_by[i] += 1
		if _chars[i].health.ratio() <= LOW_HP_RATIO and _ais[caster]._is_valid_enemy(_chars[i]):
			low_seen = true
	if low_seen and target != null:
		_casts_low_available[caster] += 1
		if target.health.ratio() <= LOW_HP_RATIO:
			_casts_at_low[caster] += 1


func _track_clump(delta: float) -> void:
	var most := 0
	for one in _chars:
		if not one.is_alive():
			continue
		var count := 0
		for other in _chars:
			if other.is_alive() and one.flat_distance_to(other.global_position) <= CLUMP_DISTANCE:
				count += 1
		most = maxi(most, count)
	_clump_sum += most * delta


## 怎麼結束的：代打玩家（第一格）倒下、有人拿滿（有殺數目標才有）、剩一個人。
## 代打玩家倒下時只剩另一個人也算 player_down。進過突然死亡看 overtime 那一欄。
func _ended_by() -> String:
	if _aborted:
		return "aborted"
	if _match.ended_by_player_down:
		return "player_down"
	if _match.rules.kill_target > 0 and _match.winner != null and _match.winner.kills >= _match.rules.kill_target:
		return "kills"
	return "last_one"


## 每幀累計：離圈心、被圍毆、想走卻走不動。
func _track_style(i: int, character: SlimeCharacter, delta: float) -> void:
	var blocked := character.state == SlimeCharacter.State.FREE and character.move_input.length() > BLOCKED_INPUT
	if blocked and _stuck_run[i] > 0.0:
		_blocked_run[i] += delta
		_blocked_longest[i] = maxf(_blocked_longest[i], _blocked_run[i])
	else:
		_blocked_run[i] = 0.0
	if not character.is_alive():
		_gang_run[i] = 0.0
		return
	_center_time[i] += character.flat_distance_to(_gm.safe_zone.center) * delta
	var others := 0
	var on_me := 0
	for j in _chars.size():
		if j == i or not _chars[j].is_alive():
			continue
		others += 1
		if _ais[j]._target == character:
			on_me += 1
	_watched_sum[i] += on_me * delta
	_watched_max[i] = maxi(_watched_max[i], on_me)
	if others >= GANG_MIN:
		_gang_possible_time[i] += delta
	if others >= GANG_MIN and on_me == others:
		_gang_time[i] += delta
		_gang_run[i] += delta
		_gang_longest[i] = maxf(_gang_longest[i], _gang_run[i])
	else:
		_gang_run[i] = 0.0


## 代打玩家連著挨打：被打飛、暈著（完全不能動），或被網住（跳不起來）。中間只要有一幀能自由動就算斷掉。
func _track_held(delta: float) -> void:
	var me := _chars[0]
	var locked := me.is_alive() and me.state in [SlimeCharacter.State.KNOCKBACK, SlimeCharacter.State.STUNNED]
	var netted := me.is_alive() and me.limits.has(StatusLimits.Kind.NETTED)
	_locked_run = _locked_run + delta if locked else 0.0
	_held_locked_longest = maxf(_held_locked_longest, _locked_run)
	if not locked and not netted:
		_held_run = 0.0
		_held_netted = false
		return
	_held_run += delta
	_held_netted = _held_netted or netted
	_held_longest = maxf(_held_longest, _held_run)
	if _held_netted:
		_held_net_longest = maxf(_held_net_longest, _held_run)


func _track_stuck(i: int, character: SlimeCharacter, delta: float) -> void:
	var moved := character.global_position - _prev_pos[i]
	moved.y = 0.0
	var free := character.state == SlimeCharacter.State.FREE and not character.controls_locked
	if free and delta > 0.0 and moved.length() / delta < STUCK_SPEED:
		_stuck_run[i] += delta
		return
	_end_stuck_run(i)


func _end_stuck_run(i: int) -> void:
	var run := _stuck_run[i]
	_stuck_run[i] = 0.0
	_stuck_longest[i] = maxf(_stuck_longest[i], run)
	if run >= STUCK_MIN:
		_stuck_long_total[i] += run
		_stuck_long_count[i] += 1


func _track_pickups_on_field() -> void:
	var seen := {}
	for node in get_tree().get_nodes_in_group(BookPickup.GROUP):
		seen[node.get_instance_id()] = "book"
	for node in get_tree().get_nodes_in_group(ItemBox.GROUP):
		seen[node.get_instance_id()] = "box"
	for id: int in seen:
		if not _pickups_on_field.has(id):
			var node := instance_from_id(id) as Node3D
			_pickups_on_field[id] = {"kind": seen[id], "t": _clock, "pos": node.global_position}
	for id: int in _pickups_on_field.keys():
		if seen.has(id):
			continue
		var entry: Dictionary = _pickups_on_field[id]
		var wait: float = _clock - entry["t"]
		if entry["kind"] == "book":
			_book_wait.append(wait)
		else:
			_box_wait.append(wait)
		_pickups_on_field.erase(id)


func _shoot(second: int) -> void:
	await DrawnFrame.wait(get_tree())
	var image := get_viewport().get_texture().get_image()
	var path := ProjectSettings.globalize_path(OUT_DIR + "sim_%s_%d.png" % [_mode_name(), second])
	var error := image.save_png(path)
	if error != OK:
		push_error("[sim] 截圖失敗：%s（%s）" % [path, error_string(error)])


# ---------- 一場結束 ----------

func _finish_match() -> void:
	if _ended:
		return
	_ended = true
	_duration = _clock
	for i in _chars.size():
		_close_life(i)
		_end_stuck_run(i)
	# 自己數的擊殺要跟角色身上的一致，不一致代表事件漏聽或重複。
	for i in _chars.size():
		if _kills[i] != _chars[i].kills:
			push_error("[sim] 第 %d 場 %s 擊殺數對不上：事件數 %d，角色身上 %d" % [_index, _chars[i].display_name, _kills[i], _chars[i].kills])
	var record := _build_record()
	_results.append(record)
	if _tour != null:
		_tour_after_fight(record)
	print("[sim] 第 %d 場結束：%.1f 秒，冠軍 %s %d 殺，時間到=%s，真實耗時 %.2f 秒" % [
		_index, _duration, record["winner_name"], record["winner_kills"], record["time_up"],
		record["real_seconds"],
	])


func _next_match() -> void:
	if _index < _total and (_tour == null or _tour_runs.size() < _tour_total):
		get_tree().reload_current_scene()
		return
	_write_results()


func _build_record() -> Dictionary:
	var minutes := _duration / 60.0
	var winner_index := _chars.find(_match.winner) if _match.winner != null else -1
	var final_kills: Array[int] = _kills.duplicate()
	var sorted_kills := final_kills.duplicate()
	sorted_kills.sort()

	# 命中空檔
	var gaps: Array[float] = []
	for i in range(1, _hit_times.size()):
		gaps.append(_hit_times[i] - _hit_times[i - 1])
	var segments: Array[float] = []
	var last := 0.0
	for t in _hit_times:
		segments.append(t - last)
		last = t
	segments.append(_duration - last)
	var long_gap_time := 0.0
	var longest_stretch := 0.0
	for segment in segments:
		longest_stretch = maxf(longest_stretch, segment)
		if segment > LONG_HIT_GAP:
			long_gap_time += segment

	# 半場領先者
	var half_time := minf(HALF_TIME, _duration * 0.5)
	var half_kills: Array[int] = []
	half_kills.resize(_chars.size())
	half_kills.fill(0)
	for entry: Array in _kill_log:
		if entry[0] <= half_time:
			half_kills[entry[1]] += 1
	var half_leader := _unique_top(half_kills)

	# 每隻角色
	var per_character: Array = []
	# 名次：冠軍第 1，其他照排名欄（1 起算）。
	var order := _match.get_ranking()
	if _match.winner != null:
		order.erase(_match.winner)
		order.push_front(_match.winner)
	var all_idle: Array[float] = []
	for i in _chars.size():
		var intervals: Array = _idle_intervals[i]
		for gap in intervals:
			all_idle.append(gap)
		per_character.append({
			"name": _chars[i].display_name,
			"kills": _kills[i],
			"elite": _chars[i].elite_id,
			"deaths": _deaths[i],
			"alive_time": _alive_time[i],
			"idle_intervals": intervals.size(),
			"idle_mean": _mean(intervals),
			"idle_over_4s_count": _count_over(intervals, LONG_IDLE),
			"idle_censored": _idle_censored[i],
			"idle_long_time": _idle_long_time[i],
			"idle_long_time_ratio": _idle_long_time[i] / maxf(_alive_time[i], 0.001),
			"stuck_longest": _stuck_longest[i],
			"stuck_over_2s_count": _stuck_long_count[i],
			"stuck_over_2s_time": _stuck_long_total[i],
			"label": _label_of(i),
			"style": AIProfile.STYLE_IDS[_ais[i]._profile.style],
			"place": order.find(_chars[i]) + 1,
			"self_deaths": _self_deaths[i],
			"watched_mean": _watched_sum[i] / maxf(_alive_time[i], 0.001),
			"watched_max": _watched_max[i],
			"pickups": _pickups[i],
			"casts": _cast_count[i],
			"casts_low_available": _casts_low_available[i],
			"casts_at_low": _casts_at_low[i],
			"victims": _victim_count[i],
			"victims_low": _victims_low[i],
			"center_distance": _center_time[i] / maxf(_alive_time[i], 0.001),
			"aimed_by": _aimed_by[i],
			"others_casts": _others_casts_alive[i],
			"gang_time": _gang_time[i],
			"gang_longest": _gang_longest[i],
			"gang_possible_time": _gang_possible_time[i],
			"blocked_longest": _blocked_longest[i],
			"achievement_run": _gm.achievement_stats.run_of(_chars[i]),
		})
	var alive_total := 0.0
	var idle_long_total := 0.0
	for i in _chars.size():
		alive_total += _alive_time[i]
		idle_long_total += _idle_long_time[i]

	var item_used := {}
	var item_lost := {}
	var item_hold := {}
	for type in PowerItem.all_types():
		var key := _item_key(type)
		item_used[key] = _item_used[type]
		item_lost[key] = _item_lost_on_death[type]
		item_hold[key] = _item_hold_times[type]
	var still_on_field := []
	for id: int in _pickups_on_field:
		var entry: Dictionary = _pickups_on_field[id]
		var pos: Vector3 = entry["pos"]
		still_on_field.append({
			"kind": entry["kind"], "age": _duration - float(entry["t"]),
			"x": pos.x, "z": pos.z, "inside_zone_at_end": _gm.safe_zone.is_inside(pos),
			"zone_radius_at_end": _gm.safe_zone.radius,
		})
	var still_held := 0
	for type in _held_type:
		if type >= 0:
			still_held += 1

	var record := {
		"index": _index,
		"seed": _match_seed(),
		"duration": _duration,
		"frames": _frames,
		"delta_min": _delta_min,
		"delta_max": _delta_max,
		"match_timer_elapsed": _cfg.match_duration - _match.time_left,
		"slowmo_frames": _slowmo_frames,
		"real_seconds": (Time.get_ticks_msec() - _match_started_ms) / 1000.0,
		"aborted": _aborted,
		"time_up": _match.time_left <= 0.0,
		"ended_by": _ended_by(),
		"player_place": per_character[0]["place"],
		"player_won": winner_index == 0,
		"play_on": _play_on,
		"player_down_at": _alive_time[0] if _deaths[0] > 0 else -1.0,
		"zone_shrink_at": _gm.safe_zone._shrink_at.duplicate(),
		"zone_shrink_end_at": _gm.safe_zone._shrink_end_at.duplicate(),
		"zone_radius_at_end": _gm.safe_zone.radius,
		"kills_total": _slash_kills,
		"moves": _moves,
		"clump_mean": _clump_sum / maxf(_duration, 0.001),
		"career": _career_record(winner_index == 0),
		"run": _run_record(winner_index == 0),
		"cards": _cards,
		"gear": _gear,
		"overtime": _overtime,
		"winner_index": winner_index,
		"winner_name": _chars[winner_index].display_name if winner_index >= 0 else "",
		"winner_kills": _kills[winner_index] if winner_index >= 0 else -1,
		"final_kills": final_kills,
		"kill_spread": sorted_kills[sorted_kills.size() - 1] - sorted_kills[0],
		"slashes": _slashes,
		"hit_landings": _hit_landings,
		"victims": _victims_total,
		"slash_kills": _slash_kills,
		"zone_deaths": _zone_deaths,
		"zone_outs": _zone_outs,
		"ring_out_kills": _ring_out_kills,
		"slashes_per_min": _slashes / minutes,
		"hits_per_min": _hit_landings / minutes,
		"kills_per_min": _slash_kills / minutes,
		"hit_rate": float(_hit_landings) / maxf(_slashes, 1.0),
		"hit_gap_mean": _mean(gaps),
		"hit_gap_max": _max(gaps),
		"no_hit_longest_incl_edges": longest_stretch,
		"long_gap_time_ratio": long_gap_time / maxf(_duration, 0.001),
		"lead_changes": _lead_changes,
		"half_time": half_time,
		"half_leader": half_leader,
		"comeback": half_leader >= 0 and half_leader != winner_index,
		"idle_mean": _mean(all_idle),
		"idle_over_4s_share": float(_count_over(all_idle, LONG_IDLE)) / maxf(all_idle.size(), 1.0),
		"idle_long_time_ratio": idle_long_total / maxf(alive_total, 0.001),
		"books_picked": _books,
		"boxes_picked": _boxes,
		"items_used": item_used,
		"items_lost_on_death": item_lost,
		"items_still_held_at_end": still_held,
		"item_hold_times": item_hold,
		"shield_blocks": _shield_blocks,
		"mine_triggers": _mine_triggers,
		"quake_uses": _quake_uses,
		"quake_pushed": _quake_pushed,
		"grown_casts": _grown_casts,
		"grown_hit_landings": _grown_hit_landings,
		"grown_victims": _grown_victims,
		"orbs_warned": _orbs_warned,
		"orbs_spawned": _orbs_spawned,
		"orb_hits": _orb_hits,
		"orbs_broken": _orbs_broken,
		"orb_break_times": _orb_break_times,
		"finishers_gained": _finishers_gained,
		"finisher_landings": _finisher_landings,
		"finisher_hit_landings": _finisher_hit_landings,
		"finisher_kills": _finisher_kills,
		"finisher_ended": _finisher_ended,
		"finisher_hold_times": _finisher_hold_times,
		"book_wait": _book_wait,
		"box_wait": _box_wait,
		"pickups_left_on_field": still_on_field,
		"characters": per_character,
	}
	return record


func _write_results() -> void:
	var summary := _summarize()
	var data := {
		"mode": _mode_name(),
		"slash_cooldown": _cfg.slash_cooldown,
		"matches_requested": _total,
		"matches_run": _results.size(),
		"windowed": _windowed,
		"total_real_seconds": (Time.get_ticks_msec() - _run_started_ms) / 1000.0,
		"summary": summary,
		"matches": _results,
	}
	var suffix := "_windowed" if _windowed else ""
	var base_name := _out_name if _out_name != "" else _mode_name() + _cooldown_tag
	var path := ProjectSettings.globalize_path(OUT_DIR + "sim_%s%s.json" % [base_name, suffix])
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("[sim] 寫不出結果檔 %s：%s" % [path, error_string(FileAccess.get_open_error())])
		get_tree().quit(FAILED_EXIT_CODE)
		return
	file.store_string(JSON.stringify(data, "  "))
	file.close()
	print("[sim] 完成 %d 場，結果寫到 %s（真實總耗時 %.1f 秒）" % [_results.size(), path, data["total_real_seconds"]])
	get_tree().quit(0)


## 試玩版這一場玩家做到什麼；不是試玩版就是空的。頭盔的算法跟 CareerMatch 一樣。
func _career_record(won: bool) -> Dictionary:
	if _career == null:
		return {}
	return {
		"stage": _career_index + 1, "owned": _career.owned, "levels": _career.levels, "won": won,
		"takedowns": _chars[0].takedowns, "loot": maxi(_career_loot + (CareerData.LOOT_WIN if won else 0), CareerData.LOOT_LEAST),
	}


## 「打進羅馬」這一場玩家做到什麼；不是就是空的。
func _run_record(victory: bool) -> Dictionary:
	if _run_station.is_empty():
		return {}
	return {
		"station": _run_station["id"], "cards": _run_cards, "boon": _run_boon, "won": victory, "hp_left": _chars[0].health.hp,
		"takedowns": _chars[0].takedowns, "triggers": _chars[0].perks.triggers.duplicate(), "loot": _run_loot + (_run_station["helmets"] as int if victory else 0),
		"held_longest": _held_longest, "held_locked_longest": _held_locked_longest, "held_net_longest": _held_net_longest,
		"hp_in": _run_hp, "hurt": _run_hurt,
		"foes": _chars.slice(1).map(func(foe: SlimeCharacter) -> Dictionary:
			return {"kind": String(foe.kind.id) if foe.kind != null else "", "hp": foe.health.hp, "max_hp": foe.health.max_hp}),
	}


func _add_run_hurt(source: String, damage: int) -> void:
	_run_hurt[source] = _run_hurt.get(source, 0) as int + damage


## 每個數字欄位跨場的平均、中位數、最小、最大；比例類另外算。
func _summarize() -> Dictionary:
	var scalar_keys := [
		"duration", "real_seconds", "winner_kills", "kill_spread",
		"slashes_per_min", "hits_per_min", "kills_per_min", "hit_rate",
		"hit_gap_mean", "hit_gap_max", "no_hit_longest_incl_edges", "long_gap_time_ratio",
		"lead_changes", "idle_mean", "idle_over_4s_share", "idle_long_time_ratio",
		"books_picked", "boxes_picked", "shield_blocks", "mine_triggers", "quake_uses",
		"quake_pushed", "grown_casts", "grown_hit_landings", "slash_kills", "zone_deaths", "zone_outs", "ring_out_kills",
		"orbs_spawned", "orbs_broken", "orb_hits", "finishers_gained", "finisher_landings", "finisher_kills",
	]
	var summary := {}
	for key: String in scalar_keys:
		var values: Array[float] = []
		for record in _results:
			values.append(float(record[key]))
		summary[key] = _stats(values)
	var n := float(maxi(_results.size(), 1))
	var time_up := 0
	var overtime := 0
	var aborted := 0
	var half_leader_matches := 0
	var comebacks := 0
	var slash_kills := 0
	var zone_deaths := 0
	var slowmo_frames := 0
	var max_timer_error := 0.0
	var item_totals := {}
	var item_lost := {}
	for type in PowerItem.all_types():
		item_totals[_item_key(type)] = 0
		item_lost[_item_key(type)] = 0
	var book_waits: Array[float] = []
	var box_waits: Array[float] = []
	var pooled_idle: Array[float] = []
	var stuck_runs := 0
	var stuck_longest := 0.0
	for record in _results:
		if record["time_up"]:
			time_up += 1
		if record["overtime"]:
			overtime += 1
		if record["aborted"]:
			aborted += 1
		if record["half_leader"] >= 0:
			half_leader_matches += 1
			if record["comeback"]:
				comebacks += 1
		slash_kills += record["slash_kills"]
		zone_deaths += record["zone_deaths"]
		slowmo_frames += record["slowmo_frames"]
		if not record["overtime"]:
			max_timer_error = maxf(max_timer_error, absf(record["duration"] - record["match_timer_elapsed"]))
		for key: String in item_totals:
			item_totals[key] += record["items_used"][key]
			item_lost[key] += record["items_lost_on_death"][key]
		for wait in record["book_wait"]:
			book_waits.append(wait)
		for wait in record["box_wait"]:
			box_waits.append(wait)
		for character: Dictionary in record["characters"]:
			stuck_runs += character["stuck_over_2s_count"]
			stuck_longest = maxf(stuck_longest, character["stuck_longest"])
	var deaths := maxf(slash_kills + zone_deaths, 1.0)
	summary["matches"] = _results.size()
	summary["time_up_ratio"] = time_up / n
	summary["overtime_ratio"] = overtime / n
	summary["aborted"] = aborted
	summary["half_leader_matches"] = half_leader_matches
	summary["comeback_ratio"] = float(comebacks) / maxf(half_leader_matches, 1.0)
	summary["death_by_slash_ratio"] = slash_kills / deaths
	summary["death_by_zone_ratio"] = zone_deaths / deaths
	summary["slowmo_frames_total"] = slowmo_frames
	summary["max_timer_error_seconds"] = max_timer_error
	summary["items_used_per_match"] = _divide_all(item_totals, n)
	summary["items_lost_on_death_per_match"] = _divide_all(item_lost, n)
	summary["book_wait"] = _stats(book_waits)
	summary["box_wait"] = _stats(box_waits)
	summary["stuck_runs_over_2s_total"] = stuck_runs
	summary["stuck_longest"] = stuck_longest
	if _career != null:
		var career_rows: Array = _results.map(func(record: Dictionary) -> Dictionary: return record["career"])
		summary["career"] = {
			"stage": _career_index + 1, "win_ratio": career_rows.filter(func(row: Dictionary) -> bool: return row["won"]).size() / n,
			"takedowns": _mean(career_rows.map(func(row: Dictionary) -> int: return row["takedowns"])),
			"loot": _mean(career_rows.map(func(row: Dictionary) -> int: return row["loot"])),
			"no_loot_ratio": career_rows.filter(func(row: Dictionary) -> bool: return row["loot"] == 0).size() / n,
		}
		print("[sim] 試玩版 %s，平均 %.1f 秒" % [summary["career"], summary["duration"]["mean"]])
	if _tour != null:
		summary["tour"] = _tour_summary()
		var brief: Dictionary = summary["tour"].duplicate()
		brief.erase("run_rows")
		print("[sim] 整趟 %s" % brief)
	elif not _run_station.is_empty():
		var rows: Array = _results.map(func(record: Dictionary) -> Dictionary: return record["run"])
		var wins := rows.filter(func(row: Dictionary) -> bool: return row["won"])
		summary["run"] = {
			"station": _run_station["id"], "cards": _run_cards, "boon": _run_boon, "move_changes": _run_move_text, "win_ratio": wins.size() / n,
			"hp_left_when_won": _mean(wins.map(func(row: Dictionary) -> int: return row["hp_left"])),
			"takedowns": _mean(rows.map(func(row: Dictionary) -> int: return row["takedowns"])),
			"loot": _mean(rows.map(func(row: Dictionary) -> int: return row["loot"])),
			"triggers_per_match": _run_triggers(rows),
			"seconds": summary["duration"]["mean"],
		}
		for key: String in ["held_longest", "held_locked_longest", "held_net_longest"]:
			var held: Array = rows.map(func(row: Dictionary) -> float: return row[key])
			summary["run"][key] = {"max": _max(held), "mean": _mean(held)}
		print("[sim] 打進羅馬 %s" % summary["run"])
	return summary


## 牌平均一場觸發幾次（Perks.triggers）。
func _run_triggers(rows: Array) -> Dictionary:
	var total := {}
	for row: Dictionary in rows:
		for what: StringName in row["triggers"]:
			total[what] = total.get(what, 0.0) + float(row["triggers"][what]) / rows.size()
	return total


# ---------- 整趟連著打 ----------

## 讀 --sim-tour 與 --sim-tour-path。沒問題回傳空字串，有問題回傳說明。
func _read_tour(values: Dictionary) -> String:
	for other: String in VALUE_FLAGS:
		if values.has(other) and other not in [TOUR_FLAG, TOUR_PATH_FLAG, SEED_FLAG, OUT_FLAG, PROXY_FLAG]:
			return "--sim-tour 不能跟 %s 一起用" % other
	var text: String = values[TOUR_FLAG]
	if not text.is_valid_int() or text.to_int() < 1 or text.to_int() > TOUR_MAX:
		return "--sim-tour 要是 1～%d 的整數，收到：%s" % [TOUR_MAX, text]
	_tour_total = text.to_int()
	_tour_path = values.get(TOUR_PATH_FLAG, _tour_path)
	if not _tour_path in TOUR_PATHS:
		return "--sim-tour-path 要是 %s，收到：%s" % ["、".join(TOUR_PATHS), _tour_path]
	_tour = RunProgress.load_saved(TOUR_SAVE)
	# 進度檔裡不管留著什麼，第一場開打前都從頭開一趟。
	_tour.state = RunProgress.State.RESULT
	return ""


## 走到下一場要打的站：上一趟結束了就開新的一趟，路上不用打的站（休息、商人、怪事）當場走完。
## 走到之後把這一場要用的站、牌、血、強化、電腦強度換好，後面照 --sim-run 的路開場。
func _tour_enter_fight() -> void:
	if _tour.state == RunProgress.State.RESULT:
		# 頭盔只算這一趟賺的。
		_tour.helmets_total = 0
		_tour.start_again()
	while _tour.state != RunProgress.State.FIGHT:
		assert(_tour.state == RunProgress.State.MAP, "整趟模擬：走到不該停的狀態 %d" % _tour.state)
		var entered := _tour.enter(_tour_choice()["id"])
		assert(entered, "整趟模擬：進不了站")
		if _tour.state == RunProgress.State.SHOP:
			_tour_shop()
		elif _tour.state == RunProgress.State.EVENT:
			_tour_event()
	# enter 會把這一場記成正式的「打進羅馬」；模擬不走那條路（GameManager 看到模擬就不讀進度）。
	RunProgress.playing = false
	_run_station = RunData.station(_tour.station)
	_run_cards = _tour.perks.duplicate()
	_run_hp = _tour.hp
	_run_boons = _tour.boons.duplicate()
	_run_boon = _tour.boon
	_tuning = AIProfile.DIFFICULTY_TUNING[_run_station["difficulty"]].duplicate()


## 這一站走哪一條路。
func _tour_choice() -> Dictionary:
	var open := _tour.choices()
	var wanted := open
	if _tour_path == "fight":
		wanted = open.filter(func(entry: Dictionary) -> bool: return RunData.is_fight(entry))
	elif _tour_path == "rest":
		wanted = open.filter(func(entry: Dictionary) -> bool: return not RunData.is_fight(entry))
	if wanted.is_empty():
		wanted = open
	return wanted[randi() % wanted.size()]


## 商人：買得起就依序買稀有牌、普通牌、雞腿（血不滿才買），買完就走。買不起那一樣就跳過。
func _tour_shop() -> void:
	for id: StringName in [&"card_rare", &"card_common", &"chicken"]:
		if id != &"chicken" or _tour.hp < _tour.max_hp():
			_tour.buy(id)
	_tour.leave_shop()


## 怪事：貴族的禮物拿雞腿，其他一律選第二個（不要）。
func _tour_event() -> void:
	var chose := _tour.choose_event(0 if _tour.event()["id"] == &"gift" else 1)
	assert(chose, "整趟模擬：怪事選不了")


## 這一場打完：記一筆、寫回進度、隨機拿一張牌或一個強化；這一趟結束（倒下或走完）就記一趟。
func _tour_after_fight(record: Dictionary) -> void:
	var won: bool = record["player_won"]
	var step := _tour.step()
	var hp_left := maxi(_chars[0].health.hp, _hp_before_sudden)
	_tour_fights.append({
		"step": step, "station": _run_station["id"], "won": won, "hp_in": _run_hp, "hp_out": hp_left if won else 0,
		"cards": _run_cards.size(), "seconds": _duration,
	})
	_tour.finish_fight(won, hp_left, _run_loot, _chars[0].takedowns)
	match _tour.state:
		RunProgress.State.PICK:
			_tour.pick(_tour.offer[randi() % _tour.offer.size()])
		RunProgress.State.BOON:
			var boons := _tour.boon_offer()
			_tour.pick_boon(boons[randi() % boons.size()])
		RunProgress.State.RESULT:
			_tour_runs.append({
				"won": _tour.won, "step": step, "station": _run_station["id"], "hp_left": hp_left if _tour.won else 0,
				"cards": _tour.perks.duplicate(), "boons": _tour.boons.duplicate(), "helmets": _tour.helmets,
			})
			print("[sim] 第 %d 趟：%s（第 %d 站 %s）" % [_tour_runs.size(), "通關" if _tour.won else "倒下", step, _run_station["id"]])


## 整趟的彙總：通關率、倒在第幾站、通關時剩幾滴血、每一站打了幾場贏幾場。
func _tour_summary() -> Dictionary:
	var cleared := _tour_runs.filter(func(row: Dictionary) -> bool: return row["won"])
	var fell := {}
	for row in _tour_runs:
		if not row["won"]:
			fell[row["step"]] = fell.get(row["step"], 0) + 1
	var stations := {}
	for fight in _tour_fights:
		var row: Dictionary = stations.get_or_add(fight["station"], {"step": fight["step"], "fights": 0, "wins": 0, "hp_in": 0.0, "seconds": 0.0})
		row["fights"] += 1
		row["wins"] += int(fight["won"])
		row["hp_in"] += fight["hp_in"]
		row["seconds"] += fight["seconds"]
	for id: StringName in stations:
		stations[id]["hp_in"] /= stations[id]["fights"]
		stations[id]["seconds"] /= stations[id]["fights"]
	# 每一大關：幾趟走得到、其中幾趟打贏那一關的頭目。
	var acts: Array[Dictionary] = []
	for act in RunData.ACTS:
		var reached := _tour_runs.filter(func(row: Dictionary) -> bool: return row["won"] or row["step"] > act * RunData.STEPS_PER_ACT)
		var passed := _tour_runs.filter(func(row: Dictionary) -> bool: return row["won"] or row["step"] > (act + 1) * RunData.STEPS_PER_ACT)
		acts.append({"act": act + 1, "reached": reached.size(), "cleared": passed.size(), "ratio": passed.size() / float(maxi(reached.size(), 1))})
	return {
		"acts": acts,
		"runs": _tour_runs.size(), "path": _tour_path, "clear_ratio": cleared.size() / float(maxi(_tour_runs.size(), 1)), "fell_at_step": fell,
		"hp_left_when_cleared": _mean(cleared.map(func(row: Dictionary) -> int: return row["hp_left"])),
		"cards_when_cleared": _mean(cleared.map(func(row: Dictionary) -> int: return (row["cards"] as Array).size())),
		"stations": stations, "run_rows": _tour_runs,
	}


# ---------- 小工具 ----------

func _mode_name() -> String:
	return MODE_NAMES[_cfg.pickup_mode]


## 這一格在名單裡叫什麼；沒給名單就是打法代號。
func _label_of(i: int) -> String:
	if _lineups.is_empty():
		return AIProfile.STYLE_IDS[_ais[i]._profile.style]
	return _lineup_labels[(_index - 1) % _lineup_labels.size()][i]


func _item_key(type: int) -> String:
	return PowerItem.Type.keys()[type].to_lower()


func _unique_top(values: Array[int]) -> int:
	var best := -1
	var best_value := -1
	var tied := false
	for i in values.size():
		if values[i] > best_value:
			best_value = values[i]
			best = i
			tied = false
		elif values[i] == best_value:
			tied = true
	return -1 if tied else best


func _mean(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var total := 0.0
	for value in values:
		total += float(value)
	return total / values.size()


func _max(values: Array) -> float:
	var best := 0.0
	for value in values:
		best = maxf(best, float(value))
	return best


func _count_over(values: Array, limit: float) -> int:
	var count := 0
	for value in values:
		if float(value) > limit:
			count += 1
	return count


func _stats(values: Array[float]) -> Dictionary:
	if values.is_empty():
		return {"n": 0}
	var sorted := values.duplicate()
	sorted.sort()
	var middle := sorted.size() / 2
	var median: float = sorted[middle]
	if sorted.size() % 2 == 0:
		median = (sorted[middle - 1] + sorted[middle]) * 0.5
	return {
		"n": sorted.size(),
		"mean": _mean(sorted),
		"median": median,
		"min": sorted[0],
		"max": sorted[sorted.size() - 1],
	}


func _divide_all(values: Dictionary, divisor: float) -> Dictionary:
	var result := {}
	for key: String in values:
		result[key] = values[key] / divisor
	return result
