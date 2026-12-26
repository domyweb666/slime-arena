extends "res://scripts/elite/moves/charge_move.gd"
## 頭目瘋牛的衝撞。平常跟聯賽的瘋牛一樣；發狂之後（go_mad）先吼一聲，接著連衝三次：每次重新瞄準、都先亮紅區，
## 前兩次撞牆不會暈，最後一次一路衝到牆，暈很久。縮圈後牆在圈外，就衝到圈邊為止，一樣暈。

const ROAR_TIME := 1.1
const RUSHES := 3
## 第一次、後面幾次衝之前亮多久紅區。
const MAD_WARN := 0.8
const NEXT_WARN := 0.7
const MAD_DIZZY := 2.5
## 前兩次衝多遠；最後一次衝到牆（這個數字比場地長就好）。
const RUSH_LENGTH := 10.0
const LAST_LENGTH := 40.0
const LENGTH_STEP := 0.5
const SHORTEST := 0.3
## 離要待的圈多遠還算安全：衝到牆的時候放寬（貼牆的點會被往內拉一點），沒到牆就要真的在圈裡，不然暈的時候一直被圈燒。
const WALL_SLACK := 0.6
const ZONE_SLACK := 0.1

signal roared

var mad := false
## 這一輪第幾次衝（0 開始）。
var rush := 0

var _roaring := false


func is_roaring() -> bool:
	return _roaring


## 發狂：吼完直接接第一輪連衝。現在不能動就回傳 false，下一幀再叫。
func go_mad() -> bool:
	if mad or phase != Phase.NONE or not _character.can_act():
		return false
	mad = true
	_roaring = true
	cooldown_left = 0.0
	# 借一般出招的開頭（別人正在出招就先等）。
	if not start(_nearest()):
		mad = false
		_roaring = false
		return false
	area = null
	_enter(Phase.WARN, ROAR_TIME)
	roared.emit()
	return true


func opening(enemies: Array[SlimeCharacter]) -> SlimeCharacter:
	if not mad:
		return super(enemies)
	# 會重新瞄準，不用等人站到直線上；自己站在圈外就先走回去。
	return _nearest() if _is_safe(_character.global_position, WALL_SLACK) else null


func _begin() -> void:
	rush = 0
	if not _roaring:
		super()


func _update_warn(delta: float) -> void:
	if not _roaring:
		super(delta)
		return
	if target != null and target.is_alive():
		var toward := target.global_position - _character.global_position
		toward.y = 0.0
		if toward.length() > 0.05:
			direction = toward.normalized()
			_character.facing = direction


func _next_phase() -> void:
	if _roaring:
		_roaring = false
		_warn_again(MAD_WARN)
		return
	super()


func _aim() -> void:
	super()
	if mad:
		area.length = _rush_length()


func _on_active() -> void:
	super()
	if mad:
		phase_length = area.length / float(data["speed"]) + (0.1 if _ends_at_wall() else 0.0)


## 撞到牆、衝完了都走這裡：還有下一次就轉身再來。
func rest(seconds: float, is_dizzy := false) -> void:
	if not mad:
		super(seconds, is_dizzy)
		return
	if rush < RUSHES - 1:
		rush += 1
		_warn_again(NEXT_WARN)
		if target != null:
			return
	super(MAD_DIZZY, true)


func _clean() -> void:
	super()
	_roaring = false


func _warn_again(seconds: float) -> void:
	# 換一次：動作、電腦閃不閃都重新算。
	casts += 1
	_touched.clear()
	target = _nearest()
	_character.velocity = Vector3.ZERO
	front = 0.0
	_enter(Phase.WARN, seconds)
	_aim()


## 這一次衝幾公尺：到牆為止，不衝出安全區。
func _rush_length() -> float:
	var from := _character.global_position
	var wall := _distance_to_wall(from)
	var most := minf(LAST_LENGTH if rush == RUSHES - 1 else RUSH_LENGTH, wall)
	if _is_safe(from + direction * most, WALL_SLACK if most >= wall else ZONE_SLACK):
		return most
	var length := most
	while length > SHORTEST and not _is_safe(from + direction * length, ZONE_SLACK):
		length -= LENGTH_STEP
	return maxf(length, minf(SHORTEST, most))


func _ends_at_wall() -> bool:
	return area.length >= _distance_to_wall(area.origin) - 0.05


func _is_safe(point: Vector3, slack: float) -> bool:
	return not keep_safe.is_valid() or (keep_safe.call(point) as Vector3).distance_to(point) < slack


## 最近的對手（小兵撞得到，但不會瞄他們）。
func _nearest() -> SlimeCharacter:
	var best: SlimeCharacter = null
	for other in others():
		if _character.is_foe(other) and (best == null or _character.flat_distance_to(other.global_position) < _character.flat_distance_to(best.global_position)):
			best = other
	return best
