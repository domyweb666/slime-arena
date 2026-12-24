class_name MeleeAttack
extends Node
## 普攻：三段連擊，每一下打身前的扇形，第三下把人推開一小段。
## 玩家與 AI 都只呼叫 request_attack()，按住就每幀呼叫；打不打得到、傷害、連擊都在這裡，兩邊完全一樣。
## 揮劍時角色還是 FREE（可以慢慢走），所以隨時能接跳斬；一離開 FREE（起跳、被擊飛、暈、死）這一下就作廢。

## 三段動作的長度與打到人的時間（秒），照 assets/gladiator/README.md 的 attack_1、attack_2、attack_3。
const CLIP_LENGTHS: Array[float] = [0.5, 0.5, 0.667]
const HIT_TIMES: Array[float] = [0.2, 0.2, 0.267]
const STEPS := 3
## stats.attack_interval 是第一下的長度，另外兩下照同樣的倍率。
const BASE_LENGTH := 0.5
## 這一下揮出去之後，目標跑到幾倍距離外就不再跟著轉。
const TRACK_RANGE_SCALE := 1.35

## 這一下（或上一下）是連擊的第幾下，0～2。
var step := 0
## 這一下朝哪個方向揮。
var direction := Vector3.BACK
## 看不看得到對方（fighter -> bool），控制器給；沒給就都看得到。自動面向不可以洩漏躲在草裡的人。
var can_see := Callable()

var _character: SlimeCharacter
var _cfg: GameConfig
var _swinging := false
var _time := 0.0
var _has_hit := false
var _striking := false
var _target: SlimeCharacter
## 揮完之後還剩幾秒可以接下一段。
var _combo_left := 0.0
var _buffer_left := 0.0


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "MeleeAttack 必須掛在 SlimeCharacter 底下")
	_cfg = Cfg.data


## 出手。能揮就當場揮；正在揮就先記住，這一下揮完接著揮。回傳有沒有當場揮出去。
func request_attack() -> bool:
	if not can_attack():
		return false
	if _swinging:
		_buffer_left = _cfg.attack_input_buffer
		return false
	_start_swing()
	return true


## 可以普攻的狀態：能自由行動，而且不是復活無敵（跟跳斬同一條規則）。跳斬蓄勢、滯空、落地硬直都不行。
func can_attack() -> bool:
	return _character.can_act() and not _character.is_invulnerable() and not _character.limits.has(StatusLimits.Kind.UNARMED)


## 正在揮。
func is_attacking() -> bool:
	return _swinging and _character.state == SlimeCharacter.State.FREE


## 正在結算傷害（特效分得出這一下是普攻還是跳斬）。
func is_striking() -> bool:
	return _striking


## 動作的播放倍率。
func speed_scale() -> float:
	return BASE_LENGTH / _character.stats.attack_interval


## 這一下總共幾秒。
func swing_length() -> float:
	return CLIP_LENGTHS[step] / speed_scale()


## 這一下已經揮了幾秒。
func swing_time() -> float:
	return _time


## 每幀由角色呼叫（定格時不會被呼叫）。
func tick(delta: float) -> void:
	if not can_attack():
		interrupt()
		return
	_buffer_left = maxf(_buffer_left - delta, 0.0)
	if not _swinging:
		_combo_left = maxf(_combo_left - delta, 0.0)
		return
	_time += delta
	if not _has_hit:
		_track_target()
		if _time >= HIT_TIMES[step] / speed_scale():
			_has_hit = true
			_strike()
			# 撞到護盾會被彈開，這一下到此為止。
			if not can_attack():
				interrupt()
				return
	if _time >= swing_length():
		_swinging = false
		_combo_left = _cfg.attack_combo_window
		if _buffer_left > 0.0:
			_start_swing()


## 作廢：這一下不再打人，連擊從頭來。
func interrupt() -> void:
	_swinging = false
	_buffer_left = 0.0
	_combo_left = 0.0
	_target = null


func _start_swing() -> void:
	step = (step + 1) % STEPS if _combo_left > 0.0 else 0
	_combo_left = 0.0
	_buffer_left = 0.0
	_swinging = true
	_time = 0.0
	_has_hit = false
	_target = _nearest_target()
	if _target == null:
		var move := _character.move_input
		direction = Vector3(move.x, 0.0, move.y).normalized() if move.length() > 0.1 else _character.facing
	_track_target()
	GameEvents.melee_swung.emit(_character, step)


## 打到之前跟著目標轉；他跑遠、躲起來或死了就照最後的方向揮完。
func _track_target() -> void:
	if _target == null:
		return
	if not _is_target(_target, _character.stats.attack_range * TRACK_RANGE_SCALE):
		_target = null
		return
	var offset := _target.global_position - _character.global_position
	offset.y = 0.0
	if offset.length() > 0.05:
		direction = offset.normalized()


func _nearest_target() -> SlimeCharacter:
	var nearest: SlimeCharacter = null
	var best := _character.stats.attack_range
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if not _is_target(other, best):
			continue
		best = _character.flat_distance_to(other.global_position)
		nearest = other
	return nearest


func _is_target(other: SlimeCharacter, reach: float) -> bool:
	if other == _character or not other.is_alive() or other.is_invulnerable():
		return false
	if _character.flat_distance_to(other.global_position) > reach + other.extra_radius():
		return false
	return not can_see.is_valid() or can_see.call(other)


func _strike() -> void:
	var push := _character.stats.attack_push_distance if step == STEPS - 1 else 0.0
	_striking = true
	var result := DamageSystem.cone_attack(_character, direction, push)
	_striking = false
	if result.victims.is_empty():
		return
	_character.slash.shorten_cooldown(_character.stats.attack_slash_refund)
	GameEvents.melee_landed.emit(_character, result.victims, result.kills)
