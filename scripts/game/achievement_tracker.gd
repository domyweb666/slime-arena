class_name AchievementTracker
extends Node
## 一場分出勝負的那一刻：把自己這一場加進累積、看拿到哪些成就、馬上存檔。
## 不等結算畫面，結算還沒跳出來就離開也算數。打到一半離開不算一場，連贏也不會斷。
## 只看自己（player）那一份統計，電腦做的事不算。
## 「打進羅馬」每一站打完都會走到這裡（一站算一場）：走到第三大關、打贏第三大關的頭目、打倒過幾個頭目，從這一趟的進度拿（RunMatch 先記好勝負）。

## 這一場剛拿到的（Achievements.LIST 的那幾行），結算畫面用。
var fresh: Array[Dictionary] = []
var progress: AchievementProgress

var _match: MatchManager
var _stats: AchievementStats
var _player: SlimeCharacter
## 這一場是「打進羅馬」才有；其他玩法是 null。
var _run_match: RunMatch


## run_match 要比這支先接上 match_ended（GameManager 先建它），輪到這裡時這一場的勝負已經寫回進度了。
func setup(match_manager: MatchManager, stats: AchievementStats, player: SlimeCharacter, run_match: RunMatch = null) -> void:
	_match = match_manager
	_stats = stats
	_player = player
	_run_match = run_match


func _ready() -> void:
	assert(_match != null and _stats != null and _player != null, "AchievementTracker 要先呼叫 setup() 再加進場景")
	progress = AchievementProgress.load_saved()
	_match.match_ended.connect(_on_match_ended)


func _on_match_ended(_winner: SlimeCharacter) -> void:
	var run := _stats.run_of(_player)
	run.merge(_road_numbers(run["won"]))
	progress.add_run(run)
	fresh = Achievements.check(progress, run)
	progress.save()


## 「打進羅馬」那三個成就要的數字（Achievements.check 的說明）；其他玩法都是沒有。
func _road_numbers(won: bool) -> Dictionary:
	if _run_match == null:
		return {"reached_rome": false, "freed": false, "bosses": 0}
	assert(_run_match.recorded, "這一場的勝負還沒寫回進度，成就會看到上一站的數字")
	var road := _run_match.run
	var last_station := RunData.order_of(_run_match.station) == RunData.STEPS
	# 前面幾大關都走完就是站在最後一大關了；在最後一大關倒下，走過的站數還是夠。
	var before_last := RunData.STEPS_PER_ACT * (RunData.ACTS - 1)
	return {"reached_rome": road.path.size() >= before_last, "freed": won and last_station, "bosses": road.beaten_count()}
