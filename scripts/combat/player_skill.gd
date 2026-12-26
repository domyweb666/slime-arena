class_name PlayerSkill
extends Node
## 玩家的招式（商店買、招式鈕放）：一次只帶一招。招式表只寫在這裡，商店照這張表列名字與說明。
## 掛在 SlimeCharacter 底下（equip），流程是 準備 → 出招 → 收招；角色在 PLAYER_SKILL 狀態時每幀呼叫 update_cast，
## 所以暫停、命中停頓時自動跟著停。被打飛、暈、倒地都從角色的 _interrupt 收乾淨。

## 準備（盾擋是舉著盾的那一段）、出招、收招。
enum Phase { NONE, WINDUP, ACTIVE, REST }

## cooldown 從出招那一刻算；windup、active、rest 是三段各幾秒，hit_at 是出招後第幾秒打到人；
## move 是出招時跑速剩幾成；push 是打飛幾公尺（還沒乘受傷倍率，跳斬是 7）。
const SKILLS: Array[Dictionary] = [
	{
		"id": "whirl", "name": "旋風斬", "desc": "轉一圈，把身邊的人全部打飛",
		"cooldown": 8.0, "damage": 30, "windup": 0.16, "active": 0.34, "hit_at": 0.1, "rest": 0.16,
		"radius": 2.7, "push": 6.0, "move": 0.5,
	},
	{
		"id": "spear", "name": "擲矛", "desc": "丟出一支矛，打中第一個碰到的人",
		"cooldown": 7.0, "damage": 35, "windup": 0.26, "active": 0.05, "hit_at": 0.0, "rest": 0.16,
		"length": 12.0, "width": 0.8, "speed": 28.0, "push": 3.5, "move": 0.35,
	},
	{
		"id": "shield", "name": "盾擋", "desc": "舉盾擋住前面的攻擊，再把人撞開",
		"cooldown": 8.0, "damage": 25, "windup": 1.0, "active": 0.14, "hit_at": 0.0, "rest": 0.16,
		"radius": 2.6, "angle": 150.0, "push": 5.0, "move": 0.4, "turn_deg": 240.0, "stagger": 0.7,
	},
]
## 旋風斬準備時先往反方向轉幾弧度。
const WIND_BACK := 0.6
## 跳斬落點離我這麼近就算砸在我頭上：看他從哪邊跳過來，不看落點在前在後。
const OVERHEAD := 1.0
## 往他跑的方向多看，最多幾秒。
const MAX_LEAD := 0.5
## 代打：矛丟這個範圍裡的人（太近用劍就好）；跳斬剩幾秒落地就舉盾。
const AUTO_SPEAR_NEAR := 3.0
const AUTO_SPEAR_FAR := 9.0
const AUTO_GUARD_LEAD := 0.45

var id := ""
var data: Dictionary = {}
var phase := Phase.NONE
var phase_time := 0.0
var phase_length := 0.0
var cooldown_left := 0.0
var direction := Vector3.BACK
## 這次舉盾擋下幾下；離上次擋下幾秒（盾面閃一下用）。
var blocked := 0
var since_block := INF

var _character: SlimeCharacter
var _cfg: GameConfig
var _buffer_left := 0.0
var _has_hit := false
## 出招時正在瞄準：照瞄準的方向，不自己找人。
var _aimed := false
## 在第幾幀出招的。
var _start_frame := -1


## 找不到就是空的。
static func entry(id: String) -> Dictionary:
	for skill in SKILLS:
		if skill["id"] == id:
			return skill
	return {}


## 幫 character 裝上這一招（換掉原本那招）；id 是空字串就是不帶招式。角色要先加進場景。
static func equip(character: SlimeCharacter, id: String) -> void:
	assert(id == "" or not entry(id).is_empty(), "沒有這個招式：%s" % id)
	assert(character.is_node_ready(), "角色要先加進場景才能裝招式")
	if character.skill != null:
		if character.skill.is_casting():
			character.skill.finish()
		character.skill.queue_free()
		character.remove_child(character.skill)
		character.skill = null
	character.visual.learn_skill(id)
	if id == "":
		return
	var skill := PlayerSkill.new()
	skill.name = "PlayerSkill"
	skill.id = id
	skill.data = entry(id)
	character.skill = skill
	character.add_child(skill)


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null and not data.is_empty(), "招式要用 PlayerSkill.equip 裝上去")
	_cfg = Cfg.data
	GameEvents.shield_blocked.connect(_on_shield_blocked)
	add_child(PlayerSkillVfx.make(self, _character))


# ---------- 給按鈕、角色、畫面問的 ----------

func is_casting() -> bool:
	return phase != Phase.NONE


## 正舉著盾。
func is_guarding() -> bool:
	return id == "shield" and phase == Phase.WINDUP


## 轉起來、撞出去的那一下挨打不會被打斷（照樣扣血）。
func is_armored() -> bool:
	return phase == Phase.ACTIVE and id != "spear"


func can_start() -> bool:
	return cooldown_left <= 0.0 and phase == Phase.NONE and _character.can_act() and not _character.is_invulnerable()


## 離「出招」那一刻過了幾秒（還在準備就是負的）。
func since_release() -> float:
	match phase:
		Phase.WINDUP:
			return phase_time - phase_length
		Phase.ACTIVE:
			return phase_time
		Phase.REST:
			return float(data["active"]) + phase_time
	return 0.0


## 旋風斬現在轉到幾弧度（從面向算起）。
func spin_angle() -> float:
	match phase:
		Phase.WINDUP:
			return -WIND_BACK * clampf(phase_time / phase_length, 0.0, 1.0)
		Phase.ACTIVE:
			return lerpf(-WIND_BACK, TAU, clampf(phase_time / phase_length, 0.0, 1.0))
	return 0.0


## 盾擋得下 attacker 從 point 打過來的這一下。
func blocks_from(point: Vector3, attacker: SlimeCharacter) -> bool:
	if not is_guarding():
		return false
	var from := point
	if attacker != null and _character.flat_distance_to(point) < OVERHEAD:
		from = attacker.slash.came_from()
	var offset := from - _character.global_position
	offset.y = 0.0
	return offset.length() < 0.05 or offset.angle_to(_character.facing) <= deg_to_rad(float(data["angle"]) * 0.5)


# ---------- 出招 ----------

## 按下招式鈕。能放就當場放；差一點點（冷卻快好、剛落地）先記住，一能放就放。回傳有沒有當場放出來。
func request() -> bool:
	if can_start():
		_start()
		return true
	if phase != Phase.NONE or not _character.is_alive() or _character.controls_locked:
		return false
	if cooldown_left <= _cfg.slash_input_buffer:
		_buffer_left = _cfg.slash_input_buffer
	else:
		GameEvents.slash_denied.emit(_character)
	return false


func _start() -> void:
	_buffer_left = 0.0
	cooldown_left = data["cooldown"]
	blocked = 0
	since_block = INF
	_has_hit = false
	_start_frame = Engine.get_process_frames()
	direction = _character.facing
	var slash := _character.slash
	var aim := slash.aim_target - _character.global_position
	aim.y = 0.0
	_aimed = slash.is_aiming and aim.length() > SlimeCharacter.AIM_FACE_MIN_DISTANCE
	if _aimed:
		direction = aim.normalized()
	slash.interrupt()
	_character.melee.interrupt()
	_character.state = SlimeCharacter.State.PLAYER_SKILL
	_enter(Phase.WINDUP, data["windup"])
	_face_target(INF)
	GameEvents.skill_started.emit(_character)


## 角色每幀呼叫（定格時不會）。
func tick(delta: float) -> void:
	cooldown_left = maxf(cooldown_left - delta, 0.0)
	since_block += delta
	# 狀態被別人直接換掉（結算上台）：收乾淨。
	if phase != Phase.NONE and _character.state != SlimeCharacter.State.PLAYER_SKILL:
		_clean()
	if _buffer_left <= 0.0:
		return
	if can_start():
		_start()
	elif not _character.slash.is_casting():
		_buffer_left -= delta


func update_cast(delta: float) -> void:
	# 出招那一幀的 delta 是出招之前過的時間，不算。
	if Engine.get_process_frames() == _start_frame:
		return
	if _character.controls_locked:
		finish()
		return
	phase_time += delta
	_walk()
	match phase:
		Phase.WINDUP:
			_face_target(delta)
			if phase_time >= phase_length:
				_enter(Phase.ACTIVE, data["active"])
				if id == "spear":
					_throw_spear()
		Phase.ACTIVE:
			if id != "spear" and not _has_hit and phase_time >= data["hit_at"]:
				_has_hit = true
				_strike()
			# 打倒最後一個人，可能當場就收掉了。
			if phase == Phase.ACTIVE and phase_time >= phase_length:
				_enter(Phase.REST, data["rest"])
		Phase.REST:
			if phase_time >= phase_length:
				finish()


## 被打斷、倒地：收乾淨。角色接下來是什麼狀態由呼叫的人決定。
func interrupt() -> void:
	_buffer_left = 0.0
	_clean()


## 正常收招。
func finish() -> void:
	_clean()
	_character.state = SlimeCharacter.State.FREE


func reset() -> void:
	interrupt()
	cooldown_left = 0.0


func _clean() -> void:
	phase = Phase.NONE
	phase_time = 0.0
	phase_length = 0.0


func _enter(next: Phase, seconds: float) -> void:
	phase = next
	phase_time = 0.0
	phase_length = seconds


func _walk() -> void:
	var input := _character.move_input.limit_length(1.0)
	_character.velocity = Vector3(input.x, 0.0, input.y) * _character.current_move_speed() * float(data["move"])
	_character.move_and_slide()
	_character.keep_in_arena()


## 準備時轉向要打的人：矛一直對準到出手；盾慢慢轉，繞到背後就擋不到。給 INF 就直接轉過去。
func _face_target(delta: float) -> void:
	if id == "whirl" or (_aimed and id == "spear"):
		_character.facing = direction
		return
	if _aimed and delta == INF:
		_character.facing = direction
		return
	var there := _wanted_point()
	var offset := there - _character.global_position
	offset.y = 0.0
	if there == Vector3.INF or offset.length() < 0.05:
		_character.facing = direction
		return
	var turn := direction.signed_angle_to(offset.normalized(), Vector3.UP)
	if id == "shield" and delta != INF:
		var step := deg_to_rad(float(data["turn_deg"])) * delta
		turn = clampf(turn, -step, step)
	direction = direction.rotated(Vector3.UP, turn).normalized()
	_character.facing = direction


## 要面向哪一點；沒有人就是 INF。
func _wanted_point() -> Vector3:
	if id == "spear":
		var victim := _nearest(data["length"])
		if victim == null:
			return Vector3.INF
		var flight := _character.flat_distance_to(victim.global_position) / float(data["speed"]) + maxf(-since_release(), 0.0)
		var lead := victim.velocity * minf(flight, MAX_LEAD) if victim.state == SlimeCharacter.State.FREE else Vector3.ZERO
		return victim.global_position + lead
	# 盾先對著正跳過來砸我的人，再來才是最近的人。
	var jumper := _incoming_jumper(INF)
	if jumper != null:
		return jumper.slash.came_from()
	var nearest := _nearest(float(data["radius"]) * 2.0)
	return nearest.global_position if nearest != null else Vector3.INF


## 旋風斬、盾撞：範圍裡的人各打一下。跳得比劍高的人打不到。
func _strike() -> void:
	var here := _character.global_position
	var area := MoveArea.circle(here, data["radius"])
	if id == "shield":
		area = MoveArea.fan(here, direction, data["radius"], data["angle"])
	var victims: Array[SlimeCharacter] = []
	var kills := 0
	for victim in _others():
		if victim.visual_height > _cfg.attack_reach_height or not area.contains(victim.global_position, _cfg.slash_hit_leniency + victim.extra_radius()):
			continue
		var away := victim.global_position - here
		away.y = 0.0
		away = away.normalized() if away.length() > 0.05 else direction
		if DamageSystem.move_attack(_character, victim, data["damage"], away, data["push"]):
			victims.append(victim)
			kills += int(not victim.is_alive())
	GameEvents.skill_landed.emit(_character, id, here, victims, kills)


func _throw_spear() -> void:
	_character.get_parent().add_child(SpearShot.create(_character, data, direction))


## 擋下一下：打過來的人彈開之後多暈一下，趁這時候打他。正在用成名技的菁英不會被彈開，也就不暈。
func _on_shield_blocked(defender: SlimeCharacter, attacker: SlimeCharacter) -> void:
	if defender != _character or not is_guarding():
		return
	blocked += 1
	since_block = 0.0
	if attacker.state != SlimeCharacter.State.SKILL:
		attacker.add_knockback_stun(data["stagger"])
	GameEvents.skill_blocked.emit(_character, attacker)


# ---------- 找人 ----------

func _others() -> Array[SlimeCharacter]:
	var list: Array[SlimeCharacter] = []
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if other != _character and other.is_alive() and not other.is_invulnerable():
			list.append(other)
	return list


func _nearest(reach: float) -> SlimeCharacter:
	var best: SlimeCharacter = null
	for other in _others():
		var distance := _character.flat_distance_to(other.global_position)
		if distance <= reach:
			reach = distance
			best = other
	return best


## 正跳過來、會砸到我、seconds 秒內落地的人。
func _incoming_jumper(seconds: float) -> SlimeCharacter:
	for other in _others():
		var slash := other.slash
		if other.state == SlimeCharacter.State.AIRBORNE and slash.air_time_left() <= seconds and _character.flat_distance_to(slash.cast_target) <= slash.cast_radius() + _cfg.slash_hit_leniency:
			return other
	return null


# ---------- 代打 ----------

## 現在該不該放（電腦代打玩家時用）。
func should_auto_use() -> bool:
	if not can_start():
		return false
	match id:
		"whirl":
			var near := _others().filter(func(other: SlimeCharacter) -> bool:
				return other.visual_height <= 0.0 and _character.flat_distance_to(other.global_position) < float(data["radius"]))
			return near.size() >= 2 or (near.size() == 1 and not _character.slash.is_ready())
		"spear":
			var victim := _nearest(AUTO_SPEAR_FAR)
			if victim == null or not victim.is_grounded() or _character.flat_distance_to(victim.global_position) < AUTO_SPEAR_NEAR:
				return false
			return victim.health.hp <= int(data["damage"]) or not _character.slash.is_ready()
		"shield":
			if _incoming_jumper(AUTO_GUARD_LEAD) != null:
				return true
			return _others().any(func(other: SlimeCharacter) -> bool:
				return other.melee.is_attacking() and DamageSystem.in_cone(other, other.melee.direction, _character.global_position))
	return false
