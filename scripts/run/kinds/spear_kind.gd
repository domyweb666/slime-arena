extends "res://scripts/run/kinds/boss_kind.gd"
## 獵人（頭目）：丟矛把人拉到面前，矛要自己去撿，撿回來之前不能跳斬也不能再丟。矛射得中他自己的小兵。
## 血剩一半往地上一砸，之後帶兩支矛，一次連丟兩支。

const Throw := preload("res://scripts/run/kinds/spear_throw.gd")
## 頭目版改的參數，其他照 EliteData 的獵人。他有兩個幫手，所以矛比較不痛。
const CHANGES := {"damage": 25}
## 自己的跳斬比別的頭目痛：他大半時間空著手在撿矛。
const SPEAR_SLASH := 35


func _move_script() -> GDScript:
	return Throw


func _changes() -> Dictionary:
	return CHANGES


func _on_changed() -> void:
	(move as Throw).mad = true


func _slash_damage() -> int:
	return SPEAR_SLASH
