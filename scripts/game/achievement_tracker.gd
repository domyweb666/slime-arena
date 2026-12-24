class_name AchievementTracker
extends Node
## 一場分出勝負的那一刻：把自己這一場加進累積、看拿到哪些成就、馬上存檔。
## 不等結算畫面，結算還沒跳出來就離開也算數。打到一半離開不算一場，連贏也不會斷。
## 只看自己（player）那一份統計，電腦做的事不算。

## 這一場剛拿到的（Achievements.LIST 的那幾行），結算畫面用。
var fresh: Array[Dictionary] = []
var progress: AchievementProgress

var _match: MatchManager
var _stats: AchievementStats
var _player: SlimeCharacter


func setup(match_manager: MatchManager, stats: AchievementStats, player: SlimeCharacter) -> void:
	_match = match_manager
	_stats = stats
	_player = player


func _ready() -> void:
	assert(_match != null and _stats != null and _player != null, "AchievementTracker 要先呼叫 setup() 再加進場景")
	progress = AchievementProgress.load_saved()
	_match.match_ended.connect(_on_match_ended)


func _on_match_ended(_winner: SlimeCharacter) -> void:
	var run := _stats.run_of(_player)
	progress.add_run(run)
	fresh = Achievements.check(progress, run)
	progress.save()
