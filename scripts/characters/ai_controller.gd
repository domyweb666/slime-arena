class_name AIController
extends Node
## 簡單 AI：找最近的敵人 → 靠近 → 進射程就瞄準出手 → 冷卻時保持距離繞圈 → 偶爾閃落點圈。
## 另外會：快出安全區就往圓心走、冷卻中順路撿附近的技能書與問號箱、不打復活無敵中的人、
## 看不到躲在草叢裡的人（跟玩家一樣，同一叢草裡才看得到）、身上有道具就照簡單規則用掉。
## 只透過 move_input 與 JumpSlash 的 begin_aim / update_aim / release 操作角色，
## 所以血量、傷害、冷卻跟玩家完全同一套規則。

## 冷卻中想跟目標保持的距離，占最遠射程的比例。
const KEEP_DISTANCE_RATIO := 1.05
## 閃避時多跑出圈外幾公尺。
const DODGE_MARGIN := 0.8
const WANDER_REACH_DISTANCE := 1.0
## 離安全區邊緣不到這麼遠（或已經在圈外）就往圓心走。
const ZONE_RETURN_MARGIN := 1.0
## 這個距離內有自己沒有的技能書（或身上沒道具時的問號箱），冷卻中就走過去撿。
const BOOK_SEEK_DISTANCE := 8.0
## 用道具的規則（都只看看得到、打得到的敵人）：
## 果凍護盾：有人的落點圈罩到我、有人正瞄著我，或敵人近到這個距離以內。
const SHIELD_NEAR_DISTANCE := 3.0
## 有人瞄準的落點離我這麼近（加上他的攻擊圈半徑）就算瞄著我。
const AIMED_AT_MARGIN := 1.0
## 彈簧：跳斬冷卻還剩超過這個比例，而且目標在「最遠射程 × 這個比例」內才用（用完馬上能再砍）。
const SPRING_COOLDOWN_RATIO := 0.5
const SPRING_RANGE_RATIO := 1.3
## 黏液地雷：有敵人在這個距離內、正朝我跑過來（朝我的速度超過移動速度的這個比例）＝被追。
const MINE_CHASE_DISTANCE := 4.5
const MINE_CHASE_SPEED_RATIO := 0.4
## 震地：震地半徑 × 這個比例以內有敵人才用（太邊緣的推不太動）。
const QUAKE_RANGE_RATIO := 0.8

var _character: SlimeCharacter
var _cfg: GameConfig
var _zone: SafeZone
var _stealth: StealthSystem
var _target: SlimeCharacter
var _retarget_left := 0.0
var _aim_left := 0.0
var _aim_error := Vector3.ZERO
var _strafe_sign := 1.0
var _strafe_left := 0.0
var _wander_point := Vector3.ZERO
## 目前正在應對的威脅（別人的跳斬），以及決定要不要閃。
var _threat: SlimeCharacter
var _will_dodge := false
var _dodge_delay := 0.0


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "AIController 必須掛在 SlimeCharacter 底下")
	_cfg = Cfg.data
	process_priority = -10
	_strafe_sign = 1.0 if randf() < 0.5 else -1.0
	_retarget_left = randf() * _cfg.ai_retarget_interval
	_pick_wander_point()


## 由 GameManager 把安全區與草叢隱身的規則交進來。
func setup(safe_zone: SafeZone, stealth: StealthSystem) -> void:
	_zone = safe_zone
	_stealth = stealth


func _process(delta: float) -> void:
	assert(_zone != null and _stealth != null, "AIController 要先呼叫 setup()")
	_character.move_input = Vector2.ZERO
	if not _character.can_act():
		return

	_update_target(delta)
	_update_strafe(delta)
	_use_item_if_useful()

	var dodge_move := _dodge_direction(delta)
	var zone_move := _zone_return_direction()
	if _target == null:
		_character.slash.cancel_aim()
		var idle_move := _pickup_direction()
		if idle_move == Vector3.ZERO:
			idle_move = _wander_direction()
		_set_move(_by_priority(idle_move, zone_move, dodge_move))
		return

	var to_target := _target.global_position - _character.global_position
	to_target.y = 0.0
	var distance := to_target.length()
	var toward := to_target / maxf(distance, 0.001)
	var sideways := Vector3(-toward.z, 0.0, toward.x) * _strafe_sign
	var move := Vector3.ZERO

	if _character.can_slash():
		move = _update_attack(delta, distance, toward, sideways)
	else:
		_character.slash.cancel_aim()
		# 冷卻中（或復活無敵還放不出來）：太近就退開，其餘時間繞著目標走。
		var keep_distance := _cfg.slash_max_range * KEEP_DISTANCE_RATIO
		move = sideways
		if distance < keep_distance:
			move = (sideways * 0.6 - toward).normalized()
		# 附近有還沒拿過的技能書（或身上沒道具時的問號箱）就先去撿。
		var pickup_move := _pickup_direction()
		if pickup_move != Vector3.ZERO:
			move = pickup_move

	_set_move(_by_priority(move, zone_move, dodge_move))


## 移動的優先順序：閃落點圈 > 回安全區 > 其他（追擊、繞圈、撿書、閒晃）。
func _by_priority(normal_move: Vector3, zone_move: Vector3, dodge_move: Vector3) -> Vector3:
	if dodge_move != Vector3.ZERO:
		return dodge_move
	if zone_move != Vector3.ZERO:
		return zone_move
	return normal_move


## 冷卻好了：不在射程就衝過去；在射程內就瞄準一小段時間後出手。回傳這一幀要往哪走。
func _update_attack(delta: float, distance: float, toward: Vector3, sideways: Vector3) -> Vector3:
	var slash := _character.slash
	var attack_range := _cfg.slash_max_range * _cfg.ai_attack_range_ratio
	if not slash.is_aiming:
		if distance > attack_range:
			return toward
		slash.begin_aim()
		_aim_left = randf_range(_cfg.ai_aim_time_min, _cfg.ai_aim_time_max)
		_aim_error = Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf() * _cfg.ai_aim_error

	slash.update_aim(_predicted_position(distance) + _aim_error)
	_aim_left -= delta
	if _aim_left <= 0.0:
		slash.release()
	return (toward * 0.5 + sideways * 0.5).normalized()


## 預判：目標現在的位置＋他的速度 × 我跳過去要花的時間 × 預判程度。
func _predicted_position(distance: float) -> Vector3:
	var lead_time := _character.slash.lead_time_for(distance)
	var target_velocity := _target.velocity if _target.state == SlimeCharacter.State.FREE else Vector3.ZERO
	return _target.global_position + target_velocity * lead_time * _cfg.ai_lead_factor


func _update_target(delta: float) -> void:
	_retarget_left -= delta
	# 目標死了、進了無敵（打不到），或躲進草叢看不到了，就放掉重挑。
	var target_lost := (
		_target == null or not _target.is_alive() or _target.is_invulnerable()
		or not _stealth.can_see(_character, _target)
	)
	if not target_lost and _retarget_left > 0.0:
		return
	_retarget_left = _cfg.ai_retarget_interval
	_target = null
	var nearest := INF
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		# 復活無敵中的人打不到，不當目標。
		if other == _character or not other.is_alive() or other.is_invulnerable():
			continue
		# 躲在草叢裡看不到的人也不當目標。
		if not _stealth.can_see(_character, other):
			continue
		var distance := _character.flat_distance_to(other.global_position)
		if distance < nearest:
			nearest = distance
			_target = other


func _update_strafe(delta: float) -> void:
	_strafe_left -= delta
	if _strafe_left <= 0.0:
		_strafe_left = randf_range(1.2, 3.0)
		_strafe_sign = -_strafe_sign


## 有人的落點圈罩到我：擲一次骰子決定閃不閃，反應時間過後往圈外跑。不閃就回傳零向量。
func _dodge_direction(delta: float) -> Vector3:
	var threat := _find_threat()
	if threat == null:
		_threat = null
		return Vector3.ZERO
	if threat != _threat:
		_threat = threat
		_will_dodge = randf() < _cfg.ai_dodge_chance
		_dodge_delay = _cfg.ai_dodge_reaction
	if not _will_dodge:
		return Vector3.ZERO
	_dodge_delay -= delta
	if _dodge_delay > 0.0:
		return Vector3.ZERO
	var away := _character.global_position - threat.slash.cast_target
	away.y = 0.0
	if away.length() < 0.05:
		away = Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
	return away.normalized()


func _find_threat() -> SlimeCharacter:
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if other == _character or not other.slash.is_casting():
			continue
		# 對方吃了「變大」，這一下的攻擊圈比較大，要閃遠一點。
		var danger_radius := other.slash.cast_radius() + _cfg.slash_hit_leniency + DODGE_MARGIN
		if _character.flat_distance_to(other.slash.cast_target) < danger_radius:
			return other
	return null


## 快出安全區（或已經在圈外）：回傳往圓心的方向。還在安全範圍內就回傳零向量。
func _zone_return_direction() -> Vector3:
	var from_center := _character.global_position - _zone.global_position
	from_center.y = 0.0
	var distance := from_center.length()
	if distance < 0.001 or distance <= _zone.radius - ZONE_RETURN_MARGIN:
		return Vector3.ZERO
	return -from_center / distance


## 最近一個「在附近、在安全區內、撿得起來」的東西的方向：自己還沒有的技能書，
## 或身上沒道具時的問號箱。沒有就回傳零向量。
func _pickup_direction() -> Vector3:
	var candidates: Array[Node3D] = []
	for node in get_tree().get_nodes_in_group(BookPickup.GROUP):
		var pickup := node as BookPickup
		if not _character.inventory.has_book(pickup.book_type):
			candidates.append(pickup)
	if not _character.items.has_item():
		for node in get_tree().get_nodes_in_group(ItemBox.GROUP):
			candidates.append(node as ItemBox)
	var nearest := BOOK_SEEK_DISTANCE
	var direction := Vector3.ZERO
	for pickup in candidates:
		if not _zone.is_inside(pickup.global_position):
			continue
		var offset := pickup.global_position - _character.global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance > 0.001 and distance < nearest:
			nearest = distance
			direction = offset / distance
	return direction


## 身上有道具就看情況用掉。跟玩家一樣只呼叫 items.use()。
func _use_item_if_useful() -> void:
	var items := _character.items
	if not items.has_item():
		return
	var should_use := false
	match items.held as PowerItem.Type:
		PowerItem.Type.SHIELD:
			should_use = (
				_find_threat() != null or _enemy_aiming_at_me()
				or _nearest_enemy_distance() < SHIELD_NEAR_DISTANCE
			)
		PowerItem.Type.SPRING:
			should_use = (
				_target != null
				and _character.slash.cooldown_left > _cfg.slash_cooldown * SPRING_COOLDOWN_RATIO
				and _character.flat_distance_to(_target.global_position) < _cfg.slash_max_range * SPRING_RANGE_RATIO
			)
		PowerItem.Type.MINE:
			should_use = _being_chased()
		PowerItem.Type.QUAKE:
			should_use = _nearest_enemy_distance(true) < _cfg.quake_radius * QUAKE_RANGE_RATIO
		PowerItem.Type.GROW:
			# 要出手前變大：冷卻好了、目標在出手距離內。
			should_use = (
				_target != null and _character.can_slash()
				and _character.flat_distance_to(_target.global_position) <= _cfg.slash_max_range * _cfg.ai_attack_range_ratio
			)
	if should_use:
		items.use()


## 打得到的敵人：活著、不在復活無敵、看得到（草叢）。
func _is_valid_enemy(other: SlimeCharacter) -> bool:
	if other == _character or not other.is_alive() or other.is_invulnerable():
		return false
	return _stealth.can_see(_character, other)


## 最近一個打得到的敵人有多遠（沒有就是 INF）。grounded_only：只算站在地上的（震地推得到的）。
func _nearest_enemy_distance(grounded_only := false) -> float:
	var nearest := INF
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if not _is_valid_enemy(other):
			continue
		if grounded_only and not other.is_grounded():
			continue
		nearest = minf(nearest, _character.flat_distance_to(other.global_position))
	return nearest


## 有敵人正在瞄準我（他放得出來，落點離我夠近）。
func _enemy_aiming_at_me() -> bool:
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if not _is_valid_enemy(other) or not other.slash.is_aiming or not other.can_slash():
			continue
		var reach := other.slash_radius() + AIMED_AT_MARGIN
		if _character.flat_distance_to(other.slash.aim_target) < reach:
			return true
	return false


## 被追：附近有敵人正朝我跑過來。
func _being_chased() -> bool:
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if not _is_valid_enemy(other) or other.state != SlimeCharacter.State.FREE:
			continue
		var offset := _character.global_position - other.global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance < 0.001 or distance > MINE_CHASE_DISTANCE:
			continue
		var closing_speed := other.velocity.dot(offset / distance)
		if closing_speed > _cfg.move_speed * MINE_CHASE_SPEED_RATIO:
			return true
	return false


func _wander_direction() -> Vector3:
	var reached := _character.flat_distance_to(_wander_point) < WANDER_REACH_DISTANCE
	# 閒晃的目的地被縮圈吃掉了也要重挑。
	if reached or not _zone.is_inside(_wander_point):
		_pick_wander_point()
	var offset := _wander_point - _character.global_position
	offset.y = 0.0
	return offset.normalized()


func _pick_wander_point() -> void:
	# 拿到安全區之後，閒晃的目的地只挑圈內的。
	if _zone != null:
		_wander_point = _zone.random_point_inside(ZONE_RETURN_MARGIN + 1.0)
		return
	var reach := _cfg.arena_half_size * 0.7
	_wander_point = Vector3(randf_range(-reach, reach), 0.0, randf_range(-reach, reach))


func _set_move(direction: Vector3) -> void:
	_character.move_input = Vector2(direction.x, direction.z).limit_length(1.0)
