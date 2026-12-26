extends LaneMove
## 獵人：丟長矛，射中第一個人就拉到面前。丟出去的矛插在地上，他要自己走過去拔；
## 拔回來之前不能跳斬、也不能再丟，只能跑：這就是打他的時機。

## 拉到離自己多遠、花幾秒。
const PULL_GAP := 1.6
const PULL_TIME := 0.35
## 走到離矛這麼近才拔得到。
const PICK_DISTANCE := 1.0

## 長矛插在哪（撿回來之前）。
var landed_at := Vector3.ZERO

## 已經拔了幾秒。
var _pick_time := 0.0
var _spear: Node3D


func _ready() -> void:
	super()
	_spear = SpearShot.make_model(_character)
	_spear.visible = false
	add_child(_spear)


func can_start() -> bool:
	return super() and not is_unarmed()


## 矛還插在地上，手上是空的。
func is_unarmed() -> bool:
	return _character.limits.has(StatusLimits.Kind.UNARMED)


func errand() -> Vector3:
	return landed_at if is_unarmed() else Vector3.INF


func tick(delta: float) -> void:
	super(delta)
	if is_unarmed():
		var here := _character.state == SlimeCharacter.State.FREE and _character.flat_distance_to(landed_at) <= PICK_DISTANCE
		_pick_time = _pick_time + delta if here else 0.0
		if _pick_time >= float(data["pick"]):
			_character.limits.clear_kind(StatusLimits.Kind.UNARMED)
	_spear.visible = is_unarmed() or phase == Phase.ACTIVE
	if is_unarmed():
		SpearShot.place_model(_spear, landed_at, direction, true)
	elif phase == Phase.ACTIVE:
		SpearShot.place_model(_spear, area.origin + area.direction * front, area.direction, false)


func _hit(victim: SlimeCharacter) -> bool:
	if _strike(victim, data["damage"], direction) and victim.is_alive():
		victim.pull_to(_character.global_position + direction * PULL_GAP, PULL_TIME, _character)
	rest(data["rest"])
	return true


## 插在圈外的話，算插在圈裡最近的地方。太久撿不到（被柱子、箱子擋住）就自己拿備用的。
func rest(seconds: float, is_dizzy := false) -> void:
	landed_at = area.origin + area.direction * front
	if keep_safe.is_valid():
		landed_at = keep_safe.call(landed_at)
	_pick_time = 0.0
	_character.limits.clear_kind(StatusLimits.Kind.UNARMED)
	_character.limits.add(StatusLimits.Kind.UNARMED, data["unarmed"])
	super(seconds, is_dizzy)


## 手上沒武器的那段都算破綻。
func is_exposed() -> bool:
	return super() or is_unarmed()
