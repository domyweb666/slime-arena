class_name PlayerSkill
extends Node
## 玩家的招式（商店買、招式鈕放）：一次只帶一招。招式表只寫在這裡，商店照這張表列名字與說明。

const SKILLS: Array[Dictionary] = [
	{"id": "whirl", "name": "旋風斬", "desc": "轉一圈，把身邊的人全部打飛"},
	{"id": "spear", "name": "擲矛", "desc": "朝前面丟出一支矛，打得很遠"},
	{"id": "shield", "name": "盾擋", "desc": "舉盾擋住前面的攻擊，再把人撞開"},
]


## 找不到就是空的。
static func entry(id: String) -> Dictionary:
	for skill in SKILLS:
		if skill["id"] == id:
			return skill
	return {}


## 幫 character 裝上這一招（換掉原本那招）；id 是空字串就是不帶招式。
static func equip(_character: SlimeCharacter, id: String) -> void:
	assert(id == "" or not entry(id).is_empty(), "沒有這個招式：%s" % id)
