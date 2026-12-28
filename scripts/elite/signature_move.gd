class_name SignatureMove
extends Node
## 成名技的共同底層：警示 → 出招 → 破綻，加上冷卻、同時只能有一個人出招、無敵打不到、死亡時清乾淨。
## 掛在 SlimeCharacter 底下（learn_move），角色在 SKILL 狀態時每幀呼叫 update_cast，所以暫停、命中停頓時自動跟著停。
## 每一招只寫自己不一樣的地方：_begin、_on_active、_update_active、opening。

enum Phase { NONE, WARN, ACTIVE, REST }

const GROUP := &"signature_moves"
## 開場、復活後最快幾秒才能出招。
const FIRST_WAIT := 6.0
## 紅色警示最後這麼多秒不再跟著人轉：看到最後的位置之後一定有半秒可以躲。
const LOCK_TIME := 0.5
## 一次出招最多打掉同一個人幾成的血：滿血的人不會被一招打死。
const MAX_SHARE := 0.8
## 瞄人時往他跑的方向多看幾秒。
const LEAD_TIME := 0.25
## 等了這麼多秒還沒有好時機，就放寬條件。
const PATIENCE := 2.5
## 冷卻剩不到這麼多秒就算「快好了」（eager 的人用）。
const DUE_LEAD := 1.0
## 快好了、對手卻在出招距離外：走到比最遠出招距離再近這麼多的地方站定。
const DUE_STEP_IN := 0.5

var id := ""
var data: Dictionary = {}
var phase := Phase.NONE
var phase_time := 0.0
var phase_length := 0.0
var cooldown_left := FIRST_WAIT
## 現在會打到的那塊地；沒有就是 null。
var area: MoveArea
var direction := Vector3.BACK
var target: SlimeCharacter
## 這個破綻是不是頭暈（頭上寫「暈」）。
var dizzy := false
## 出過幾次招（電腦用它分辨是不是同一次）。
var casts := 0
## 頭目換招的那一下（roar）：原地停著、打不斷、地上沒有紅區。聯賽的菁英不會用到。
var roaring := false
## 電腦給：把落點拉回安全區裡（point -> point）。沒給就不管。
var keep_safe := Callable()
## 第 8 站的頭目用（BossKind 打開）：招式快好了就自己走進出招距離（errand），同隊輪流時幫他留一個名額（TeamTurns）。
## 不開的話，習慣站遠的電腦會一直待在出招距離外，名額又被小兵輪流佔著，整場出不了招。
var eager := false

var _character: SlimeCharacter
var _cfg: GameConfig
## 這次出招每個人已經被打掉多少血。
var _dealt: Dictionary[SlimeCharacter, int] = {}
## 這一下已經打過的人。
var _touched: Array[SlimeCharacter] = []
var _ready_time := 0.0
## 在第幾幀出招的。
var _start_frame := -1


static func create(move_id: String, move_data: Dictionary) -> SignatureMove:
	var move := (move_data["script"] as GDScript).new() as SignatureMove
	move.id = move_id
	move.data = move_data
	move.name = "SignatureMove"
	return move


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null and not data.is_empty(), "成名技要用 SlimeCharacter.learn_move 掛上去")
	assert(data["warn"] >= LOCK_TIME, "警示不可以比 %.1f 秒短：%s" % [LOCK_TIME, id])
	_cfg = Cfg.data
	add_to_group(GROUP)
	add_child(EliteVfx.create(self, _character))


# ---------- 給角色、電腦、畫面問的 ----------

func is_casting() -> bool:
	return phase != Phase.NONE


## 警示或出招中（破綻不算）：全場同一時間只有一個人可以這樣。
func is_threatening() -> bool:
	return phase in [Phase.WARN, Phase.ACTIVE]


## 露出破綻：現在打他最划算。
func is_exposed() -> bool:
	return phase == Phase.REST and time_left() > 0.2


func time_left() -> float:
	return maxf(phase_length - phase_time, 0.0)


func progress() -> float:
	return clampf(phase_time / phase_length, 0.0, 1.0) if phase_length > 0.0 else 1.0


## 出招中挨打不會被打斷（照樣扣血）。預設只有警示的時候打得斷。
func is_armored() -> bool:
	return phase == Phase.ACTIVE or roaring


func is_airborne() -> bool:
	return false


## 擋不擋得下 attacker 從 point 打過來的攻擊。
func blocks_from(_point: Vector3, _attacker: SlimeCharacter = null) -> bool:
	return false


## 連自己同隊的人也打得到（瘋牛的衝撞）。
func hits_allies() -> bool:
	return false


## 有事要先走過去做的地方（獵人撿矛）；沒有就是 INF。電腦看這個決定往哪走。
## eager 的人招式快好了、最近的對手卻在出招距離外：走到出得了招的地方站定。
func errand() -> Vector3:
	var foe := _nearest_foe() if is_due() else null
	if foe == null:
		return Vector3.INF
	var stand_at := float(data["far"]) - DUE_STEP_IN
	var away := _character.global_position - foe.global_position
	away.y = 0.0
	return foe.global_position + away.normalized() * stand_at if away.length() > stand_at else Vector3.INF


## eager 的人招式快好了：冷卻剩不到 DUE_LEAD 秒、人也能動。
func is_due() -> bool:
	return eager and cooldown_left <= DUE_LEAD and phase == Phase.NONE and _character.can_act()


## 快好了、對手也在出招距離裡：同隊輪流（TeamTurns）要留一個名額給他。
func wants_turn() -> bool:
	var foe := _nearest_foe() if is_due() else null
	if foe == null:
		return false
	var distance := _character.flat_distance_to(foe.global_position)
	return distance >= float(data["near"]) and distance <= float(data["far"])


## 震波還有幾秒掃到 point（沒有要跳過去的東西就是 INF）。
func wave_reaches_in(_point: Vector3) -> float:
	return INF


## 打不打得到還沒打過的人：看得到的時機。回傳要對誰出招，沒有好時機就是 null。
func opening(enemies: Array[SlimeCharacter]) -> SlimeCharacter:
	var best: SlimeCharacter = null
	var best_distance: float = data["far"]
	for enemy in enemies:
		var distance := _character.flat_distance_to(enemy.global_position)
		if distance >= data["near"] and distance <= best_distance and (_good_time(enemy) or _ready_time > PATIENCE):
			best = enemy
			best_distance = distance
	return best


func can_start() -> bool:
	return cooldown_left <= 0.0 and phase == Phase.NONE and _character.can_act() and not _character.is_invulnerable() and not _someone_else_casting()


## 對著 at 出招（沒有就朝面向）。回傳有沒有真的出招。
func start(at: SlimeCharacter = null) -> bool:
	if not can_start():
		return false
	var wait: Vector2 = data["wait"]
	cooldown_left = randf_range(wait.x, wait.y) * _wait_scale()
	casts += 1
	_start_frame = Engine.get_process_frames()
	target = at
	direction = _character.facing
	_ready_time = 0.0
	_dealt.clear()
	_touched.clear()
	_character.slash.interrupt()
	_character.velocity = Vector3.ZERO
	_character.state = SlimeCharacter.State.SKILL
	_enter(Phase.WARN, data["warn"])
	GameEvents.move_started.emit(_character)
	_begin()
	return true


## 頭目換招的那一下：原地停 seconds 秒，停完照平常繼續打（冷卻最多剩 next_wait 秒）。不算一次出招，冷卻不重算。
## 現在不能動、或別人正在出招，就回傳 false，下一幀再叫。
func roar(seconds: float, next_wait: float) -> bool:
	if phase != Phase.NONE or not _character.can_act() or _character.is_invulnerable() or _someone_else_casting():
		return false
	roaring = true
	cooldown_left = minf(cooldown_left, next_wait)
	casts += 1
	_start_frame = Engine.get_process_frames()
	target = null
	direction = _character.facing
	_character.slash.interrupt()
	_character.velocity = Vector3.ZERO
	_character.state = SlimeCharacter.State.SKILL
	_enter(Phase.WARN, seconds)
	GameEvents.move_started.emit(_character)
	return true


# ---------- 角色每幀呼叫 ----------

func tick(delta: float) -> void:
	cooldown_left = maxf(cooldown_left - delta, 0.0)
	_ready_time = _ready_time + delta if cooldown_left <= 0.0 and phase == Phase.NONE else 0.0


func update_cast(delta: float) -> void:
	# 出招那一幀的 delta 是出招之前過的時間，算進去的話警示會短一幀（卡頓時短更多）。
	if Engine.get_process_frames() == _start_frame:
		return
	if _character.controls_locked and not is_airborne():
		finish()
		return
	phase_time += delta
	if roaring:
		_character.velocity = Vector3.ZERO
		if phase_time >= phase_length:
			finish()
		return
	match phase:
		Phase.WARN:
			_update_warn(delta)
		Phase.ACTIVE:
			_update_active(delta)
		Phase.REST:
			_character.velocity = Vector3.ZERO
	if phase != Phase.NONE and phase_time >= phase_length:
		_next_phase()


## 被打斷、死掉：收乾淨。角色接下來是什麼狀態由呼叫的人決定。
func interrupt() -> void:
	if phase == Phase.NONE:
		return
	_clean()


## 正常收招。
func finish() -> void:
	_clean()
	_character.state = SlimeCharacter.State.FREE


## 復活：冷卻重算。
func reset() -> void:
	_clean()
	cooldown_left = FIRST_WAIT
	_ready_time = 0.0


func _clean() -> void:
	var was_casting := phase != Phase.NONE
	phase = Phase.NONE
	phase_time = 0.0
	area = null
	target = null
	dizzy = false
	roaring = false
	_character.visual_height = 0.0 if is_airborne() else _character.visual_height
	_dealt.clear()
	_touched.clear()
	if was_casting:
		GameEvents.move_ended.emit(_character)


# ---------- 每一招自己寫 ----------

func _begin() -> void:
	pass


func _update_warn(_delta: float) -> void:
	pass


func _on_active() -> void:
	pass


func _update_active(_delta: float) -> void:
	pass


func _good_time(_enemy: SlimeCharacter) -> bool:
	return true


func _wait_scale() -> float:
	return 1.0


func _next_phase() -> void:
	match phase:
		Phase.WARN:
			_on_active()
		Phase.ACTIVE:
			rest(data["rest"])
		Phase.REST:
			finish()


# ---------- 共用 ----------

func _enter(next: Phase, seconds: float) -> void:
	phase = next
	phase_time = 0.0
	phase_length = seconds


func rest(seconds: float, is_dizzy := false) -> void:
	area = null
	dizzy = is_dizzy
	_character.velocity = Vector3.ZERO
	_enter(Phase.REST, seconds)


## 對準目標；最後 LOCK_TIME 秒就不再動。
func _track_target() -> void:
	if time_left() < LOCK_TIME or target == null or not target.is_alive():
		return
	var there := target.global_position
	if target.state == SlimeCharacter.State.FREE:
		there += target.velocity * LEAD_TIME
	var offset := there - _character.global_position
	offset.y = 0.0
	if offset.length() > 0.05:
		direction = offset.normalized()
	_character.facing = direction


## 他往旁邊跑得多快：直線招式要等人在直線上。
func _sideways_speed(enemy: SlimeCharacter) -> float:
	var away := enemy.global_position - _character.global_position
	away.y = 0.0
	return enemy.velocity.slide(away.normalized()).length() if away.length() > 0.05 else 0.0


## 這一招打得到的人。
func others() -> Array[SlimeCharacter]:
	var list: Array[SlimeCharacter] = []
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if other != _character and (hits_allies() or _character.is_foe(other)) and other.is_alive() and not other.is_invulnerable():
			list.append(other)
	return list


## 最近的對手（打得到的）；沒有就是 null。
func _nearest_foe() -> SlimeCharacter:
	var best: SlimeCharacter = null
	for other in others():
		if _character.is_foe(other) and (best == null or _character.flat_distance_to(other.global_position) < _character.flat_distance_to(best.global_position)):
			best = other
	return best


## 打得到的邊緣多算一點，跟跳斬同一個數；體型大的人範圍跟著大。
func reach_of(victim: SlimeCharacter) -> float:
	return _cfg.slash_hit_leniency + victim.extra_radius()


## 打一個人。push 是推幾公尺（0 只扣血）。回傳有沒有打中（被擋下、這次已經打掉太多血都不算）。
func _strike(victim: SlimeCharacter, damage: int, push_direction: Vector3, push := 0.0) -> bool:
	var room := floori(victim.health.max_hp * MAX_SHARE) - _dealt.get(victim, 0) as int
	if room <= 0:
		return false
	damage = mini(damage, room)
	if not DamageSystem.move_attack(_character, victim, damage, push_direction, push, hits_allies()):
		return false
	_dealt[victim] = _dealt.get(victim, 0) as int + damage
	victim.hit_stop.apply(_cfg.hitstop_hit)
	GameEvents.move_hit.emit(_character, victim, damage, not victim.is_alive())
	return true


func _someone_else_casting() -> bool:
	for node in get_tree().get_nodes_in_group(GROUP):
		if node != self and (node as SignatureMove).is_threatening():
			return true
	return false
