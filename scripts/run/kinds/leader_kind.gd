extends EnemyKind
## 硬仗帶隊的人（陀螺、裂地、三連跳）共同的部分。招式就是舊聯賽那一招，換成自己的一份參數：
## 聯賽的同一個人還是原本的數字；紅色警示最少亮 MIN_RED 秒（頭目也是這個數，帶隊的不能比頭目難躲）。
## 血量、體型、名字照舊聯賽（GameManager 看這一站的 elites 給的）；他不是頭目，血剩一半不換招、小兵也不打折。
## 每個人自己寫：_changes（跟聯賽不一樣的參數）、_move_script（要換一支招式才寫）。

const MIN_RED := 0.6

var move: SignatureMove


func begin() -> void:
	var old := character.signature
	assert(old != null, "帶隊的人要排在這一站的 elites 裡：%s" % id)
	var move_id := old.id
	var data: Dictionary = EliteData.entry(move_id)["move"].duplicate()
	data.merge(_changes(), true)
	if _move_script() != null:
		data["script"] = _move_script()
	assert(float(data["warn"]) >= MIN_RED, "帶隊的人紅色警示不可以比 %.1f 秒短：%s" % [MIN_RED, id])
	character.remove_child(old)
	old.free()
	move = SignatureMove.create(move_id, data)
	character.signature = move
	character.add_child(move)


# ---------- 每個人自己寫 ----------

## 跟聯賽不一樣的參數（其他照 EliteData）。
func _changes() -> Dictionary:
	return {}


## 要換一支招式才寫；null 是用聯賽那一支。
func _move_script() -> GDScript:
	return null
