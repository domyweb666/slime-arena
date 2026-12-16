class_name HitStop
extends Node
## 命中停頓（局部版）：只凍住掛著它的那一隻角色，不動 Engine.time_scale。
## 之後做多人連線時，伺服器的時間不會被它暫停，它只是畫面上的效果。

var time_left := 0.0


func apply(duration: float) -> void:
	if duration <= 0.0:
		return
	time_left = maxf(time_left, duration)


func is_active() -> bool:
	return time_left > 0.0


## 每幀呼叫一次（傳真實時間）。回傳 true 代表這一幀要凍住。
func tick(real_delta: float) -> bool:
	if time_left <= 0.0:
		return false
	time_left -= real_delta
	return true
