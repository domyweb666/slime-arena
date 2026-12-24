class_name TripleMove
extends SignatureMove
## 三連跳：連續跳三次，每次都重新瞄準，地上先亮紅圈才跳。第三次落地停很久。
## 飛的路線跟一般跳斬一樣（JumpSlash.preview_point），落地的特效、砸木箱也走同一個事件。

## 第幾跳（0 開始）。
var jump := 0

var _from := Vector3.ZERO


## 只有第一跳的起手打得斷。
func is_armored() -> bool:
	return phase == Phase.ACTIVE or (phase == Phase.WARN and jump > 0)


func is_airborne() -> bool:
	return phase == Phase.ACTIVE and jump < int(data["jumps"])


func is_walking() -> bool:
	return not is_airborne()


func _begin() -> void:
	jump = 0
	_aim()


## 瞄準：還打得了的原目標，不然換最近的人。紅圈亮了就不再動。
func _aim() -> void:
	if target == null or not target.is_alive() or target.is_invulnerable() or _dealt.get(target, 0) as int >= floori(target.health.max_hp * MAX_SHARE):
		target = null
		for other in others():
			if target == null or _character.flat_distance_to(other.global_position) < _character.flat_distance_to(target.global_position):
				target = other
	var there := _character.global_position + _character.facing * 2.0
	if target != null:
		there = target.global_position + (target.velocity * LEAD_TIME if target.state == SlimeCharacter.State.FREE else Vector3.ZERO)
	if keep_safe.is_valid():
		there = keep_safe.call(there)
	there = _character.slash.clamp_target(there)
	area = MoveArea.circle(there, _character.stats.slash_radius)
	var offset := there - _character.global_position
	offset.y = 0.0
	if offset.length() > 0.2:
		direction = offset.normalized()
		_character.facing = direction


func _on_active() -> void:
	_from = _character.global_position
	_enter(Phase.ACTIVE, _character.slash.lead_time_for(_character.flat_distance_to(area.origin)))
	GameEvents.slash_jumped.emit(_character)


func _update_active(_delta: float) -> void:
	var at := _character.slash.preview_point(_from, area.origin, progress())
	_character.global_position = Vector3(at.x, 0.0, at.z)
	_character.visual_height = at.y


func _next_phase() -> void:
	if phase != Phase.ACTIVE:
		super()
		return
	_land()
	if phase != Phase.ACTIVE:
		return
	jump += 1
	if jump < int(data["jumps"]):
		_enter(Phase.WARN, data["next_warn"])
		_aim()
	else:
		_after_jumps()


func _after_jumps() -> void:
	rest(data["rest"])


func _land() -> void:
	_character.global_position = area.origin
	_character.visual_height = 0.0
	var victims: Array[SlimeCharacter] = []
	var kills := 0
	for victim in others():
		if not area.contains(victim.global_position, reach_of(victim)):
			continue
		var away := victim.global_position - area.origin
		away.y = 0.0
		if _strike(victim, data["damage"], away.normalized() if away.length() > 0.05 else direction, _cfg.knockback_distance):
			victims.append(victim)
			kills += int(not victim.is_alive())
	_character.slash.show_landing(area.radius)
	GameEvents.slash_landed.emit(_character, area.origin, victims, kills)
