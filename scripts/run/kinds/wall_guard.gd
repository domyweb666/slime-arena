extends "res://scripts/elite/moves/guard_move.gd"
## 頭目鐵牆的盾。平常跟聯賽的鐵牆一樣（舉盾、正面彈開跳斬、最後往前撞）；
## 換招之後（mad）盾擊從面前的扇形變成一整圈，跳起來或跑出圈就躲得過。換招停著的那一下不算舉盾，正面也砸得到。

var mad := false


func blocks_from(point: Vector3, attacker: SlimeCharacter = null) -> bool:
	return not roaring and super(point, attacker)


func _update_warn(delta: float) -> void:
	super(delta)
	if mad and area != null and area.kind == MoveArea.Kind.FAN:
		area = MoveArea.circle(_character.global_position, data["radius"])
