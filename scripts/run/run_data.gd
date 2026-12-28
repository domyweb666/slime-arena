class_name RunData
extends RefCounted
## 「打進羅馬」的資料表：八站、場地、規則、牌、強化、對手、商人、怪事、故事、觀眾丟的東西。只有資料與查表，要調數字都改這裡。
## 牌的效果在 Perks，強化的效果在 Boons，規則的效果在 Hazard，對手的行為在 EnemyKind，丟下來的東西在 CrowdDrop。
## 第二段各塊怎麼接：docs/第二段-接點說明.md。

## FIGHT、BOSS 要打；REST、SHOP、EVENT 不用打。新的種類只能加在最後面（存檔與畫面都不存這個數字，但測試會比）。
enum StationKind { FIGHT, REST, BOSS, SHOP, EVENT }
enum Rarity { COMMON, RARE, LEGEND }

## 打贏一場補多少、休息補多少（占血量上限）。站上有寫 heal 的照站上的。
## 打贏原本補 15%：整趟連打 100 趟，第 2 站只有 66% 的人過、走過瘋牛的 34%；改 30% 是 84%、42%（單站把進場血調高量不出差別，差在殘血進場的那些人）。
const WIN_HEAL := 0.3
const REST_HEAL := 0.4
## 頭盔：打倒一般對手、打倒頭目各拿幾個。
const LOOT_NORMAL := 1
const LOOT_BOSS := 3
## 沒指定場地時的直徑（測試與舊程式用）；每一站實際多大看 VENUES。
const ARENA_DIAMETER := 16.0
const STEPS := 8
const OFFER_COUNT := 3
## 打贏瘋牛後擺幾個強化出來選。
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

## 站：step 是第幾站（1 起算）；lane 是路線圖上面那條（0）還是下面那條（1）；venue 是場地（VENUES 的 id）。
## 同一個 step、lane 有好幾筆就是「這一趟照種子抽一筆」（draw_route），第 8 站抽哪個頭目另外看 pick_final_boss。
## 要打的站（FIGHT、BOSS）還有：fighters 含玩家；opponent_hp 是沒有自己血量的對手用的血；kinds 每個對手一格；
## elites 照 MatchRules.elites（頭目、帶隊的人的體型、造型、招式走原本那套），排在 kinds 的最前面幾個；allied 是對手全部同一隊；
## helmets 贏了多拿幾個；rare 三選一保證一張稀有以上；hard 是硬仗（路線圖上要看得出來）；
## zone_pace 是縮圈時間乘幾倍；difficulty 是電腦多強。
## 有才寫的：heal 打贏補多少（沒寫是 WIN_HEAL）；boon 打贏不選牌、改選跳斬的強化；waves 圍攻每一波是 kinds 的哪幾格；
## foe_damage 這一站對手的跳斬只有幾成痛（RunMatch.soften_foes）。
## 前 4 站的人數、血、縮圈是第一段量好的，不准動（route 測試會比）。
const STATIONS: Array[Dictionary] = [
	{
		"id": &"sand", "step": 1, "lane": 0, "venue": &"sand", "kind": StationKind.FIGHT, "name": "沙坑", "line": "沒有特別規則",
		"fighters": 3, "opponent_hp": 100, "hazards": [], "kinds": [&"recruit", &"recruit"], "elites": [], "allied": false,
		"helmets": 0, "rare": false, "hard": false, "zone_pace": 0.4, "difficulty": MatchSetup.Difficulty.EASY,
		# 對手的跳斬打 7 折、打贏補滿（整趟連打，每批 100 趟）：打 7 折這一站過關 88% 變 96%。殘血（不到 100 滴）進第 2 站的人只有一半過，
		# 滿血進去的 84%；補滿之後第 2 站過關 77% 變 85%。第 2 站自己也打 7 折試過，滿血進場的人 83% 與 84%，量不出差別，沒留。
		"foe_damage": 0.7, "heal": 1.0,
	},
	{
		"id": &"spikes", "step": 2, "lane": 0, "venue": &"sand", "kind": StationKind.FIGHT, "name": "尖刺牆", "line": "撞上牆會扣血，你也一樣",
		"fighters": 4, "opponent_hp": 110, "hazards": [&"spikes"], "kinds": [&"big", &"monkey", &"recruit"], "elites": [], "allied": false,
		"helmets": 0, "rare": false, "hard": false, "zone_pace": 0.3, "difficulty": MatchSetup.Difficulty.EASY,
	},
	{
		"id": &"pit", "step": 2, "lane": 1, "venue": &"sand", "kind": StationKind.FIGHT, "name": "深坑", "line": "掉進中間的洞就出局",
		"fighters": 4, "opponent_hp": 110, "hazards": [&"pit"], "kinds": [&"big", &"monkey", &"recruit"], "elites": [], "allied": false,
		"helmets": 2, "rare": false, "hard": false, "zone_pace": 0.3, "difficulty": MatchSetup.Difficulty.EASY,
	},
	{
		"id": &"hard", "step": 3, "lane": 0, "venue": &"sand", "kind": StationKind.FIGHT, "name": "硬仗", "line": "有尖刺牆，對手都不好惹",
		"fighters": 5, "opponent_hp": 110, "hazards": [&"spikes"], "kinds": [&"shield", &"bomber", &"lancer", &"recruit"], "elites": [], "allied": false,
		"helmets": 0, "rare": true, "hard": true, "zone_pace": 0.3, "difficulty": MatchSetup.Difficulty.NORMAL,
	},
	{
		"id": &"rest", "step": 3, "lane": 1, "venue": &"sand", "kind": StationKind.REST, "name": "休息", "line": "不用打，補一大口血",
	},
	{
		"id": &"boss", "step": 4, "lane": 0, "venue": &"sand", "kind": StationKind.BOSS, "name": "瘋牛", "line": "他帶了兩個小兵，三個一起打你",
		"fighters": 4, "opponent_hp": 90, "hazards": [], "kinds": [&"bull", &"recruit", &"recruit"], "elites": ["bull"], "allied": true,
		"helmets": 0, "rare": false, "hard": false, "zone_pace": 0.6, "difficulty": MatchSetup.Difficulty.NORMAL,
		"heal": 1.0, "boon": true,
	},
	# ---------- 第 5 站：木造，上面三種規則抽一種，下面是怪事 ----------
	{
		"id": &"brazier", "step": 5, "lane": 0, "venue": &"wood", "kind": StationKind.FIGHT, "name": "火盆", "line": "火盆倒了會燒一片",
		"fighters": 5, "opponent_hp": 110, "hazards": [&"brazier"], "kinds": [&"net", &"monkey", &"lancer", &"recruit"], "elites": [], "allied": false,
		"helmets": 0, "rare": false, "hard": false, "zone_pace": 0.24, "difficulty": MatchSetup.Difficulty.NORMAL,
	},
	{
		"id": &"log", "step": 5, "lane": 0, "venue": &"wood", "kind": StationKind.FIGHT, "name": "滾木", "line": "大木頭滾過來就跳起來",
		# 代打（3 張牌加二段、滿血）：電腦普通是 78～82%；改困難是 66%（80 場，一場 20 秒）。
		# 瘋牛放軟、牌砍過之後整趟連打 200 趟，這一站困難只剩 57%（8/14），第 5～7 站合起來只有一半的人活著走完，改回普通：隨機三張牌加隨機強化 82%（40 場）。
		"fighters": 5, "opponent_hp": 110, "hazards": [&"log"], "kinds": [&"big", &"monkey", &"shield", &"recruit"], "elites": [], "allied": false,
		"helmets": 0, "rare": false, "hard": false, "zone_pace": 0.24, "difficulty": MatchSetup.Difficulty.NORMAL,
	},
	{
		"id": &"ring", "step": 5, "lane": 0, "venue": &"wood", "kind": StationKind.FIGHT, "name": "小擂台", "line": "圈一開始就很小，牆很遠",
		"fighters": 5, "opponent_hp": 110, "hazards": [&"ring"], "kinds": [&"net", &"bomber", &"recruit", &"recruit"], "elites": [], "allied": false,
		"helmets": 0, "rare": false, "hard": false, "zone_pace": 0.24, "difficulty": MatchSetup.Difficulty.NORMAL,
	},
	{
		"id": &"event", "step": 5, "lane": 1, "venue": &"wood", "kind": StationKind.EVENT, "name": "怪事", "line": "不用打，路上遇到一個人",
	},
	# ---------- 第 6 站：木造，上面兩種硬仗抽一種，下面是商人 ----------
	{
		"id": &"pen", "step": 6, "lane": 0, "venue": &"wood", "kind": StationKind.FIGHT, "name": "牛欄", "line": "牛會從門衝出來，跳起來就沒事",
		# 整趟連打 200 趟這一站電腦困難是 50%（9/18）；改普通，隨機四張牌加隨機強化、血 135 是 68%（40 場，一場 22 秒）。
		"fighters": 5, "opponent_hp": 120, "hazards": [&"pen"], "kinds": [&"spin", &"net", &"shield", &"recruit"], "elites": ["spin"], "allied": false,
		"helmets": 0, "rare": true, "hard": true, "zone_pace": 0.24, "difficulty": MatchSetup.Difficulty.NORMAL,
	},
	{
		"id": &"bounty", "step": 6, "lane": 0, "venue": &"wood", "kind": StationKind.FIGHT, "name": "懸賞", "line": "打倒戴金冠的人多拿 3 個頭盔",
		"fighters": 5, "opponent_hp": 120, "hazards": [&"bounty"], "kinds": [&"crack", &"lancer", &"bomber", &"big"], "elites": ["crack"], "allied": false,
		"helmets": 0, "rare": true, "hard": true, "zone_pace": 0.24, "difficulty": MatchSetup.Difficulty.HARD,
	},
	{
		"id": &"shop", "step": 6, "lane": 1, "venue": &"wood", "kind": StationKind.SHOP, "name": "商人", "line": "不用打，拿頭盔換東西",
	},
	# ---------- 第 7 站：石造，上面兩種硬仗抽一種，下面是休息 ----------
	{
		"id": &"siege", "step": 7, "lane": 0, "venue": &"stone", "kind": StationKind.FIGHT, "name": "圍攻", "line": "他們同一隊，一波一波進來",
		"fighters": 7, "opponent_hp": 120, "hazards": [&"siege"], "kinds": [&"triple", &"lancer", &"recruit", &"monkey", &"shield", &"net"], "elites": ["triple"], "allied": true,
		# 代打（5 張牌加二段、血 105）：電腦困難、每波 12 秒是 10～33%；改普通是 38%（40 場）；普通加每波 16 秒是 40%（80 場，一場 42 秒）。
		"helmets": 0, "rare": true, "hard": true, "zone_pace": 0.34, "difficulty": MatchSetup.Difficulty.NORMAL,
		"waves": [[2, 3], [4, 5], [0, 1]],
	},
	{
		"id": &"spikepit", "step": 7, "lane": 0, "venue": &"stone", "kind": StationKind.FIGHT, "name": "刺牆深坑", "line": "有尖刺牆，中間還有洞",
		# 代打（5 張牌加二段、血 105）：電腦困難、4 個對手是 27.5%；改普通 35%；普通再拿掉炸彈兵（剩 3 個對手）是 52.5%（80 場，一場 16 秒）。
		"fighters": 4, "opponent_hp": 120, "hazards": [&"spikes", &"pit"], "kinds": [&"triple", &"big", &"shield"], "elites": ["triple"], "allied": false,
		"helmets": 0, "rare": true, "hard": true, "zone_pace": 0.34, "difficulty": MatchSetup.Difficulty.NORMAL,
	},
	{
		"id": &"rest_stone", "step": 7, "lane": 1, "venue": &"stone", "kind": StationKind.REST, "name": "休息", "line": "不用打，補一大口血",
	},
	# ---------- 第 8 站：羅馬，三個頭目出一個（pick_final_boss） ----------
	{
		"id": &"boss_wall", "step": 8, "lane": 0, "venue": &"rome", "kind": StationKind.BOSS, "name": "鐵牆", "line": "正面砸會被彈開，跳到他背後砸",
		# 整趟連打量到走到這裡的人平均還有 147 滴血、五張牌加一個強化，照這個進場狀態量（代打，各 80 場）：
		# 原本帶炸彈兵加新兵、小兵打 6 折、盾擊 20 是 85%；改成三個新兵（血 130、不打折）、盾擊 30 是 45%，一場 39 秒。
		# 整趟裡他比單站難打很多（走到這裡的人牌比較少）：14 場只贏 1 場。新兵血 130 改 100（兩下倒；110 還是三下，單站 44%、100 是 42%，代打量不出差別），
		# 新兵跳斬再打 7 折（WallKind）之後整趟 17 場贏 10 場。
		"fighters": 5, "opponent_hp": 100, "hazards": [], "kinds": [&"wall", &"recruit", &"recruit", &"recruit"], "elites": ["wall"], "allied": true,
		"helmets": 0, "rare": false, "hard": false, "zone_pace": 0.3, "difficulty": MatchSetup.Difficulty.HARD,
	},
	{
		"id": &"boss_spear", "step": 8, "lane": 0, "venue": &"rome", "kind": StationKind.BOSS, "name": "獵人", "line": "矛丟出來就閃，他去撿矛時砸他",
		# 同上的進場狀態：原本帶瘦猴加新兵、小兵打 6 折、矛 25 是 80%；改成瘦猴加兩個新兵（新兵血 130、不打折）、矛 35 而且丟得更勤是 54%，一場 37 秒。
		"fighters": 5, "opponent_hp": 130, "hazards": [], "kinds": [&"spear", &"monkey", &"recruit", &"recruit"], "elites": ["spear"], "allied": true,
		"helmets": 0, "rare": false, "hard": false, "zone_pace": 0.3, "difficulty": MatchSetup.Difficulty.NORMAL,
	},
	{
		"id": &"boss_champion", "step": 8, "lane": 0, "venue": &"rome", "kind": StationKind.BOSS, "name": "冠軍", "line": "震波來了就跳起來",
		# 同上的進場狀態：原本新兵血 90、打 6 折、招式打七折是 65%；新兵血 130、不打折、招式不打折（每跳 28、震波 22）是 44%，一場 36 秒。
		# 整趟裡 32 場只贏 8 場。新兵血 130 改 100、新兵跳斬打 8 折（ChampionKind）之後整趟 7 場贏 6 場，場數太少，可能鬆過頭，要再單獨量。
		"fighters": 4, "opponent_hp": 100, "hazards": [], "kinds": [&"champion", &"recruit", &"recruit"], "elites": ["champion"], "allied": true,
		"helmets": 0, "rare": false, "hard": false, "zone_pace": 0.3, "difficulty": MatchSetup.Difficulty.NORMAL,
	},
]
## 第 8 站的頭目（KINDS 的 id），照這個順序出：還沒打倒過的先出，都打倒過就照種子抽。
const FINAL_BOSSES: Array[StringName] = [&"wall", &"spear", &"champion"]

## 規則。腳本在 Hazard.SCRIPTS。spikes、pit 是第一段做好的；後面六種的數字是第二段規格第八節的起始值（待量），腳本還是空的。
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

## 跳斬的強化：就是原本的五本技能書（SkillBook），打贏瘋牛後抽三個擺出來選一個，這一趟帶著，一次只帶一個。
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

## 怪事：一趟抽一件（draw_event），每件兩個選項，選了什麼的後果在 RunProgress.choose_event。數字待量。
## ready 是做好了沒：false 的不會被抽到。follower（帶一個新兵幫你打）要先試玩家這邊多一個同隊的電腦行不行。
const EVENTS: Array[Dictionary] = [
	{"id": &"veteran", "name": "老兵", "line": "挨他一下，他教你一招", "options": ["挨一下", "走了"], "ready": true, "hp_cost": 30},
	{"id": &"gambler", "name": "賭徒", "line": "賭你下一場打倒 2 個人", "options": ["賭了", "不賭"], "ready": true, "goal": 2, "win": 4, "lose": 2},
	{"id": &"gift", "name": "貴族的禮物", "line": "兩樣選一樣", "options": ["雞腿", "戰鼓"], "ready": true},
	{"id": &"trader", "name": "換牌的人", "line": "交出一張牌，換三張選一張", "options": ["換", "不換"], "ready": true},
	{"id": &"follower", "name": "想跟你走的新兵", "line": "下一場他幫你打，頭盔少拿一半", "options": ["帶他", "不帶"], "ready": false, "hp": 60},
]

## 故事：每段只在第一次放。before_step 是第一次要進第幾站之前放（0 是第一次打贏第 8 站之後放）；league 是 LeagueStory.STORIES 的哪一則（圖與字沿用）。
const STORIES: Array[Dictionary] = [
	{"id": &"sold", "before_step": 1, "league": "start"},
	{"id": &"wood", "before_step": 5, "league": "wood"},
	{"id": &"stone", "before_step": 7, "league": "stone"},
	{"id": &"rome", "before_step": 8, "league": "rome"},
	{"id": &"free", "before_step": 0, "league": "end"},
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

## 第 step 站、第 lane 條路可能出現的每一筆（一筆就是固定的，好幾筆就是每趟抽一筆）。
static func variants(step: int, lane: int) -> Array[Dictionary]:
	return STATIONS.filter(func(entry: Dictionary) -> bool: return entry["step"] == step and entry["lane"] == lane)


## 這一趟的八站：每站一格，裡面是這一站可以選的（一筆或兩筆，照 lane 排）。同一個種子、同一個頭目抽出來的都一樣。
static func draw_route(run_seed: int, final_boss: StringName) -> Array[Array]:
	var route: Array[Array] = []
	for step in range(1, STEPS + 1):
		var open: Array[Dictionary] = []
		for lane in 2:
			var found := variants(step, lane)
			if step == STEPS:
				found = found.filter(func(entry: Dictionary) -> bool: return entry["kinds"][0] == final_boss)
			if found.is_empty():
				continue
			var rng := RandomNumberGenerator.new()
			rng.seed = hash([run_seed, "route", step, lane])
			open.append(found[rng.randi_range(0, found.size() - 1)])
		assert(not open.is_empty(), "第 %d 站沒有東西（頭目 %s）" % [step, final_boss])
		route.append(open)
	return route


## 這一趟第 8 站出哪個頭目：還沒打倒過的先出（照 FINAL_BOSSES 的順序），三個都打倒過就照種子抽。
static func pick_final_boss(run_seed: int, beaten: Array[StringName]) -> StringName:
	for id in FINAL_BOSSES:
		if not id in beaten:
			return id
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "boss"])
	return FINAL_BOSSES[rng.randi_range(0, FINAL_BOSSES.size() - 1)]


## 第 step 站在哪個場地（同一站的每一筆都在同一個場地）。
static func venue_at(step: int) -> Dictionary:
	return venue(variants(step, 0)[0]["venue"])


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


## 打贏瘋牛後擺出來的幾個強化。同一個種子抽出來的都一樣。
static func draw_boons(run_seed: int) -> Array[StringName]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "boon"])
	var left := BOONS.map(func(entry: Dictionary) -> StringName: return entry["id"])
	var ids: Array[StringName] = []
	while ids.size() < BOON_OFFER_COUNT and not left.is_empty():
		ids.append(left.pop_at(rng.randi_range(0, left.size() - 1)))
	return ids


## 這一趟遇到哪一件怪事。同一個種子抽出來的都一樣。
static func draw_event(run_seed: int) -> StringName:
	var ready := EVENTS.filter(func(entry: Dictionary) -> bool: return entry["ready"])
	assert(not ready.is_empty(), "沒有做好的怪事")
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, "event"])
	return ready[rng.randi_range(0, ready.size() - 1)]["id"]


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
