extends TripleMove
## 不敗冠軍：三連跳之後放一圈往外擴的震波，跳起來就過得去。血剩一半後更常出招，警示一樣長。

## 震波掃到時離地這麼高就過得去；那一圈有多厚。
const JUMP_CLEAR := 0.45
const WAVE_THICK := 0.35

## 震波現在多大（公尺）；沒有就是負的。
var wave := -1.0


func _begin() -> void:
	wave = -1.0
	super()


func _wait_scale() -> float:
	return data["hurt_wait"] if _character.health.ratio() <= 0.5 else 1.0


func _after_jumps() -> void:
	_touched.clear()
	area = MoveArea.circle(_character.global_position, data["wave_radius"])
	_enter(Phase.WARN, data["wave_warn"])


func _on_active() -> void:
	if jump < int(data["jumps"]):
		super()
		return
	wave = 0.0
	_enter(Phase.ACTIVE, float(data["wave_radius"]) / float(data["wave_speed"]))


func _update_active(delta: float) -> void:
	if wave < 0.0:
		super(delta)
		return
	var before := wave
	wave = float(data["wave_radius"]) * progress()
	for victim in others():
		var distance := area.origin.distance_to(Vector3(victim.global_position.x, area.origin.y, victim.global_position.z))
		if victim in _touched or distance < before - WAVE_THICK - victim.extra_radius() or distance > wave + WAVE_THICK + victim.extra_radius():
			continue
		if victim.visual_height > JUMP_CLEAR:
			continue
		_touched.append(victim)
		var away := victim.global_position - area.origin
		away.y = 0.0
		_strike(victim, data["wave_damage"], away.normalized() if away.length() > 0.05 else direction, 3.0)


func _next_phase() -> void:
	if phase == Phase.ACTIVE and wave >= 0.0:
		wave = -1.0
		rest(data["rest"])
		return
	super()


func wave_reaches_in(point: Vector3) -> float:
	if jump < int(data["jumps"]) or not is_threatening():
		return INF
	var distance := Vector2(point.x - area.origin.x, point.z - area.origin.z).length()
	if distance > float(data["wave_radius"]) + 0.6:
		return INF
	if phase == Phase.WARN:
		return time_left() + distance / float(data["wave_speed"])
	return (distance - wave) / float(data["wave_speed"]) if distance > wave else INF


func _clean() -> void:
	super()
	wave = -1.0
