extends "res://scripts/elite/moves/champion_move.gd"
## 頭目冠軍的招。平常跟聯賽的冠軍一樣（三連跳接一圈震波）；換招之後（mad）震波連放兩圈，
## 第二圈放之前再預告一次（wave_gap 秒）。

var mad := false
## 這一輪已經放完幾圈震波。
var waves_done := 0


func is_armored() -> bool:
	return roaring or super()


func wave_reaches_in(point: Vector3) -> float:
	return INF if roaring else super(point)


func _begin() -> void:
	waves_done = 0
	super()


func _next_phase() -> void:
	if mad and waves_done == 0 and phase == Phase.ACTIVE and wave >= 0.0:
		# 第一圈放完：同一個地方再預告一次，接第二圈。動作、電腦跳不跳都重新算。
		waves_done = 1
		wave = -1.0
		casts += 1
		_touched.clear()
		_enter(Phase.WARN, data["wave_gap"])
		return
	super()
