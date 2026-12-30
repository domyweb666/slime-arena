class_name TeamTurns
extends Node
## 同一隊的對手輪流上（GameManager 在 enemies_allied 的場次放一個，每種對手都適用）：
## 每個人都可以盯著同一個人，不會有一隻找不到目標在旁邊閒晃；但是同時出招的最多兩個，
## 有人跳出去之後也要隔一下才換下一個，被圍的人才有空檔反擊。
## 頭目的招式快好了（SignatureMove.wants_turn）就留一個名額給他，小兵那段時間最多只佔另一個：加起來還是兩個。

const ATTACKERS := 2
const WATCHERS := 9.0
## 有人跳出去之後，其他人隔幾秒才能再開始瞄準（衝撞不受這個限制）。打進羅馬照這一站的強度階（AIProfile.TIERS 的 team_gap），其他場次用這個。
const ATTACK_GAP := 3.5
## 排不到的人離能出手還差幾秒：輪到他不用從頭等。
const TURN_WAIT := 0.4
## 可以換人之後，等最久的那個先挑幾秒，不然跳得慢的會一直輪不到。
const HEAD_START := 1.0

var _team := 0
var _gap := ATTACK_GAP
var _gap_left := 0.0
var _clock := 0.0
## 每個人上一次出手是第幾秒。
var _last_turn: Dictionary[SlimeCharacter, float] = {}


static func create(team: int) -> TeamTurns:
	assert(team != 0, "沒隊伍的人不用輪流")
	var made := TeamTurns.new()
	made.name = "TeamTurns"
	made._team = team
	return made


func _ready() -> void:
	var gm := get_parent() as GameManager
	if gm != null and not gm.station.is_empty():
		_gap = AIProfile.TIERS[AIProfile.station_tier(gm.station)]["team_gap"]
	GameEvents.slash_started.connect(_on_slash_started)


func _on_slash_started(who: SlimeCharacter, _at: Vector3) -> void:
	if who.team == _team:
		_gap_left = _gap
		_last_turn[who] = _clock


## 電腦比這裡早動腦（AIController.process_priority），所以同一幀一起開始瞄準的也收得回來。
func _process(delta: float) -> void:
	_gap_left -= delta
	_clock += delta
	var mates: Array[AIController] = []
	for node in get_tree().get_nodes_in_group(AIController.GROUP):
		var ai := node as AIController
		if ai._character.team == _team and ai._character.is_alive() and ai._profile != null:
			ai._profile.max_on_target = WATCHERS
			mates.append(ai)
	if mates.size() <= 1:
		return
	var busy := mates.filter(func(ai: AIController) -> bool: return is_attacking(ai._character))
	# 等著出招的頭目：其他人只能用 room 個名額，多出來還在瞄準的收回去。
	var keeper: AIController = null
	for ai in mates:
		if ai not in busy and ai._character.signature != null and ai._character.signature.wants_turn():
			keeper = ai
	var room := ATTACKERS if keeper == null else ATTACKERS - 1
	for i in range(busy.size() - 1, -1, -1):
		if busy.size() > room and busy[i]._character.slash.is_aiming:
			busy[i]._character.slash.cancel_aim()
			busy.remove_at(i)
	var full := busy.size() >= room
	if not full and _gap_left <= -HEAD_START:
		return
	var first: AIController = null
	if not full and _gap_left <= 0.0:
		for ai in mates:
			if ai not in busy and ai._character.kind != null and not RunData.is_boss_kind(ai._character.kind.id) and (first == null or _waited_since(ai) < _waited_since(first)):
				first = ai
	for ai in mates:
		if ai in busy or ai == first:
			continue
		ai._ready_time = minf(ai._ready_time, ai._profile.hesitation - TURN_WAIT)
		ai._punish_left = 0.0
		ai._turn_hold = 0.1
		if busy.size() >= (ATTACKERS if ai == keeper else room):
			ai._crowd_wait = maxf(ai._crowd_wait, 0.1)
			var move := ai._character.signature
			if move != null and not move.is_casting():
				move.cooldown_left = maxf(move.cooldown_left, 0.1)


func _waited_since(ai: AIController) -> float:
	return _last_turn.get(ai._character, 0.0)


## 正在出招：瞄準、跳、成名技的警示與出招，還有瘦猴兩下之間。
static func is_attacking(who: SlimeCharacter) -> bool:
	if who.slash.is_aiming or who.slash.is_casting() or (who.signature != null and who.signature.is_threatening()):
		return true
	return who.kind != null and who.kind.get(&"_next_leap") == true


## 這個人現在的出手打不打得到 victim（測試與量測數「同時幾個人在打他」用）：瞄準、招式的警示與出招、瘦猴兩下之間都算；
## 已經跳出去的看落點圈罩不罩得到他，寬限跟電腦判斷要不要閃同一個算法。
## 只數 is_attacking 會多算：頭目的招式連自己人也打得到（獵人的矛、瘋牛的衝撞），小兵會跳開躲，那一跳照樣佔名額，落點卻在好幾公尺外。
static func threatens(who: SlimeCharacter, victim: SlimeCharacter) -> bool:
	if not who.is_alive() or not is_attacking(who):
		return false
	if not who.slash.is_casting():
		return true
	var margin := Cfg.data.slash_hit_leniency + AIController.DODGE_MARGIN
	var area := who.slash.cast_area()
	if area != null:
		return area.contains(victim.global_position, margin)
	return victim.flat_distance_to(who.slash.cast_target) < who.slash.cast_radius() + margin
