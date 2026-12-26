class_name StatusLimits
extends Node
## 身上的限制：被網住（不能跳斬、跑得慢）、手上沒武器（不能跳斬）、正被拉過去、被招式震暈。
## 同一種限制結束後 GUARD_TIME 秒內不會再吃到，也不會一直往後延。角色每幀呼叫 tick，定格時跟著停。

enum Kind { NETTED, UNARMED, PULLED, DAZED }

const GUARD_TIME := 1.0

## 被網住時跑速剩幾成。
var slow := 1.0

var _left: Dictionary[Kind, float] = {}
var _guard: Dictionary[Kind, float] = {}


func has(kind: Kind) -> bool:
	return time_left(kind) > 0.0


func time_left(kind: Kind) -> float:
	return _left.get(kind, 0.0)


## 吃不吃得到：正在受同一種限制、或剛解除，都吃不到。
func accepts(kind: Kind) -> bool:
	return not has(kind) and _guard.get(kind, 0.0) <= 0.0


## 加上一個限制，回傳有沒有吃到。
func add(kind: Kind, seconds: float) -> bool:
	assert(seconds > 0.0, "限制的秒數要大於 0：%.2f" % seconds)
	if not accepts(kind):
		return false
	_left[kind] = seconds
	return true


func tick(delta: float) -> void:
	for kind in _guard.keys():
		_guard[kind] = maxf(_guard[kind] - delta, 0.0)
	for kind in _left.keys():
		_left[kind] -= delta
		if _left[kind] <= 0.0:
			_left.erase(kind)
			_guard[kind] = GUARD_TIME


func speed_scale() -> float:
	return slow if has(Kind.NETTED) else 1.0


## 換上新的一段（自己手上的武器又丟出去）。
func clear_kind(kind: Kind) -> void:
	_left.erase(kind)
	_guard.erase(kind)


## 死掉、復活：全部拿掉。
func clear() -> void:
	_left.clear()
	_guard.clear()
