class_name AIController
extends Node
## 簡單 AI：找最近的敵人 → 靠近 → 進射程就瞄準出手 → 冷卻時保持距離繞圈 → 偶爾閃落點圈。
## 只透過 move_input 與 JumpSlash 的 begin_aim / update_aim / release 操作角色，
## 所以血量、傷害、冷卻跟玩家完全同一套規則。

## 冷卻中想跟目標保持的距離，占最遠射程的比例。
const KEEP_DISTANCE_RATIO := 1.05
## 閃避時多跑出圈外幾公尺。
const DODGE_MARGIN := 0.8
const WANDER_REACH_DISTANCE := 1.0

var _character: SlimeCharacter
var _cfg: GameConfig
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


func _process(delta: float) -> void:
	_character.move_input = Vector2.ZERO
	if not _character.can_act():
		return

	_update_target(delta)
	_update_strafe(delta)

	var dodge_move := _dodge_direction(delta)
	if _target == null:
		_character.slash.cancel_aim()
		_set_move(dodge_move if dodge_move != Vector3.ZERO else _wander_direction())
		return

	var to_target := _target.global_position - _character.global_position
	to_target.y = 0.0
	var distance := to_target.length()
	var toward := to_target / maxf(distance, 0.001)
	var sideways := Vector3(-toward.z, 0.0, toward.x) * _strafe_sign
	var move := Vector3.ZERO

	if _character.slash.is_ready():
		move = _update_attack(delta, distance, toward, sideways)
	else:
		_character.slash.cancel_aim()
		# 冷卻中：太近就退開，其餘時間繞著目標走。
		var keep_distance := _cfg.slash_max_range * KEEP_DISTANCE_RATIO
		move = sideways
		if distance < keep_distance:
			move = (sideways * 0.6 - toward).normalized()

	if dodge_move != Vector3.ZERO:
		move = dodge_move
	_set_move(move)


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
	var target_lost := _target == null or not _target.is_alive()
	if not target_lost and _retarget_left > 0.0:
		return
	_retarget_left = _cfg.ai_retarget_interval
	_target = null
	var nearest := INF
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if other == _character or not other.is_alive():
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
	var danger_radius := _cfg.slash_radius + _cfg.slash_hit_leniency + DODGE_MARGIN
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if other == _character or not other.slash.is_casting():
			continue
		if _character.flat_distance_to(other.slash.cast_target) < danger_radius:
			return other
	return null


func _wander_direction() -> Vector3:
	if _character.flat_distance_to(_wander_point) < WANDER_REACH_DISTANCE:
		_pick_wander_point()
	var offset := _wander_point - _character.global_position
	offset.y = 0.0
	return offset.normalized()


func _pick_wander_point() -> void:
	var reach := _cfg.arena_half_size * 0.7
	_wander_point = Vector3(randf_range(-reach, reach), 0.0, randf_range(-reach, reach))


func _set_move(direction: Vector3) -> void:
	_character.move_input = Vector2(direction.x, direction.z).limit_length(1.0)
