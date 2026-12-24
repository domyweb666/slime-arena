extends LaneMove
## 裂地：大劍砸地，裂縫往前衝，掃到的人都挨打、暈一下。劍卡在地上拔不出來就是破綻。


func is_armored() -> bool:
	return is_threatening()


func _hit(victim: SlimeCharacter) -> bool:
	if _strike(victim, data["damage"], direction) and victim.is_alive():
		victim.daze(data["hold"])
	return false
