class_name RunMatch
extends Node
## 「打進羅馬」的一場：數玩家打倒人拿到幾個頭盔，分出勝負的那一刻把輸贏、剩幾滴血寫回 RunProgress。
## 只聽 MatchManager，不改任何規則。打到一半從暫停選單回主畫面是放棄（give_up，照倒下記）；App 被整個關掉也算放棄，下次開遊戲 RunProgress 讀檔時記。

## 多拿了 gained 個。from 是被打倒的那個人；贏了站上多給的是 null。
signal loot_gained(gained: int, from: SlimeCharacter)
## 這一場的勝負已經寫回進度了（run.state 已經是下一步：選牌、選強化、結算）。成就、頭目站的慶祝接這個。
signal finished(victory: bool)

var run: RunProgress
## 這一場是哪一站（RunData.STATIONS 的一筆）。
var station: Dictionary
var loot := 0
var recorded := false

var _player: SlimeCharacter
## 突然死亡把血改成一擊就倒之前剩幾滴；沒進突然死亡是 -1。帶到下一場的是這個數字。
var _hp_before_sudden := -1


func setup(match_manager: MatchManager, player: SlimeCharacter, progress: RunProgress) -> void:
	run = progress
	station = RunData.station(progress.station)
	_player = player
	soften_foes(station, player)
	match_manager.death_resolved.connect(_on_death_resolved)
	match_manager.sudden_death_started.connect(func(_fighters) -> void: _hp_before_sudden = _player.health.hp)
	# 勝負一定就記，不等決勝特寫播完：這時關掉遊戲也算數。
	match_manager.decisive_kill.connect(func(_victim, _killer, winner: SlimeCharacter) -> void: _record(winner))
	match_manager.match_ended.connect(_record)


## 這一站對手的跳斬打幾折（RunData.foe_damage_of：站上的 foe_damage，沒寫照那一大關的）：場上除了 player 以外每個人的跳斬只有那麼多成痛。開打前做一次（對手都進場、各自的種類都套好之後）。
## 模擬沒有 RunMatch，Sim 自己呼叫這一支。圍攻那一站的折扣另外在 Hazard 的 siege 裡（連招式一起折）。
## 自己的跳斬本來就打折的對手（EnemyKind.slash_scale：網手、炸彈兵、瘋牛；矛兵的一般跳斬在 lancer_kind.gd）：
## 自己的折扣跟這一站的折扣取比較低的那一個，不相乘。頭目小兵的折扣、圍攻的折扣是另外量過的，還是照乘。
static func soften_foes(entry: Dictionary, player: SlimeCharacter) -> void:
	var scale := RunData.foe_damage_of(entry)
	if is_equal_approx(scale, 1.0):
		return
	for node in player.get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var foe := node as SlimeCharacter
		if foe == player:
			continue
		var own := 1.0
		if foe.kind != null:
			foe.kind.station_scale = scale
			own = foe.kind.slash_scale
		# 先還原成沒打自己那一折的數字，再打兩個折扣裡比較低的那一個。
		foe.stats.slash_damage = roundi(roundi(foe.stats.slash_damage / own) * minf(own, scale))


## 打到一半放棄這一趟：照倒下記，這一趟結束，打倒人的頭盔留著。勝負已經記了就不動。
func give_up() -> void:
	_record(null)


func _on_death_resolved(victim: SlimeCharacter, killer: SlimeCharacter, _eliminated: bool) -> void:
	if killer != _player or victim == _player:
		return
	var gained := RunData.loot_for(victim)
	loot += gained
	loot_gained.emit(gained, victim)


func _record(winner: SlimeCharacter) -> void:
	if recorded:
		return
	recorded = true
	var victory := winner == _player
	if victory and station["helmets"] > 0:
		loot_gained.emit(station["helmets"], null)
	run.finish_fight(victory, maxi(_player.health.hp, _hp_before_sudden), loot, _player.takedowns)
	finished.emit(victory)
