extends LaneMove
## 漁夫：往前撒網，網住第一個碰到的人：一小段時間不能跳斬、跑得慢一點。撒完要收網，站著不能動。


func _hit(victim: SlimeCharacter) -> bool:
	if _strike(victim, data["damage"], direction) and victim.is_alive():
		victim.catch_in_net(data["hold"], data["slow"])
	rest(data["rest"])
	return true
