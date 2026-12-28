extends "res://scripts/run/kinds/boss_kind.gd"
## 鐵牆（頭目）：舉盾慢慢逼近，正面砸他會被彈開，要砸背後或兩側；舉完往前撞。
## 血剩一半把盾往地上一砸，之後盾擊變成一整圈、盾舉得比較短（撞得更勤）。

const Guard := preload("res://scripts/run/kinds/wall_guard.gd")
## 頭目版改的參數，其他照 EliteData 的鐵牆。紅色最少亮 0.6 秒；盾舉得比聯賽勤。盾擊照聯賽的 30（原本打七折是 20，一場平均只撞到不到一次，太沒壓力）。
const CHANGES := {"damage": 30, "red": 0.6, "wait": Vector2(5.0, 7.0)}
## 他很重：被打飛、撞飛的距離只有平常的一半（不然靠撞牆的牌幾下就倒）。自己的跳斬比別的頭目痛，因為盾擊很少撞到人。
const KNOCK_TAKEN := 0.5
const WALL_SLASH := 35
## 他的三個新兵跳斬打 7 折（另外兩個頭目的小兵不打折）：整趟連打 220 趟裡打到他 14 場只贏 1 場，倒下的那幾場大多是被新兵扣掉 100 滴以上。
const WALL_HELPER_DAMAGE := 0.7
## 換招之後：盾最多舉 2 秒，舉滿 1 秒有人貼到面前就撞。
const LATE_CHANGES := {"warn": 2.0, "hold_min": 1.0}


func _move_script() -> GDScript:
	return Guard


func _changes() -> Dictionary:
	return CHANGES


func _late_changes() -> Dictionary:
	return LATE_CHANGES


func _on_changed() -> void:
	(move as Guard).mad = true


func _slash_damage() -> int:
	return WALL_SLASH


func _helper_damage() -> float:
	return WALL_HELPER_DAMAGE


func knock_taken() -> float:
	return KNOCK_TAKEN
