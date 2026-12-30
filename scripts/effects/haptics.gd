class_name Haptics
extends Node
## 手機震動：只管本機玩家自己參與的事件（起跳、打中人、被打、擊殺），別人打別人不震。
## 電腦上 Input.vibrate_handheld 什麼都不做，所以桌機照常跑。玩家在設定頁關掉（Prefs.haptics）就不震。數字在 game_config「操作手感」。
## 戰鬥邏輯不知道這個檔案存在，拿掉它遊戲照樣能玩。

## 自動試玩用：最近一次要求的震動（毫秒、強度），以及總共震過幾次。
var last_ms := 0
var last_amplitude := 0.0
var count := 0

var _cfg: GameConfig


func _ready() -> void:
	_cfg = Cfg.data
	GameEvents.slash_started.connect(_on_slash_started)
	GameEvents.character_hit.connect(_on_character_hit)
	GameEvents.zone_burned.connect(_on_zone_burned)
	GameEvents.character_died.connect(_on_character_died)
	GameEvents.skill_blocked.connect(_on_skill_blocked)


func _on_slash_started(character: SlimeCharacter, _target: Vector3) -> void:
	if character.is_local_player:
		_buzz(_cfg.haptic_jump_ms, _cfg.haptic_jump_amplitude)


func _on_character_hit(victim: SlimeCharacter, attacker: SlimeCharacter, _damage: int, lethal: bool) -> void:
	# 擊殺另外在 character_died 震重的，這裡不重複。
	if lethal:
		return
	if attacker != null and attacker.is_local_player:
		_buzz(_cfg.haptic_hit_ms, _cfg.haptic_hit_amplitude)
	elif victim.is_local_player:
		_buzz(_cfg.haptic_hurt_ms, _cfg.haptic_hurt_amplitude)


func _on_zone_burned(victim: SlimeCharacter, _burn: int) -> void:
	if victim.is_local_player:
		_buzz(_cfg.haptic_hurt_ms, _cfg.haptic_hurt_amplitude)


## 舉盾擋下一下。
func _on_skill_blocked(defender: SlimeCharacter, _attacker: SlimeCharacter) -> void:
	if defender.is_local_player:
		_buzz(_cfg.haptic_hit_ms, _cfg.haptic_hit_amplitude)


func _on_character_died(victim: SlimeCharacter, killer: SlimeCharacter) -> void:
	if (killer != null and killer.is_local_player) or victim.is_local_player:
		_buzz(_cfg.haptic_kill_ms, _cfg.haptic_kill_amplitude)


func _buzz(ms: int, amplitude: float) -> void:
	if not _cfg.haptics_enabled or not Prefs.haptics or ms <= 0:
		return
	last_ms = ms
	last_amplitude = amplitude
	count += 1
	Input.vibrate_handheld(ms, amplitude)
