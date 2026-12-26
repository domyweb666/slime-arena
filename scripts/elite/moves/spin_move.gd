extends TripleMove
## 陀螺：先亮紅圈跳過來砸，落地後帶著旋風轉一陣子、慢慢往人那邊移，碰到的人每隔一下挨一次。轉完自己頭暈。
## 紅圈跟旋風一樣大：看到圈就先跑開，或等他轉的時候跳過去。

var _next_hit := 0.0


func _aim() -> void:
	super()
	area.radius = data["radius"]


## 落地之後開始轉。剛落地那一下已經打過人，隔一下才開始算。
func _after_jumps() -> void:
	_next_hit = data["every"]
	area = MoveArea.circle(_character.global_position, data["radius"])
	_enter(Phase.ACTIVE, data["time"])


## 正在轉（不是在跳）。
func is_spinning() -> bool:
	return phase == Phase.ACTIVE and not is_airborne()


func _update_active(delta: float) -> void:
	if is_airborne():
		super(delta)
		return
	_character.velocity = _wanted_move() * float(data["speed"])
	_character.move_and_slide()
	_character.keep_in_arena()
	area.origin = _character.global_position
	if phase_time < _next_hit:
		return
	_next_hit += data["every"]
	for victim in others():
		if victim.visual_height > _cfg.low_hit_height or not area.contains(victim.global_position, reach_of(victim)):
			continue
		var away := victim.global_position - _character.global_position
		away.y = 0.0
		_strike(victim, data["spin_damage"], away.normalized())
		if phase != Phase.ACTIVE:
			return


func _next_phase() -> void:
	if is_spinning():
		rest(data["rest"], true)
		return
	super()


## 自己操作的人照搖桿走，電腦往最近的人靠。
func _wanted_move() -> Vector3:
	if _character.is_local_player:
		return Vector3(_character.move_input.x, 0.0, _character.move_input.y).limit_length(1.0)
	var nearest: SlimeCharacter = null
	for other in others():
		if nearest == null or _character.flat_distance_to(other.global_position) < _character.flat_distance_to(nearest.global_position):
			nearest = other
	if nearest == null:
		return Vector3.ZERO
	var there := nearest.global_position
	if keep_safe.is_valid():
		there = keep_safe.call(there)
	var offset := there - _character.global_position
	offset.y = 0.0
	return offset.limit_length(1.0)
