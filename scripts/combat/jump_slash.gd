class_name JumpSlash
extends Node
## 跳斬：瞄準 → 蓄勢 → 滯空飛行 → 落地攻擊 → 硬直。
## 玩家與 AI 都只呼叫 begin_aim / update_aim / release，後面流程完全一樣。

## 落點離自己這麼近就不轉向（原地跳）。
const FACE_MIN_DISTANCE := 0.2
## 下墜曲線的次方，越大砸得越猛。
const FALL_POWER := 2.4

var cooldown_left := 0.0
var is_aiming := false
## 瞄準中的落點（已經限制在射程與場地內）。
var aim_target := Vector3.ZERO
## 放開後鎖定的落點。
var cast_target := Vector3.ZERO

var _character: SlimeCharacter
var _cfg: GameConfig
var _cast_start := Vector3.ZERO
var _cast_time := 0.0
var _air_time := 0.0
var _jump_height := 0.0


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "JumpSlash 必須掛在 SlimeCharacter 底下")
	_cfg = Cfg.data


func is_ready() -> bool:
	return cooldown_left <= 0.0


func tick_cooldown(delta: float) -> void:
	cooldown_left = maxf(cooldown_left - delta, 0.0)


## 已經放開、還沒落地（蓄勢或滯空中）。
func is_casting() -> bool:
	return _character.state in [SlimeCharacter.State.WINDUP, SlimeCharacter.State.AIRBORNE]


## 從放開到落地的進度 0～1（落點圈用）。
func cast_progress() -> float:
	var total := _cfg.slash_windup_time + _air_time
	if total <= 0.0:
		return 1.0
	var elapsed := _cast_time
	if _character.state == SlimeCharacter.State.AIRBORNE:
		elapsed += _cfg.slash_windup_time
	return clampf(elapsed / total, 0.0, 1.0)


## 滯空進度 0～1（翻滾動畫用）。
func air_progress() -> float:
	if _air_time <= 0.0:
		return 1.0
	return clampf(_cast_time / _air_time, 0.0, 1.0)


## 從 origin 跳到 distance 公尺外，蓄勢加滯空總共幾秒（AI 預判用）。
func lead_time_for(distance: float) -> float:
	return _cfg.slash_windup_time + _air_time_for(distance)


func begin_aim() -> void:
	if not _character.can_act():
		return
	is_aiming = true
	aim_target = _character.global_position


func update_aim(world_point: Vector3) -> void:
	if not is_aiming:
		return
	aim_target = clamp_target(world_point)


func cancel_aim() -> void:
	is_aiming = false


## 放開：冷卻好了就施放，回傳是否真的跳出去。
func release() -> bool:
	if not is_aiming:
		return false
	is_aiming = false
	if not _character.can_slash():
		GameEvents.slash_denied.emit(_character)
		return false
	_start_cast(aim_target)
	return true


## 被打斷（受擊、眩暈）。
func interrupt() -> void:
	is_aiming = false


## 復活時恢復基礎跳斬。
func reset() -> void:
	is_aiming = false
	cooldown_left = 0.0


## 把落點限制在最遠射程與場地範圍內。
func clamp_target(world_point: Vector3) -> Vector3:
	var origin := _character.global_position
	var offset := world_point - origin
	offset.y = 0.0
	offset = offset.limit_length(_cfg.slash_max_range)
	var limit := _cfg.arena_half_size - _cfg.body_radius
	return Vector3(
		clampf(origin.x + offset.x, -limit, limit),
		0.0,
		clampf(origin.z + offset.z, -limit, limit),
	)


## 蓄勢、飛行、硬直三段的推進，由角色每幀呼叫。
func update_cast(delta: float) -> void:
	_cast_time += delta
	match _character.state:
		SlimeCharacter.State.WINDUP:
			if _cast_time >= _cfg.slash_windup_time:
				_cast_time -= _cfg.slash_windup_time
				_character.state = SlimeCharacter.State.AIRBORNE
				_character.visual.on_takeoff()
				GameEvents.slash_jumped.emit(_character)
		SlimeCharacter.State.AIRBORNE:
			var ratio := air_progress()
			_character.global_position = _cast_start.lerp(cast_target, ratio)
			_character.visual_height = _jump_height * _height_curve(ratio)
			if ratio >= 1.0:
				_land()
		SlimeCharacter.State.RECOVERY:
			if _cast_time >= _cfg.slash_recovery_time:
				_character.state = SlimeCharacter.State.FREE


func _start_cast(target: Vector3) -> void:
	cast_target = clamp_target(target)
	_cast_start = _character.global_position
	var offset := cast_target - _cast_start
	var distance := offset.length()
	_air_time = _air_time_for(distance)
	_jump_height = _cfg.slash_jump_height_base + distance * _cfg.slash_jump_height_per_unit
	_cast_time = 0.0
	cooldown_left = _cfg.slash_cooldown
	_character.velocity = Vector3.ZERO
	if distance > FACE_MIN_DISTANCE:
		_character.facing = offset / distance
	_character.state = SlimeCharacter.State.WINDUP
	GameEvents.slash_started.emit(_character, cast_target)


func _land() -> void:
	_character.global_position = cast_target
	_character.visual_height = 0.0
	_character.state = SlimeCharacter.State.RECOVERY
	_cast_time = 0.0
	_character.visual.on_land(1.0)
	var result := DamageSystem.circle_attack(
		_character, cast_target, _cfg.slash_radius, _cfg.slash_damage
	)
	GameEvents.slash_landed.emit(_character, cast_target, result.victims, result.kills)


func _air_time_for(distance: float) -> float:
	return _cfg.slash_air_time_base + distance * _cfg.slash_air_time_per_unit


## 高度曲線 0→1→0：前段減速上升（有滯空感），後段加速砸下。
func _height_curve(ratio: float) -> float:
	var rise := _cfg.slash_rise_ratio
	if ratio < rise:
		var up := ratio / rise
		return 1.0 - (1.0 - up) * (1.0 - up)
	var down := (ratio - rise) / (1.0 - rise)
	return 1.0 - pow(down, FALL_POWER)
