class_name CareerMatch
extends Node
## 試玩版的一場：數自己拿到幾個頭盔，分出勝負的那一刻記進進度。只聽 MatchManager，不改任何規則。
## 打到一半離開，這個節點跟著場景一起不見，拿到的就不算。

## 多拿了 gained 個。from 是被打倒的那個人；贏了的獎勵是 null。
signal loot_gained(gained: int, from: SlimeCharacter)

var progress: CareerProgress
## 這一場打的是第幾關（記完進度之後 progress.stage 會往前，所以另外留著）。
var stage := 0
## 打倒人拿到幾個、贏了多拿幾個。
var takedown_loot := 0
var win_loot := 0
## 拿太少時補幾個（CareerData.LOOT_LEAST）。
var extra_loot := 0
var recorded := false

var _player: SlimeCharacter


func setup(match_manager: MatchManager, player: SlimeCharacter, career: CareerProgress) -> void:
	progress = career
	stage = career.stage
	_player = player
	match_manager.death_resolved.connect(_on_death_resolved)
	# 勝負一定就記，不等決勝特寫播完：這時關掉遊戲也算數。
	match_manager.decisive_kill.connect(func(_victim, _killer, winner: SlimeCharacter) -> void: _record(winner))
	match_manager.match_ended.connect(_record)


func loot() -> int:
	return takedown_loot + win_loot + extra_loot


func _on_death_resolved(victim: SlimeCharacter, killer: SlimeCharacter, _eliminated: bool) -> void:
	if killer != _player or victim == _player:
		return
	var gained := CareerData.loot_for(victim)
	takedown_loot += gained
	loot_gained.emit(gained, victim)


func _record(winner: SlimeCharacter) -> void:
	if recorded:
		return
	recorded = true
	if winner == _player:
		win_loot = CareerData.LOOT_WIN
		loot_gained.emit(win_loot, null)
	extra_loot = maxi(CareerData.LOOT_LEAST - loot(), 0)
	if extra_loot > 0:
		loot_gained.emit(extra_loot, null)
	progress.record_match(loot(), winner == _player)
