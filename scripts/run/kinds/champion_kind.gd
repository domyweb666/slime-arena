extends "res://scripts/run/kinds/boss_kind.gd"
## 冠軍（頭目）：連跳三次，第三次落地放一圈往外擴的震波，跳起來就過得去。
## 血剩一半往地上一砸，之後更常出招（EliteData 的 hurt_wait），震波連放兩圈。

const Leap := preload("res://scripts/run/kinds/champion_leap.gd")
## 頭目版改的參數，其他照 EliteData 的冠軍。每跳 28、震波 22 是聯賽的數字（原本打七折是 20、15）；第一個紅圈最少亮 0.6 秒。
## wave_gap 是換招後兩圈震波中間預告幾秒。
## 出招隔得比聯賽久一點（10～14 秒）：三連跳加震波一輪就很長，太密會沒有空檔打他。
const CHANGES := {"damage": 28, "wave_damage": 22, "warn": 0.6, "wave_gap": 0.7, "wait": Vector2(10.0, 14.0)}
## 他的兩個新兵跳斬打 8 折：整趟連打 320 趟裡打到他 32 場贏 8 場（25%），獵人是 55%；輸的那幾場新兵扣的血跟他自己扣的一樣多（各 75 滴上下）。
const CHAMPION_HELPER_DAMAGE := 0.8


func _move_script() -> GDScript:
	return Leap


func _changes() -> Dictionary:
	return CHANGES


func _helper_damage() -> float:
	return CHAMPION_HELPER_DAMAGE


func _on_changed() -> void:
	var leap := move as Leap
	leap.mad = true
	# 停著的那一下演砸地的動作（造型看 jump 決定演起跳還是砸地）。
	leap.jump = int(leap.data["jumps"])
