extends "res://scripts/elite/moves/net_move.gd"
## 小兵網手的網。跟舊聯賽漁夫的網一樣（紅條、往前飛、網住第一個碰到的人），
## 差在網對誰都有效：他自己那一隊的人擋在前面，網到的就是那個人。


func hits_allies() -> bool:
	return true
