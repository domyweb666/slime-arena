class_name HealthComponent
extends Node
## 血量。只管數字，不管誰打的、打完要怎樣。

var max_hp := 100
var hp := 100


func setup(max_value: int) -> void:
	assert(max_value > 0, "血量上限必須大於 0")
	max_hp = max_value
	hp = max_value


## 扣血，回傳是否歸零。
func take_damage(amount: int) -> bool:
	assert(amount >= 0, "傷害不可以是負數")
	hp = maxi(hp - amount, 0)
	return hp == 0


func reset() -> void:
	hp = max_hp


func ratio() -> float:
	return float(hp) / float(max_hp)
