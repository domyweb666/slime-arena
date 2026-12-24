class_name AchievementStats
extends Node
## 整場統計，成就用。只聽事件與看角色狀態，不改任何遊戲規則。每個角色各記各的，要誰的就 run_of(誰)；
## 成就只拿自己的那一份，電腦做的事不會算到自己頭上。
## 記到 match_ended 為止：決勝那一下的「落地」事件比分出勝負晚一點點才發，也要算進去。

var _match: MatchManager
var _announcer: KillAnnouncer
var _jelly: JellySystem
var _characters: Array[SlimeCharacter] = []
var _closed := false
## 角色 → 數字。
var _slashes: Dictionary[SlimeCharacter, int] = {}
var _hits: Dictionary[SlimeCharacter, int] = {}
var _best_hit: Dictionary[SlimeCharacter, int] = {}
var _crashes: Dictionary[SlimeCharacter, int] = {}
var _flight: Dictionary[SlimeCharacter, float] = {}
var _best_streak: Dictionary[SlimeCharacter, int] = {}
var _crowned: Dictionary[SlimeCharacter, int] = {}
var _crown_kills: Dictionary[SlimeCharacter, int] = {}
var _eaten: Dictionary[SlimeCharacter, int] = {}
var _best_spill: Dictionary[SlimeCharacter, int] = {}
## 算擊飛距離用：每個角色上一幀的位置。
var _last_position: Dictionary[SlimeCharacter, Vector3] = {}


## announcer 要先加進場景（連殺數問它）。jelly 只有搶果凍有，原本的玩法給 null。
func setup(
	match_manager: MatchManager, characters: Array[SlimeCharacter], announcer: KillAnnouncer, jelly: JellySystem
) -> void:
	_match = match_manager
	_characters = characters
	_announcer = announcer
	_jelly = jelly


func _ready() -> void:
	assert(_match != null and _announcer != null and not _characters.is_empty(), "AchievementStats 要先呼叫 setup() 再加進場景")
	assert(_announcer.is_node_ready(), "KillAnnouncer 要比 AchievementStats 先加進場景，連殺才會先數好")
	reset()
	_match.match_ended.connect(func(_winner: SlimeCharacter) -> void: _closed = true)
	_match.death_resolved.connect(_on_death_resolved)
	GameEvents.character_died.connect(_on_character_died)
	GameEvents.slash_landed.connect(_on_slash_landed)
	GameEvents.crash_hit.connect(_on_crash_hit)
	GameEvents.crown_changed.connect(_on_crown_changed)
	GameEvents.jelly_eaten.connect(_on_jelly_eaten)
	GameEvents.jelly_spilled.connect(_on_jelly_spilled)


## 全部歸零（開場呼叫；測試也會叫）。
func reset() -> void:
	_closed = false
	for character in _characters:
		for table: Dictionary in [_slashes, _hits, _best_hit, _crashes, _best_streak, _crowned, _crown_kills, _eaten, _best_spill]:
			table[character] = 0
		_flight[character] = 0.0
		_last_position[character] = character.global_position


## 這個角色這一場的數字（Achievements 用）。分出勝負之後才拿。
func run_of(character: SlimeCharacter) -> Dictionary:
	return {
		"jelly_mode": Cfg.data.jelly_mode,
		"won": _match.winner == character,
		"time_left": _match.time_left,
		"deaths": character.deaths,
		"slashes": _slashes[character],
		"hits": _hits[character],
		"best_hit": _best_hit[character],
		"crashes": _crashes[character],
		"flight": _flight[character],
		"best_streak": _best_streak[character],
		"crowned": _crowned[character] > 0,
		"crown_kills": _crown_kills[character],
		"eaten": _eaten[character],
		"best_spill": _best_spill[character],
	}


func _process(_delta: float) -> void:
	for character in _characters:
		var here := character.global_position
		var last := _last_position[character]
		_last_position[character] = here
		if _match.is_running() and character.state == SlimeCharacter.State.KNOCKBACK:
			_flight[character] += Vector2(here.x - last.x, here.z - last.z).length()


func _on_slash_landed(attacker: SlimeCharacter, _center: Vector3, victims: Array, _kills: int) -> void:
	if _closed or not _slashes.has(attacker):
		return
	_slashes[attacker] += 1
	if not victims.is_empty():
		_hits[attacker] += 1
	_best_hit[attacker] = maxi(_best_hit[attacker], victims.size())


## 被 attacker 打飛的 flyer 撞到了 victim。
func _on_crash_hit(_flyer: SlimeCharacter, _victim: SlimeCharacter, attacker: SlimeCharacter, _lethal: bool) -> void:
	if not _closed and _crashes.has(attacker):
		_crashes[attacker] += 1


func _on_death_resolved(_victim: SlimeCharacter, killer: SlimeCharacter, _eliminated: bool) -> void:
	if killer != null and _best_streak.has(killer):
		_best_streak[killer] = maxi(_best_streak[killer], _announcer.streak_of(killer))


## 人倒下的那一刻王冠還在他頭上（JellySystem 下一幀才拿掉）。
func _on_character_died(victim: SlimeCharacter, killer: SlimeCharacter) -> void:
	if _jelly == null or _closed or killer == null or killer == victim or not _crown_kills.has(killer):
		return
	if _jelly.crown_holder == victim:
		_crown_kills[killer] += 1


func _on_crown_changed(holder: SlimeCharacter) -> void:
	if holder != null and not _closed:
		_crowned[holder] += 1


func _on_jelly_eaten(character: SlimeCharacter, amount: int, _at: Vector3) -> void:
	if not _closed:
		_eaten[character] += amount


## 只算被打倒的那一次（沒倒的只掉一部分）。
func _on_jelly_spilled(character: SlimeCharacter, amount: int, _direction: Vector3) -> void:
	if not _closed and not character.is_alive():
		_best_spill[character] = maxi(_best_spill[character], amount)
