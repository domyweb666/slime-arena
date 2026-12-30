extends LaneMove
## 瘋牛：對準人直直衝過去，路上的人都撞飛，停不下來。撞到牆會暈，沒撞牆也要煞車。

## 衝的時候卡在木箱前：一幀走不到該走的幾成。
const BLOCKED_RATIO := 0.3
const WALL_GAP := 0.08


func is_armored() -> bool:
	return is_threatening()


## 衝起來連自己的小兵也撞。
func hits_allies() -> bool:
	return true


func opening(enemies: Array[SlimeCharacter]) -> SlimeCharacter:
	var found := super(enemies)
	if found == null or not keep_safe.is_valid():
		return found
	# 不往安全區外面衝。
	var toward := found.global_position - _character.global_position
	var end := _character.global_position + toward.normalized() * float(data["length"])
	end = ArenaBounds.clamp_point(end, _character.solid_radius())
	return found if (keep_safe.call(end) as Vector3).distance_to(end) < 0.6 else null


func _update_active(delta: float) -> void:
	var before := _character.global_position
	_character.velocity = direction * float(data["speed"])
	_character.move_and_slide()
	_character.keep_in_arena()
	front = _along(_character)
	for victim in others():
		if victim in _touched or victim.visual_height > _cfg.low_hit_height:
			continue
		if _character.flat_distance_to(victim.global_position) > _character.solid_radius() + _cfg.body_radius + reach_of(victim) * 0.5:
			continue
		_touched.append(victim)
		var aside := victim.global_position - _character.global_position
		aside.y = 0.0
		_strike(victim, data["damage"], (direction + aside.normalized() * 0.6).normalized(), data["push"])
		# 撞到護盾也停不下來，但是撞他的那個人可能把我打倒了。
		if phase != Phase.ACTIVE:
			return
	var at_wall := (
		not ArenaBounds.contains(_character.global_position, _character.solid_radius() + WALL_GAP)
		and direction.dot(ArenaBounds.inward(_character.global_position)) < 0.0
	)
	var stuck := _character.flat_distance_to(before) < float(data["speed"]) * delta * BLOCKED_RATIO
	if at_wall or stuck:
		GameEvents.wall_bounced.emit(_character)
		rest(data["wall_rest"], true)


func _on_active() -> void:
	super()
	Sfx.play(&"bull_charge", -2.0)
	# 衝到牆邊那一下要由撞牆收尾，時間多給一點。
	phase_length += 0.1 if area.length < float(data["length"]) else 0.0
