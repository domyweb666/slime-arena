class_name RunData
extends RefCounted
## 「打進羅馬」的資料表：三大關共 18 站、場地、規則、牌、強化、對手、商人、怪事、故事、觀眾丟的東西。只有資料與查表，要調數字都改這裡。
## 牌的效果在 Perks，強化的效果在 Boons，規則的效果在 Hazard，對手的行為在 EnemyKind，丟下來的東西在 CrowdDrop。
## 第二段各塊怎麼接：docs/第二段-接點說明.md。

## FIGHT、BOSS 要打；REST、SHOP、EVENT 不用打。新的種類只能加在最後面（存檔與畫面都不存這個數字，但測試會比）。
enum StationKind { FIGHT, REST, BOSS, SHOP, EVENT }
enum Rarity { COMMON, RARE, LEGEND }

## 打贏一場補多少（沒指定大關時的預設，實際照 ACT_TUNING 與站上的 heal，問 heal_of）、休息補多少（占血量上限）。
## 打贏原本補 15%：整趟連打 100 趟，第 2 站只有 66% 的人過、走過瘋牛的 34%；改 30% 是 84%、42%（單站把進場血調高量不出差別，差在殘血進場的那些人）。
const WIN_HEAL := 0.3
const REST_HEAL := 0.4
## 頭盔：打倒一般對手、打倒頭目各拿幾個。
const LOOT_NORMAL := 1
const LOOT_BOSS := 3
## 沒指定場地時的直徑（測試與舊程式用）；每一站實際多大看 VENUES。
const ARENA_DIAMETER := 16.0
## 一趟分幾大關、每一大關幾步（最後一步是頭目）。別的地方不准把 18 或 6 寫死，都問這裡。
const ACTS := 3
const STEPS_PER_ACT := 6
const STEPS := ACTS * STEPS_PER_ACT
const ACT_NAMES: Array[String] = ["第一大關", "第二大關", "第三大關"]
const OFFER_COUNT := 3
## 打贏第一、二大關的頭目後擺幾個強化出來選。
const BOON_OFFER_COUNT := 3
## 一般人的三選一，每張抽到各稀有度的機會（百分比）。
const RARITY_CHANCE: Dictionary[Rarity, float] = {Rarity.COMMON: 70.0, Rarity.RARE: 25.0, Rarity.LEGEND: 5.0}
const RARITY_NAMES: Dictionary[Rarity, String] = {Rarity.COMMON: "普通", Rarity.RARE: "稀有", Rarity.LEGEND: "傳說"}

## 四個場地。模型照直徑載（Arena、ArenaLoader），28 公尺是橢圓的羅馬場、場內有石頭。
const VENUES: Array[Dictionary] = [
	{"id": &"sand", "name": "鄉下沙坑", "diameter": 16.0},
	{"id": &"wood", "name": "木造鬥場", "diameter": 20.0},
	{"id": &"stone", "name": "石造競技場", "diameter": 24.0},
	{"id": &"rome", "name": "羅馬大競技場", "diameter": 28.0},
]

## 站：act 是第幾大關（0 起算）；step 是這一大關的第幾步（1 起算，最後一步是頭目）；lane 是上面那條（0）還是下面那條（1）；venue 是場地（VENUES 的 id）。
## 同一個 act、step、lane 有好幾筆就是「這一趟照種子抽一筆」（draw_route），現在只有第二大關的頭目這樣（鐵牆或獵人）。
## 一條路上不會走到同一個 id 兩次，所以休息、商人、怪事每一大關各有自己的一筆。
## 要打的站（FIGHT、BOSS）還有：fighters 含玩家；opponent_hp 是沒有自己血量的對手用的血；kinds 每個對手一格；
## elites 照 MatchRules.elites（頭目、帶隊的人的體型、造型、招式走原本那套），排在 kinds 的最前面幾個；allied 是對手全部同一隊；
## helmets 贏了多拿幾個；rare 三選一保證一張稀有以上；hard 是硬仗（路線圖上要看得出來）；
## zone_pace 是縮圈時間乘幾倍；difficulty 是電腦多強。
## 有才寫的：heal 打贏補多少（沒寫照 ACT_TUNING）；boon 打贏不選牌、改選跳斬的強化；no_card 打贏不選牌（拿 helmets 寫的頭盔）；
## waves 圍攻每一波是 kinds 的哪幾格；foe_damage 這一站對手的跳斬只有幾成痛（沒寫照 ACT_TUNING；RunMatch.soften_foes）；
## ai_tier 電腦的強度階（AIProfile.TIERS，沒寫是 0）：第一大關 0、第二大關 1、第三大關 2。
## 第一大關前 3 步的人數、血、縮圈是第一段量好的，不准動（route 測試會比）。
const STATIONS: Array[Dictionary] = [
	# ================= 第一大關：鄉下沙坑（1～3）、木造鬥場（4～6），電腦第 0 級 =================
	{
		"id": &"sand", "act": 0, "step": 1, "lane": 0, "venue": &"sand", "kind": StationKind.FIGHT, "name": "沙坑", "line": "沒有特別規則",
		"fighters": 3, "opponent_hp": 100, "hazards": [], "kinds": [&"recruit", &"recruit"], "elites": [], "allied": false,
		"helmets": 0, "rare": false, "hard": false, "zone_pace": 0.4, "difficulty": MatchSetup.Difficulty.EASY,
		# 對手的跳斬打 7 折、打贏補滿（整趟連打，每批 100 趟）：打 7 折這一站過關 88% 變 96%。殘血（不到 100 滴）進第 2 站的人只有一半過，
		# 滿血進去的 84%；補滿之後第 2 站過關 77% 變 85%。第 2 站自己也打 7 折試過，滿血進場的人 83% 與 84%，量不出差別，沒留。
		"foe_damage": 0.7, "heal": 1.0,
	},
	{
		"id": &"spikes", "act": 0, "step": 2, "lane": 0, "venue": &"sand", "kind": StationKind.FIGHT, "name": "尖刺牆", "line": "撞上牆會扣血，你也一樣",
		"fighters": 4, "opponent_hp": 110, "hazards": [&"spikes"], "kinds": [&"big", &"monkey", &"recruit"], "elites": [], "allied": false,
		"helmets": 0, "rare": false, "hard": false, "zone_pace": 0.3, "difficulty": MatchSetup.Difficulty.EASY,
	},
	{
		"id": &"pit", "act": 0, "step": 2, "lane": 1, "venue": &"sand", "kind": StationKind.FIGHT, "name": "深坑", "line": "掉進中間的洞就出局",
		"fighters": 4, "opponent_hp": 110, "hazards": [&"pit"], "kinds": [&"big", &"monkey", &"recruit"], "elites": [], "allied": false,
		"helmets": 2, "rare": false, "hard": false, "zone_pace": 0.3, "difficulty": MatchSetup.Difficulty.EASY,
	},
	{
		"id": &"hard", "act": 0, "step": 3, "lane": 0, "venue": &"sand", "kind": StationKind.FIGHT, "name": "硬仗", "line": "有尖刺牆，對手都不好惹",
		"fighters": 5, "opponent_hp": 110, "hazards": [&"spikes"], "kinds": [&"shield", &"bomber", &"lancer", &"recruit"], "elites": [], "allied": false,
		"helmets": 0, "rare": true, "hard": true, "zone_pace": 0.3, "difficulty": MatchSetup.Difficulty.NORMAL,
	},
	{
		"id": &"rest", "act": 0, "step": 3, "lane": 1, "venue": &"sand", "kind": StationKind.REST, "name": "休息", "line": "不用打，補一大口血",
	},
	{
		"id": &"brazier", "act": 0, "step": 4, "lane": 0, "venue": &"wood", "kind": StationKind.FIGHT, "name": "火盆", "line": "火盆倒了會燒一片",
		"fighters": 5, "opponent_hp": 110, "hazards": [&"brazier"], "kinds": [&"net", &"monkey", &"lancer", &"recruit"], "elites": [], "allied": false,
		"helmets": 0, "rare": false, "hard": false, "zone_pace": 0.24, "difficulty": MatchSetup.Difficulty.NORMAL,
	},
	{
		"id": &"event", "act": 0, "step": 4, "lane": 1, "venue": &"wood", "kind": StationKind.EVENT, "name": "怪事", "line": "不用打，路上遇到一個人",
	},
	{
		# 頭目前一步不給牌（一趟拿太多張），改給頭盔、多補一點血。
		"id": &"ring", "act": 0, "step": 5, "lane": 0, "venue": &"wood", "kind": StationKind.FIGHT, "name": "小擂台", "line": "圈一開始就很小，牆很遠",
		"fighters": 5, "opponent_hp": 110, "hazards": [&"ring"], "kinds": [&"net", &"bomber", &"recruit", &"recruit"], "elites": [], "allied": false,
		"helmets": 3, "rare": false, "hard": false, "zone_pace": 0.24, "difficulty": MatchSetup.Difficulty.NORMAL,
		"no_card": true, "heal": 0.5,
	},
	{
		"id": &"boss", "act": 0, "step": 6, "lane": 0, "venue": &"wood", "kind": StationKind.BOSS, "name": "瘋牛", "line": "他帶了兩個小兵，三個一起打你",
		"fighters": 4, "opponent_hp": 90, "hazards": [], "kinds": [&"bull", &"recruit", &"recruit"], "elites": ["bull"], "allied": true,
		"helmets": 0, "rare": false, "hard": false, "zone_pace": 0.6, "difficulty": MatchSetup.Difficulty.NORMAL,
		"heal": 1.0, "boon": true, "foe_damage": 0.5,
	},
	# ================= 第二大關：木造鬥場（1～3）、石造競技場（4～6），電腦第 1 級 =================
	{
		"id": &"log", "act": 1, "step": 1, "lane": 0, "venue": &"wood", "kind": StationKind.FIGHT, "name": "滾木", "line": "大木頭滾過來就跳起來",
		"fighters": 5, "opponent_hp": 110, "hazards": [&"log"], "kinds": [&"big", &"monkey", &"shield", &"recruit"], "elites": [], "allied": false,
		"helmets": 0, "rare": false, "hard": false, "zone_pace": 0.24, "difficulty": MatchSetup.Difficulty.NORMAL, "ai_tier": 1,
	},
	{
		"id": &"pen", "act": 1, "step": 2, "lane": 0, "venue": &"wood", "kind": StationKind.FIGHT, "name": "牛欄", "line": "牛會從門衝出來，跳起來就沒事",
		"fighters": 5, "opponent_hp": 120, "hazards": [&"pen"], "kinds": [&"spin", &"net", &"shield", &"recruit"], "elites": ["spin"], "allied": false,
		"helmets": 0, "rare": true, "hard": true, "zone_pace": 0.24, "difficulty": MatchSetup.Difficulty.NORMAL, "ai_tier": 1,
	},
	{
		"id": &"bounty", "act": 1, "step": 2, "lane": 1, "venue": &"wood", "kind": StationKind.FIGHT, "name": "懸賞", "line": "打倒戴金冠的人多拿 3 個頭盔",
		"fighters": 5, "opponent_hp": 120, "hazards": [&"bounty"], "kinds": [&"crack", &"lancer", &"bomber", &"big"], "elites": ["crack"], "allied": false,
		"helmets": 0, "rare": true, "hard": true, "zone_pace": 0.24, "difficulty": MatchSetup.Difficulty.NORMAL, "ai_tier": 1,
	},
	{
		"id": &"brawl", "act": 1, "step": 3, "lane": 0, "venue": &"wood", "kind": StationKind.FIGHT, "name": "亂鬥", "line": "沒有特別規則，人比較多",
		"fighters": 5, "opponent_hp": 110, "hazards": [], "kinds": [&"net", &"bomber", &"lancer", &"monkey"], "elites": [], "allied": false,
		"helmets": 0, "rare": false, "hard": false, "zone_pace": 0.24, "difficulty": MatchSetup.Difficulty.NORMAL, "ai_tier": 1,
	},
	{
		"id": &"shop", "act": 1, "step": 3, "lane": 1, "venue": &"wood", "kind": StationKind.SHOP, "name": "商人", "line": "不用打，拿頭盔換東西",
	},
	{
		"id": &"spikepit", "act": 1, "step": 4, "lane": 0, "venue": &"stone", "kind": StationKind.FIGHT, "name": "刺牆深坑", "line": "有尖刺牆，中間還有洞",
		"fighters": 4, "opponent_hp": 120, "hazards": [&"spikes", &"pit"], "kinds": [&"triple", &"big", &"shield"], "elites": ["triple"], "allied": false,
		"helmets": 0, "rare": true, "hard": true, "zone_pace": 0.34, "difficulty": MatchSetup.Difficulty.NORMAL, "ai_tier": 1,
	},
	{
		"id": &"event2", "act": 1, "step": 4, "lane": 1, "venue": &"stone", "kind": StationKind.EVENT, "name": "怪事", "line": "不用打，路上遇到一個人",
	},
	{
		"id": &"stonewall", "act": 1, "step": 5, "lane": 0, "venue": &"stone", "kind": StationKind.FIGHT, "name": "石牆", "line": "有尖刺牆，兩面盾擋在前面",
		"fighters": 4, "opponent_hp": 110, "hazards": [&"spikes"], "kinds": [&"shield", &"shield", &"lancer"], "elites": [], "allied": false,
		"helmets": 3, "rare": false, "hard": false, "zone_pace": 0.3, "difficulty": MatchSetup.Difficulty.NORMAL, "ai_tier": 1,
		"no_card": true, "heal": 0.5,
	},
	{
		"id": &"rest2", "act": 1, "step": 5, "lane": 1, "venue": &"stone", "kind": StationKind.REST, "name": "休息", "line": "不用打，補一大口血",
	},
	{
		"id": &"boss_wall", "act": 1, "step": 6, "lane": 0, "venue": &"stone", "kind": StationKind.BOSS, "name": "鐵牆", "line": "正面砸會被彈開，跳到他背後砸",
		# 8 站版在羅馬場量的（走到的人平均 147 滴血、五張牌加一個強化）：三個新兵血 100、盾擊 30，單站 42～45%，整趟 17 場贏 10 場。
		"fighters": 5, "opponent_hp": 100, "hazards": [], "kinds": [&"wall", &"recruit", &"recruit", &"recruit"], "elites": ["wall"], "allied": true,
		"helmets": 0, "rare": false, "hard": false, "zone_pace": 0.3, "difficulty": MatchSetup.Difficulty.NORMAL, "ai_tier": 1,
		"heal": 1.0, "boon": true,
	},
	{
		"id": &"boss_spear", "act": 1, "step": 6, "lane": 0, "venue": &"stone", "kind": StationKind.BOSS, "name": "獵人", "line": "矛丟出來就閃，他去撿矛時砸他",
		# 8 站版在羅馬場量的：瘦猴加兩個新兵（血 130）、矛 35 是 54%。
		"fighters": 5, "opponent_hp": 130, "hazards": [], "kinds": [&"spear", &"monkey", &"recruit", &"recruit"], "elites": ["spear"], "allied": true,
		"helmets": 0, "rare": false, "hard": false, "zone_pace": 0.3, "difficulty": MatchSetup.Difficulty.NORMAL, "ai_tier": 1,
		"heal": 1.0, "boon": true,
	},
	# ================= 第三大關：石造競技場（1～3）、羅馬大競技場（4～6），電腦第 2 級 =================
	{
		"id": &"siege", "act": 2, "step": 1, "lane": 0, "venue": &"stone", "kind": StationKind.FIGHT, "name": "圍攻", "line": "他們同一隊，一波一波進來",
		"fighters": 7, "opponent_hp": 120, "hazards": [&"siege"], "kinds": [&"triple", &"lancer", &"recruit", &"monkey", &"shield", &"net"], "elites": ["triple"], "allied": true,
		# 8 站版代打（5 張牌加二段、血 105）：電腦困難、每波 12 秒是 10～33%；改普通是 38%（40 場）；普通加每波 16 秒是 40%（80 場，一場 42 秒）。
		"helmets": 0, "rare": true, "hard": true, "zone_pace": 0.34, "difficulty": MatchSetup.Difficulty.NORMAL, "ai_tier": 2,
		"waves": [[2, 3], [4, 5], [0, 1]],
	},
	{
		"id": &"firewall", "act": 2, "step": 2, "lane": 0, "venue": &"stone", "kind": StationKind.FIGHT, "name": "刺牆火盆", "line": "有尖刺牆，火盆倒了會燒一片",
		"fighters": 5, "opponent_hp": 120, "hazards": [&"spikes", &"brazier"], "kinds": [&"spin", &"bomber", &"monkey", &"shield"], "elites": ["spin"], "allied": false,
		"helmets": 0, "rare": true, "hard": true, "zone_pace": 0.3, "difficulty": MatchSetup.Difficulty.NORMAL, "ai_tier": 2,
	},
	{
		"id": &"logbounty", "act": 2, "step": 2, "lane": 1, "venue": &"stone", "kind": StationKind.FIGHT, "name": "滾木懸賞", "line": "木頭滾過來就跳，打倒戴金冠的多拿 3 個頭盔",
		"fighters": 5, "opponent_hp": 120, "hazards": [&"log", &"bounty"], "kinds": [&"crack", &"shield", &"lancer", &"big"], "elites": ["crack"], "allied": false,
		"helmets": 0, "rare": true, "hard": true, "zone_pace": 0.3, "difficulty": MatchSetup.Difficulty.NORMAL, "ai_tier": 2,
	},
	{
		"id": &"duo", "act": 2, "step": 3, "lane": 0, "venue": &"stone", "kind": StationKind.FIGHT, "name": "雙雄", "line": "兩個帶隊的人一起上場",
		"fighters": 5, "opponent_hp": 120, "hazards": [], "kinds": [&"spin", &"crack", &"recruit", &"recruit"], "elites": ["spin", "crack"], "allied": false,
		"helmets": 0, "rare": true, "hard": true, "zone_pace": 0.3, "difficulty": MatchSetup.Difficulty.NORMAL, "ai_tier": 2,
	},
	{
		"id": &"shop3", "act": 2, "step": 3, "lane": 1, "venue": &"stone", "kind": StationKind.SHOP, "name": "商人", "line": "不用打，拿頭盔換東西",
	},
	{
		"id": &"melee", "act": 2, "step": 4, "lane": 0, "venue": &"rome", "kind": StationKind.FIGHT, "name": "大亂鬥", "line": "沒有特別規則，場上七個人",
		"fighters": 7, "opponent_hp": 120, "hazards": [], "kinds": [&"net", &"big", &"shield", &"lancer", &"bomber", &"monkey"], "elites": [], "allied": false,
		"helmets": 0, "rare": true, "hard": false, "zone_pace": 0.3, "difficulty": MatchSetup.Difficulty.NORMAL, "ai_tier": 2,
	},
	{
		"id": &"event3", "act": 2, "step": 4, "lane": 1, "venue": &"rome", "kind": StationKind.EVENT, "name": "怪事", "line": "不用打，路上遇到一個人",
	},
	{
		"id": &"guard", "act": 2, "step": 5, "lane": 0, "venue": &"rome", "kind": StationKind.FIGHT, "name": "衛隊", "line": "他們同一隊，四個一起打你",
		"fighters": 5, "opponent_hp": 110, "hazards": [], "kinds": [&"shield", &"lancer", &"lancer", &"net"], "elites": [], "allied": true,
		"helmets": 4, "rare": false, "hard": false, "zone_pace": 0.3, "difficulty": MatchSetup.Difficulty.NORMAL, "ai_tier": 2,
		"no_card": true, "heal": 0.5,
	},
	{
		"id": &"rest3", "act": 2, "step": 5, "lane": 1, "venue": &"rome", "kind": StationKind.REST, "name": "休息", "line": "不用打，補一大口血",
	},
	{
		"id": &"boss_champion", "act": 2, "step": 6, "lane": 0, "venue": &"rome", "kind": StationKind.BOSS, "name": "冠軍", "line": "震波來了就跳起來",
		# 8 站版量的：新兵血 100、新兵跳斬打 8 折（ChampionKind），單站 44%（新兵血 130 時）。
		"fighters": 4, "opponent_hp": 130, "hazards": [], "kinds": [&"champion", &"recruit", &"recruit"], "elites": ["champion"], "allied": true,
		"helmets": 0, "rare": false, "hard": false, "zone_pace": 0.3, "difficulty": MatchSetup.Difficulty.NORMAL, "ai_tier": 2,
		# 三大關版：新兵血 100、打 5.5 折是 7 場贏 6 場（太鬆）；新兵血 130、不打折是 2 場贏 1 場（場數太少）。血 130、打 8 折是 7 場贏 6；現在血 130、不打折，4 場全贏（場數太少）。
		"foe_damage": 1.0,
	},
]
## 各大關的頭目（KINDS 的 id）。一關有兩個就是每趟照種子出一個。
const ACT_BOSSES: Array[Array] = [[&"bull"], [&"wall", &"spear"], [&"champion"]]
## 每一大關的預設數字（站上自己有寫的照站上的）：heal 打贏補多少（占血量上限）、foe_damage 對手的跳斬幾成痛。
## 調難度先動這裡。量到的數字在 docs/大改造-第二段規格.md「三大關」那一節。
const ACT_TUNING: Array[Dictionary] = [
	{"heal": 0.5, "foe_damage": 0.6},
	{"heal": 0.6, "foe_damage": 0.55},
	# 第三大關：補 50%、5.5 折是 10 趟過 6；補 40%、7 折是 8 趟過 1；現在這一組 7 趟過 4。走得到的趟數太少，等多米玩過再動。
	{"heal": 0.4, "foe_damage": 0.6},
]

## 規則。腳本在 Hazard.SCRIPTS。spikes、pit 是第一段做好的；後面幾種是第二段加的，數字的來由看第二段規格第八節。
const HAZARDS: Array[Dictionary] = [
	{"id": &"spikes", "name": "尖刺牆", "line": "撞上牆扣 30 血", "damage": 30},
	{"id": &"pit", "name": "深坑", "line": "掉進洞裡就出局", "diameter": 4.5},
	{"id": &"brazier", "name": "火盆", "line": "火盆倒了會燒一片", "count": 3, "wall_gap": 2.5, "fire_radius": 2.2, "fire_time": 6.0, "tick": 0.5, "damage": 8, "grace": 0.4},
	{"id": &"log", "name": "滾木", "line": "大木頭滾過來就跳起來", "every": 7.0, "warn": 1.0, "speed": 9.0, "damage": 25, "push": 4.0},
	{"id": &"ring", "name": "小擂台", "line": "圈一開始就很小", "zone_scale": 0.7},
	{"id": &"pen", "name": "牛欄", "line": "牛衝出來就跳起來", "every": 8.0, "warn": 1.0, "width": 2.0, "speed": 18.0, "damage": 35, "push": 6.0},
	{"id": &"bounty", "name": "懸賞", "line": "打倒戴金冠的人多拿頭盔", "helmets": 3, "pull": 6.0},
	# 圍攻的傷害：6 折時整趟連打 200 趟只有 40% 的人過（8/20）；4.5 折是 78%（隨機五張牌加隨機強化、血 135，40 場，一場 52 秒）；取中間 5 折（沒有單獨量）。
	{"id": &"siege", "name": "圍攻", "line": "一波一波進來", "wave_time": 16.0, "enter_safe": 1.0, "damage_scale": 0.5},
]

const SCHOOLS: Dictionary[StringName, String] = {&"wall": "撞牆", &"crash": "撞人", &"combo": "連跳", &"trap": "陷阱", &"risk": "玩命"}
## 牌。ready 是效果做好了沒：false 的不會被抽到（商人也不賣），做好一張改一張。not_with 是互相打架的牌，手上有其中一邊，另一邊不再出現。
## 連跳派的「回得更快」「越砸越痛」是換過的：原本規格寫「跳得更快」「打倒就補滿」，跟跳斬的強化（瞬發、連鎖）重複。
const PERKS: Array[Dictionary] = [
	{"id": &"wall_hurt", "name": "撞牆更痛", "line": "撞牆的人多扣 30 血", "school": &"wall", "rarity": Rarity.COMMON, "ready": true},
	{"id": &"wall_daze", "name": "撞牆會暈", "line": "撞牆的人暈 1 秒", "school": &"wall", "rarity": Rarity.COMMON, "ready": true},
	{"id": &"wall_blast", "name": "撞牆爆炸", "line": "撞牆的人會炸開，波及旁邊的人", "school": &"wall", "rarity": Rarity.RARE, "ready": true},
	{"id": &"wall_triple", "name": "連彈三次", "line": "彈三次，每次都往最近的對手彈", "school": &"wall", "rarity": Rarity.LEGEND, "ready": true},
	{"id": &"crash_hurt", "name": "撞人更痛", "line": "被撞到的人多扣 30 血", "school": &"crash", "rarity": Rarity.COMMON, "ready": true},
	{"id": &"crash_far", "name": "撞了還飛", "line": "撞到人不會變慢，再往下一個人飛", "school": &"crash", "rarity": Rarity.COMMON, "ready": true},
	{"id": &"crash_chain", "name": "撞倒一串", "line": "被撞飛的人會再去撞下一個", "school": &"crash", "rarity": Rarity.RARE, "ready": true},
	{"id": &"crash_quake", "name": "全場震飛", "line": "砸飛的人撞到別人，全場對手都震飛", "school": &"crash", "rarity": Rarity.LEGEND, "ready": true},
	{"id": &"combo_quick", "name": "回得更快", "line": "用掉的跳斬，更快回來", "school": &"combo", "rarity": Rarity.COMMON, "ready": true},
	{"id": &"combo_store", "name": "多存一跳", "line": "跳斬可以多存一次", "school": &"combo", "rarity": Rarity.COMMON, "ready": true, "not_with": [&"risk_giant"]},
	{"id": &"combo_streak", "name": "越砸越痛", "line": "連續砸中越來越痛，打空重來", "school": &"combo", "rarity": Rarity.RARE, "ready": true},
	{"id": &"combo_four", "name": "存四跳", "line": "可以存四次，打空要喘半秒", "school": &"combo", "rarity": Rarity.LEGEND, "ready": true, "not_with": [&"risk_giant"]},
	{"id": &"trap_echo", "name": "再震一次", "line": "砸中人之後 1 秒，原地再震一小圈", "school": &"trap", "rarity": Rarity.COMMON, "ready": true},
	{"id": &"trap_decoy", "name": "留個假人", "line": "起跳的地方留個假的你，對手會去砸它", "school": &"trap", "rarity": Rarity.COMMON, "ready": true},
	{"id": &"trap_pull", "name": "吸過來", "line": "落地沒砸到人，附近的人被吸過來", "school": &"trap", "rarity": Rarity.RARE, "ready": true},
	{"id": &"trap_fire", "name": "一路放火", "line": "你跳過的路會燒起來", "school": &"trap", "rarity": Rarity.LEGEND, "ready": true},
	{"id": &"risk_outside", "name": "圈外回血", "line": "站在圈外砸中人，回 15 血", "school": &"risk", "rarity": Rarity.COMMON, "ready": true},
	{"id": &"risk_feast", "name": "打倒回血", "line": "每打倒一個人回 15 血", "school": &"risk", "rarity": Rarity.COMMON, "ready": true},
	{"id": &"risk_last", "name": "擋下致命一擊", "line": "會倒下的那一下不算，一場一次", "school": &"risk", "rarity": Rarity.RARE, "ready": true},
	{"id": &"risk_giant", "name": "超大一跳", "line": "砸的圈大兩成半，只存一跳，砸中不還", "school": &"risk", "rarity": Rarity.LEGEND, "ready": true, "not_with": [&"combo_store", &"combo_four"]},
]

## 跳斬的強化：就是原本的五本技能書（SkillBook），打贏第一、二大關的頭目後各抽三個擺出來選一個，這一趟帶著，最多帶兩個、不重複。
## 名字照 SkillBook；line 是選強化那一頁的一句說明；怎麼套到玩家身上在 Boons.apply，一場裡的效果在 BoonEffect。
## 現在的跳斬是存兩格、砸中還一格，二段、致命、連鎖照原本的書會沒感覺或太強，各多一個數字：
## every 瞬發每隔幾秒才有一跳；stun 震盪讓人落地暈幾秒（同一個人正暈著、剛醒 1 秒內不會再暈）；second_radius 二段送的那一跳圈大幾倍；big_hit 致命砸到頭目、帶隊的人時改扣多少血；fast_jumps 連鎖打倒人之後接下來幾跳是瞬發。
## 代打帶三張普通牌量的（滾木站沒帶 59%、瘋牛站七成血沒帶 45%，各 80 場）：震盪 1.6 秒是 65%、50%（多 6、多 5）；1.2 秒量不出差別，2 秒沒有保護時瘋牛站多 22。
## 致命一站一次是 52%、48%（少 7、多 3），改成一站兩次是 54%、45%，沒有比較好，維持一次。
const BOONS: Array[Dictionary] = [
	{"id": &"boon_instant", "book": SkillBook.Type.INSTANT, "line": "每隔 5 秒，下一跳一按就到", "every": 5.0},
	{"id": &"boon_double", "book": SkillBook.Type.DOUBLE, "line": "跳完馬上能再跳一下，這一下圈更大", "second_radius": 1.4},
	{"id": &"boon_shock", "book": SkillBook.Type.SHOCK, "line": "被你砸中的人，落地會暈住", "stun": 1.6},
	{"id": &"boon_lethal", "book": SkillBook.Type.LETHAL, "line": "每站第一下砸中就倒，頭目改成扣一大段血", "big_hit": 150},
	{"id": &"boon_chain", "book": SkillBook.Type.CHAIN, "line": "打倒人就補滿，下一跳一按就到", "fast_jumps": 1},
]

## 對手：hp 是 0 就用那一站的 opponent_hp（帶隊的人再乘 EliteData 的倍率）。行為腳本在 EnemyKind.BEHAVIORS。boss 是頭目。
## net 之後七種是第二段的，腳本都寫好了（scripts/run/kinds/）：帶隊的人沿用聯賽的招式，三個頭目換成頭目版那一支（BossKind）。
const KINDS: Array[Dictionary] = [
	{"id": &"recruit", "name": "新兵", "line": "只會普通跳斬", "hp": 0},
	{"id": &"shield", "name": "盾兵", "line": "正面砸不動，砸他背後", "hp": 90},
	{"id": &"bomber", "name": "炸彈兵", "line": "抱著炸彈追你，倒下也會炸", "hp": 55},
	{"id": &"big", "name": "大塊頭", "line": "跳得慢，砸的圈很大", "hp": 200},
	{"id": &"monkey", "name": "瘦猴", "line": "會連跳兩下，一砸就飛", "hp": 85},
	{"id": &"lancer", "name": "矛兵", "line": "落地往前刺，從旁邊打他", "hp": 100},
	{"id": &"bull", "name": "瘋牛", "line": "引他去撞牆，他會暈", "hp": 420, "boss": true},
	{"id": &"net", "name": "網手", "line": "會丟網，躲到別人後面", "hp": 90},
	{"id": &"spin", "name": "陀螺", "line": "等他轉完頭暈再砸", "hp": 0},
	{"id": &"crack", "name": "裂地", "line": "裂縫只往前衝，站到旁邊", "hp": 0},
	{"id": &"triple", "name": "三連跳", "line": "第三次落地再打", "hp": 0},
	{"id": &"wall", "name": "鐵牆", "line": "正面砸會被彈開，砸他背後", "hp": 420, "boss": true},
	{"id": &"spear", "name": "獵人", "line": "他去撿矛的時候砸他", "hp": 420, "boss": true},
	{"id": &"champion", "name": "冠軍", "line": "震波來了就跳起來", "hp": 400, "boss": true},
]

## 觀眾丟的東西。
const DROPS: Array[Dictionary] = [
	{"id": &"chicken", "name": "雞腿", "line": "回血", "heal": 0.25},
	{"id": &"barrel", "name": "木桶", "line": "撞到就炸", "radius": 2.8, "damage": 45},
	{"id": &"drum", "name": "戰鼓", "line": "接下來三次跳斬不用等", "slashes": 3},
]

## 商人賣的四樣，每樣只能買一次，價錢是頭盔（待量）。兩張牌是哪兩張進商人站那一刻抽（RunProgress.shop_cards）。
## 雞腿、戰鼓的效果照 DROPS 的同一樣東西。
const GOODS: Array[Dictionary] = [
	{"id": &"card_common", "name": "普通牌", "line": "一張你還沒有的牌", "price": 4},
	{"id": &"card_rare", "name": "稀有牌", "line": "一張稀有以上的牌", "price": 7, "price_legend": 12},
	{"id": &"chicken", "name": "雞腿", "line": "馬上補血", "price": 3},
	{"id": &"drum", "name": "戰鼓", "line": "下一場前三次跳斬不用等", "price": 2},
]

## 怪事：每一大關抽一件、同一趟不重複（draw_event），每件兩個選項，選了什麼的後果在 RunProgress.choose_event。數字待量。
## ready 是做好了沒：false 的不會被抽到。follower（帶一個新兵幫你打）要先試玩家這邊多一個同隊的電腦行不行。
const EVENTS: Array[Dictionary] = [
	{"id": &"veteran", "name": "老兵", "line": "挨他一下，他教你一招", "options": ["挨一下", "走了"], "ready": true, "hp_cost": 30},
	{"id": &"gambler", "name": "賭徒", "line": "賭你下一場打倒 2 個人", "options": ["賭了", "不賭"], "ready": true, "goal": 2, "win": 4, "lose": 2},
	{"id": &"gift", "name": "貴族的禮物", "line": "兩樣選一樣", "options": ["雞腿", "戰鼓"], "ready": true},
	{"id": &"trader", "name": "換牌的人", "line": "交出一張牌，換三張選一張", "options": ["換", "不換"], "ready": true},
	{"id": &"follower", "name": "想跟你走的新兵", "line": "下一場他幫你打，頭盔少拿一半", "options": ["帶他", "不帶"], "ready": false, "hp": 60},
]

## 故事：每段只在第一次放。before 是第一次要進 [第幾大關（0 起算）, 第幾步] 之前放（空的是第一次通關之後放）；league 是 LeagueStory.STORIES 的哪一則（圖與字沿用）。
## 木造、石造、羅馬三段都是第一次走進那個場地之前。
const STORIES: Array[Dictionary] = [
	{"id": &"sold", "before": [0, 1], "league": "start"},
	{"id": &"wood", "before": [0, 4], "league": "wood"},
	{"id": &"stone", "before": [1, 4], "league": "stone"},
	{"id": &"rome", "before": [2, 4], "league": "rome"},
	{"id": &"free", "before": [], "league": "end"},
]


## 以下查表找不到都回傳空的。
static func station(id: StringName) -> Dictionary:
	return _find(STATIONS, id)


static func venue(id: StringName) -> Dictionary:
	return _find(VENUES, id)


static func hazard(id: StringName) -> Dictionary:
	return _find(HAZARDS, id)


static func perk(id: StringName) -> Dictionary:
	return _find(PERKS, id)


static func boon(id: StringName) -> Dictionary:
	return _find(BOONS, id)


static func kind(id: StringName) -> Dictionary:
	return _find(KINDS, id)


static func drop(id: StringName) -> Dictionary:
	return _find(DROPS, id)


static func good(id: StringName) -> Dictionary:
	return _find(GOODS, id)


static func event(id: StringName) -> Dictionary:
	return _find(EVENTS, id)


static func story(id: StringName) -> Dictionary:
	return _find(STORIES, id)


# ---------- 站與路線 ----------

## 這一站是整趟的第幾站（1 起算，1～STEPS）。
static func order_of(entry: Dictionary) -> int:
	return (entry["act"] as int) * STEPS_PER_ACT + (entry["step"] as int)


## 整趟的第 order 站（1 起算）在第幾大關（0 起算）、是那一大關的第幾步（1 起算）。
static func act_at(order: int) -> int:
	@warning_ignore("integer_division")
	return clampi((order - 1) / STEPS_PER_ACT, 0, ACTS - 1)


static func step_at(order: int) -> int:
	return order - act_at(order) * STEPS_PER_ACT


## 第 act 大關、第 step 步、第 lane 條路可能出現的每一筆（一筆就是固定的，好幾筆就是每趟抽一筆）。
static func variants(act: int, step: int, lane: int) -> Array[Dictionary]:
	return STATIONS.filter(func(entry: Dictionary) -> bool: return entry["act"] == act and entry["step"] == step and entry["lane"] == lane)


## 跟這一站同一格（同一大關、同一步、同一條路）可能出現的每一筆，含它自己。
static func variants_of(entry: Dictionary) -> Array[Dictionary]:
	return variants(entry["act"], entry["step"], entry["lane"])


## 這一趟的每一站（STEPS 格，照順序）：每站一格，裡面是這一站可以選的（一筆或兩筆，照 lane 排）。同一個種子抽出來的都一樣。
static func draw_route(run_seed: int) -> Array[Array]:
	var route: Array[Array] = []
	for order in range(1, STEPS + 1):
		var act := act_at(order)
		var step := step_at(order)
		var open: Array[Dictionary] = []
		for lane in 2:
			var found := variants(act, step, lane)
			if found.is_empty():
				continue
			var rng := RandomNumberGenerator.new()
			rng.seed = hash([run_seed, "route", order, lane])
			open.append(found[rng.randi_range(0, found.size() - 1)])
		assert(not open.is_empty(), "第 %d 大關第 %d 步沒有東西" % [act + 1, step])
		route.append(open)
	return route


## 整趟的第 order 站在哪個場地（同一站的每一筆都在同一個場地）。
static func venue_at(order: int) -> Dictionary:
	return venue(variants(act_at(order), step_at(order), 0)[0]["venue"])


## 打贏這一站補多少血（占血量上限）、這一站對手的跳斬幾成痛：站上有寫照站上的，沒寫照那一大關的 ACT_TUNING。
static func heal_of(entry: Dictionary) -> float:
	return entry.get("heal", ACT_TUNING[entry["act"]]["heal"])


static func foe_damage_of(entry: Dictionary) -> float:
	return entry.get("foe_damage", ACT_TUNING[entry["act"]]["foe_damage"])


static func diameter_of(entry: Dictionary) -> float:
	return venue(entry["venue"])["diameter"]


## 要不要打（一般、硬仗、頭目）。休息、商人、怪事不用。
static func is_fight(entry: Dictionary) -> bool:
	return entry["kind"] == StationKind.FIGHT or entry["kind"] == StationKind.BOSS


static func is_boss_kind(id: StringName) -> bool:
	return kind(id).get("boss", false)


static func match_rules(entry: Dictionary) -> MatchRules:
	assert(is_fight(entry), "這一站不用打：%s" % entry["id"])
	var rules := MatchRules.create(entry["fighters"], 0, diameter_of(entry), 1, MatchRules.MIN_FIGHTERS)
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


## 打倒他拿幾個頭盔：頭目 3 個，其他（帶隊的人也是）1 個。
static func loot_for(victim: SlimeCharacter) -> int:
	return LOOT_BOSS if victim.kind != null and is_boss_kind(victim.kind.id) else LOOT_NORMAL


# ---------- 抽牌、抽強化、抽怪事 ----------

## 現在抽得到的牌：效果做好了、還沒拿過、不在 banned 裡、跟手上的牌不打架。
static func open_perks(owned: Array[StringName], banned: Array[StringName] = []) -> Array[Dictionary]:
	return PERKS.filter(func(entry: Dictionary) -> bool:
		if not entry["ready"] or entry["id"] in owned or entry["id"] in banned:
			return false
		return not (entry.get("not_with", []) as Array).any(func(other: StringName) -> bool: return other in owned)
	)


## 抽三張不一樣、還沒拿過的牌（牌不夠三張就有幾張給幾張，可能是空的）。手上有某一派的牌，至少一張同派；want_rare 就至少一張稀有以上。
## 互相打架的牌不會同時出現在三張裡。
static func draw_offer(rng: RandomNumberGenerator, owned: Array[StringName], want_rare := false, banned: Array[StringName] = []) -> Array[StringName]:
	var pool := open_perks(owned, banned)
	var schools := owned.map(func(id: StringName) -> StringName: return perk(id)["school"])
	var picked: Array[Dictionary] = []
	# 先抽一定要有的，再抽剩下的，最後洗牌。
	var same := pool.filter(func(entry: Dictionary) -> bool: return entry["school"] in schools)
	if not same.is_empty():
		_take(rng, same, pool, picked)
	var rares := pool.filter(_is_rare)
	if want_rare and not picked.any(_is_rare) and not rares.is_empty():
		_take(rng, rares, pool, picked)
	while picked.size() < OFFER_COUNT and not pool.is_empty():
		_take(rng, pool, pool, picked)
	var ids: Array[StringName] = []
	while not picked.is_empty():
		ids.append(picked.pop_at(rng.randi_range(0, picked.size() - 1))["id"])
	return ids


## 商人的兩張牌：[普通的那張, 稀有以上的那張]，沒牌可賣的那一格是空的。手上有某一派的牌就先抽同派的。
static func draw_shop_cards(rng: RandomNumberGenerator, owned: Array[StringName]) -> Array[StringName]:
	var pool := open_perks(owned)
	var schools := owned.map(func(id: StringName) -> StringName: return perk(id)["school"])
	var cards: Array[StringName] = []
	for rare: bool in [false, true]:
		var fits := pool.filter(func(entry: Dictionary) -> bool: return _is_rare(entry) == rare)
		var same := fits.filter(func(entry: Dictionary) -> bool: return entry["school"] in schools)
		if fits.is_empty():
			cards.append(&"")
			continue
		var picked: Array[Dictionary] = []
		_take(rng, same if not same.is_empty() else fits, pool, picked)
		cards.append(picked[0]["id"])
		# 剛抽走的那張會讓跟它打架的牌不該再出現。
		pool = pool.filter(func(entry: Dictionary) -> bool: return not picked[0]["id"] in (entry.get("not_with", []) as Array))
	return cards


## 打贏第 act 大關的頭目後擺出來的幾個強化：已經帶著的（owned）不會再出現。同一個種子、同一大關抽出來的都一樣。
static func draw_boons(run_seed: int, act := 0, owned: Array[StringName] = []) -> Array[StringName]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "boon", act])
	var left: Array = BOONS.map(func(entry: Dictionary) -> StringName: return entry["id"]).filter(func(id: StringName) -> bool: return not id in owned)
	var ids: Array[StringName] = []
	while ids.size() < BOON_OFFER_COUNT and not left.is_empty():
		ids.append(left.pop_at(rng.randi_range(0, left.size() - 1)))
	return ids


## 這一趟第 act 大關遇到哪一件怪事：照種子把做好的怪事洗一次，一大關拿一件，同一趟不重複（怪事比大關少才會輪回去）。
static func draw_event(run_seed: int, act := 0) -> StringName:
	var ready: Array = EVENTS.filter(func(entry: Dictionary) -> bool: return entry["ready"]).map(func(entry: Dictionary) -> StringName: return entry["id"])
	assert(not ready.is_empty(), "沒有做好的怪事")
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "event"])
	var order: Array[StringName] = []
	while not ready.is_empty():
		order.append(ready.pop_at(rng.randi_range(0, ready.size() - 1)))
	return order[act % order.size()]


static func _is_rare(entry: Dictionary) -> bool:
	return entry["rarity"] != Rarity.COMMON


## 從 from 照稀有度的機會抽一張（某個稀有度沒牌了，機會分給其他的），從 pool 拿走、放進 picked。
## 抽到之後，跟它打架的牌也從 pool 拿掉。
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
	for other: StringName in entry.get("not_with", []):
		pool.erase(perk(other))
	picked.append(entry)


static func _find(list: Array[Dictionary], id: StringName) -> Dictionary:
	for entry in list:
		if entry["id"] == id:
			return entry
	return {}
