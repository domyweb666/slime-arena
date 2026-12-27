extends LaneMove
## 頭目獵人的矛。跟聯賽的獵人（spear_move.gd）一樣：丟矛、射中第一個人就拉到面前，矛插在地上要自己走過去拔。
## 不一樣的地方：連自己的小兵也射得中、拉得走（躲在小兵後面有用）；
## 換招之後（mad）帶兩支矛，一次連丟兩支，第二支重新瞄準、重新亮紅條。兩支都插在地上等他拔，手上有一支就能再丟。

## 拉到離自己多遠、花幾秒。
const PULL_GAP := 1.6
const PULL_TIME := 0.35
## 走到離矛這麼近才拔得到。
const PICK_DISTANCE := 1.0
## 第二支丟出去之前亮幾秒紅條。
const NEXT_WARN := 0.6
## 手上沒矛的那段時間記成這麼長的限制，拿回一支就拿掉。
const EMPTY_TIME := 3600.0

var mad := false
## 他現在要去拔的那一支插在哪（電腦往這裡走、地上的金圈畫在這裡）。
var landed_at := Vector3.ZERO
## 插在地上的每一支：at 插在哪、left 再幾秒就自己拿備用的、model 地上那支矛。
var stuck: Array[Dictionary] = []
## 這一輪丟到第幾支（0 開始）。
var throw := 0

var _pick_time := 0.0
## 飛出去的那一支。
var _flying: Node3D


func _ready() -> void:
	super()
	_flying = SpearShot.make_model(_character)
	_flying.visible = false
	add_child(_flying)


## 矛連自己的小兵也射得中。
func hits_allies() -> bool:
	return true


## 手上還有幾支。
func in_hand() -> int:
	return (2 if mad else 1) - stuck.size()


func is_unarmed() -> bool:
	return in_hand() <= 0


func can_start() -> bool:
	return super() and not is_unarmed()


func errand() -> Vector3:
	return landed_at if is_unarmed() and not stuck.is_empty() else Vector3.INF


## 手上沒武器的那段都算破綻。
func is_exposed() -> bool:
	return super() or is_unarmed()


func tick(delta: float) -> void:
	super(delta)
	if not _character.is_alive():
		_drop_all()
	for i in range(stuck.size() - 1, -1, -1):
		stuck[i]["left"] -= delta
		if stuck[i]["left"] <= 0.0:
			_take_back(i)
	var near := _nearest_stuck()
	if near < 0:
		_pick_time = 0.0
	else:
		landed_at = stuck[near]["at"]
		var here := _character.state == SlimeCharacter.State.FREE and _character.flat_distance_to(landed_at) <= PICK_DISTANCE
		_pick_time = _pick_time + delta if here else 0.0
		if _pick_time >= float(data["pick"]):
			_pick_time = 0.0
			_take_back(near)
	_sync_limit()
	_flying.visible = phase == Phase.ACTIVE
	if phase == Phase.ACTIVE:
		SpearShot.place_model(_flying, area.origin + area.direction * front, area.direction, false)


func reset() -> void:
	super()
	_drop_all()
	_sync_limit()


func _begin() -> void:
	throw = 0
	super()


func _hit(victim: SlimeCharacter) -> bool:
	if _strike(victim, data["damage"], direction) and victim.is_alive():
		victim.pull_to(_character.global_position + direction * PULL_GAP, PULL_TIME, _character)
	rest(data["rest"])
	return true


## 射中人、飛到底都走這裡：矛插在那裡（插在圈外的話，算插在圈裡最近的地方）。手上還有一支就接著丟。
func rest(seconds: float, is_dizzy := false) -> void:
	var at := area.origin + area.direction * front
	if keep_safe.is_valid():
		at = keep_safe.call(at)
	var model := SpearShot.make_model(_character)
	add_child(model)
	SpearShot.place_model(model, at, area.direction, true)
	stuck.append({"at": at, "left": float(data["unarmed"]), "model": model})
	_pick_time = 0.0
	_sync_limit()
	if not is_unarmed() and throw == 0:
		throw = 1
		_warn_again()
		if target != null:
			return
	super(seconds, is_dizzy)


## 第二支：重新瞄準最近的對手，動作、電腦閃不閃都重新算。
func _warn_again() -> void:
	casts += 1
	_touched.clear()
	target = _nearest_foe()
	_character.velocity = Vector3.ZERO
	front = 0.0
	_enter(Phase.WARN, NEXT_WARN)
	_aim()


func _nearest_foe() -> SlimeCharacter:
	var best: SlimeCharacter = null
	for other in others():
		if _character.is_foe(other) and (best == null or _character.flat_distance_to(other.global_position) < _character.flat_distance_to(best.global_position)):
			best = other
	return best


func _nearest_stuck() -> int:
	var best := -1
	for i in stuck.size():
		if best < 0 or _character.flat_distance_to(stuck[i]["at"]) < _character.flat_distance_to(stuck[best]["at"]):
			best = i
	return best


func _take_back(index: int) -> void:
	(stuck[index]["model"] as Node3D).queue_free()
	stuck.remove_at(index)


func _drop_all() -> void:
	while not stuck.is_empty():
		_take_back(0)


## 手上一支都沒有就不能跳斬（StatusLimits 的 UNARMED，造型也看它換成空手的動作）。
func _sync_limit() -> void:
	var limits := _character.limits
	if is_unarmed() == limits.has(StatusLimits.Kind.UNARMED):
		return
	limits.clear_kind(StatusLimits.Kind.UNARMED)
	if is_unarmed():
		limits.add(StatusLimits.Kind.UNARMED, EMPTY_TIME)
