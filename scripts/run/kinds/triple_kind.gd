extends "res://scripts/run/kinds/leader_kind.gd"
## 三連跳（第 7 站帶隊的人）：連跳三次，每次落點先亮紅圈才跳，第三次落地停 1.2 秒。血是同場新兵的 1.5 倍。
## 他是第 8 站冠軍的前一課：冠軍跳得快（後兩圈 0.35 秒）、跳完還有震波；他跳得慢、跳完就停。

## 第一個紅圈 0.7 秒（聯賽 0.5，頭目最少 0.6）；後兩圈各 0.5 秒再加飛過來的時間（聯賽與冠軍是 0.35）。
const CHANGES := {"warn": 0.7, "next_warn": 0.5}


func _changes() -> Dictionary:
	return CHANGES
