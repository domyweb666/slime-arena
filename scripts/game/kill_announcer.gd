class_name KillAnnouncer
extends Node
## 連殺音效：連殺越多，音效越振奮（2026-12-23 多米：「人聲太蠢了，你幫我用音效代替就好，就是越多連殺音效聽起來越振奮」）。
## 五個音檔由 tools/audio/make_streak_stings.py 合成。
## 只聽 MatchManager.death_resolved、只播音效，不改任何遊戲規則，也不畫任何東西。
## 連殺怎麼算：同一隻角色在上一殺之後 streak_sound_window 秒內再殺一隻就往上數，超過就從「擊殺」重算；
## 自己死掉也重算。五殺以上都播「五殺」。這跟必殺球的「三連斬」（連跳三下）、
## ImpactFeedback 的擊殺音效升半音（只算玩家、kill_streak_window）都是另外的事，各算各的。
## 場上任何一隻殺人都播；電腦的擊殺小聲一點。新的蓋掉舊的（同一個播放器，不疊音）；
## 同一幀好幾殺（一刀砍兩隻）只播最後數到的那一個。對戰結束後 MatchManager 不再發 death_resolved，所以也不再播
## （決勝那一殺是對戰中的最後一殺，會播）。

## 播出的那一刻發出。level 是 1～5（擊殺～五殺）。
signal announced(level: int, killer: SlimeCharacter)

## 第 1～5 階照順序排；開場就載入，第一次播才不會卡。
const STREAMS: Array[AudioStream] = [
	preload("res://assets/audio/streak/streak_1.ogg"),
	preload("res://assets/audio/streak/streak_2.ogg"),
	preload("res://assets/audio/streak/streak_3.ogg"),
	preload("res://assets/audio/streak/streak_4.ogg"),
	preload("res://assets/audio/streak/streak_5.ogg"),
]

var _cfg: GameConfig
var _match: MatchManager
var _player: AudioStreamPlayer
## 這個播報器自己的鐘（秒）。暫停時不走，慢動作時跟著變慢。
var _clock := 0.0
## 角色 → 目前連殺幾隻。
var _streak: Dictionary = {}
## 角色 → 上一殺是 _clock 的幾秒。
var _last_kill_at: Dictionary = {}
## 這一幀要播的那一階（0 = 沒有）與是誰殺的；幀尾才真的播，同一幀後數到的蓋掉先數到的。
var _pending_level := 0
var _pending_killer: SlimeCharacter


func setup(match_manager: MatchManager) -> void:
	_match = match_manager


func _ready() -> void:
	assert(_match != null, "KillAnnouncer 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data
	assert(_cfg.streak_sound_window > 0.0, "streak_sound_window 要大於 0")
	_player = AudioStreamPlayer.new()
	_player.name = "StreakSound"
	_player.bus = Sfx.SFX_BUS
	add_child(_player)
	_match.death_resolved.connect(_on_death_resolved)


func _process(delta: float) -> void:
	_clock += delta


## 這隻角色現在連殺幾隻（超過時間沒再殺就是 0）。
func streak_of(character: SlimeCharacter) -> int:
	if not _streak.has(character):
		return 0
	if _clock - float(_last_kill_at[character]) > _cfg.streak_sound_window:
		return 0
	return int(_streak[character])


func _on_death_resolved(victim: SlimeCharacter, killer: SlimeCharacter, _eliminated: bool) -> void:
	if not is_instance_valid(victim):
		push_error("KillAnnouncer 收到無效的 victim")
		return
	# 自己死掉，連殺重算。
	_streak.erase(victim)
	_last_kill_at.erase(victim)
	# 沒有擊殺者（自己走出圈、被炸死）不算誰的擊殺，不播。
	if killer == null:
		return
	if not is_instance_valid(killer):
		push_error("KillAnnouncer 收到無效的 killer")
		return
	if killer == victim:
		return
	var count := streak_of(killer) + 1
	_streak[killer] = count
	_last_kill_at[killer] = _clock
	if _pending_level == 0:
		_play_pending.call_deferred()
	_pending_level = mini(count, STREAMS.size())
	_pending_killer = killer


func _play_pending() -> void:
	var level := _pending_level
	var killer := _pending_killer
	_pending_level = 0
	_pending_killer = null
	# 這一支是延後到幀尾才跑的：那一殺剛好是最後一殺、同一幀整場被收掉（換場、重打、測試開下一場）的話，
	# 播放器已經不在場景樹裡，硬播會報「Playback can only happen when a node is inside the scene tree」。場都收了就不播。
	if not is_inside_tree() or not _player.is_inside_tree():
		return
	if level < 1 or level > STREAMS.size():
		push_error("KillAnnouncer 要播的階數超出範圍：%d" % level)
		return
	if not is_instance_valid(killer):
		return
	var volume := _cfg.streak_sound_volume_db
	if not killer.is_local_player:
		volume += _cfg.streak_sound_ai_db
	_player.stream = STREAMS[level - 1]
	_player.volume_db = volume
	_player.play()
	announced.emit(level, killer)
