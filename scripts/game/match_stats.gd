class_name MatchStats
extends Node
## 整場統計，賽後頒獎台下面的趣味獎用。只聽事件與看角色狀態，不改任何遊戲規則。
## 記的東西（對戰進行中才記，結束後停）：
## 躲在草裡（隱身）幾秒、空中互撞贏幾次（一大一小撞到，大的贏；一樣大不算誰贏）、打爛幾個木箱、
## 跳斬出手幾次與命中幾次（落地有打到人就算命中）、被擊飛總共飛了幾公尺、拿到必殺（打破必殺球）幾次。
## pick_awards() 從「有明確得主」的獎裡隨機挑幾個：最高的只有一個人而且大於 0 才算；同分的獎不發。

## 獎的代號（順序就是 value_of 能查的項目）。
const GRASS := &"grass"
const AIR := &"air"
const CRATES := &"crates"
const SHARPSHOOTER := &"sharpshooter"
const FLIGHT := &"flight"
const FINISHER := &"finisher"
const AWARD_IDS: Array[StringName] = [GRASS, AIR, CRATES, SHARPSHOOTER, FLIGHT, FINISHER]
const AWARD_TITLES: Dictionary[StringName, String] = {
	GRASS: "草叢忍者",
	AIR: "空中霸主",
	CRATES: "拆箱達人",
	SHARPSHOOTER: "神射手",
	FLIGHT: "飛最遠",
	FINISHER: "必殺獵人",
}

var _cfg: GameConfig
var _match: MatchManager
var _stealth: StealthSystem
var _characters: Array[SlimeCharacter] = []
## 角色 → 數字。
var _grass_time: Dictionary = {}
var _air_wins: Dictionary = {}
var _crates: Dictionary = {}
var _attempts: Dictionary = {}
var _hits: Dictionary = {}
var _flight: Dictionary = {}
var _finishers: Dictionary = {}
## 算擊飛距離用：每個角色上一幀的位置。
var _last_position: Dictionary = {}


func setup(
	match_manager: MatchManager,
	stealth: StealthSystem,
	characters: Array[SlimeCharacter],
	director: FinisherOrbDirector,
) -> void:
	_match = match_manager
	_stealth = stealth
	_characters = characters
	director.finisher_gained.connect(_on_finisher_gained)


func _ready() -> void:
	assert(_match != null and _stealth != null and not _characters.is_empty(), "MatchStats 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data
	reset()
	GameEvents.slash_landed.connect(_on_slash_landed)
	GameEvents.air_clashed.connect(_on_air_clashed)
	GameEvents.crate_smashed.connect(_on_crate_smashed)


## 全部歸零（開場呼叫；自動試玩在完整對戰開始前也會叫，把單項測試的紀錄清掉）。
func reset() -> void:
	for table: Dictionary in [_grass_time, _air_wins, _crates, _attempts, _hits, _flight, _finishers, _last_position]:
		table.clear()
	for character in _characters:
		_grass_time[character] = 0.0
		_air_wins[character] = 0
		_crates[character] = 0
		_attempts[character] = 0
		_hits[character] = 0
		_flight[character] = 0.0
		_finishers[character] = 0
		_last_position[character] = character.global_position


func _process(delta: float) -> void:
	var running := _match.is_running()
	for character in _characters:
		var here := character.global_position
		var last: Vector3 = _last_position[character]
		_last_position[character] = here
		if not running or not character.is_alive():
			continue
		if _stealth.is_concealed(character):
			_grass_time[character] += delta
		if character.state == SlimeCharacter.State.KNOCKBACK:
			_flight[character] += Vector2(here.x - last.x, here.z - last.z).length()


## 某個獎這個角色的數字（神射手是命中率；出手不到門檻的是 0）。
func value_of(award_id: StringName, character: SlimeCharacter) -> float:
	match award_id:
		GRASS:
			return snappedf(_grass_time[character], 0.1)
		AIR:
			return _air_wins[character]
		CRATES:
			return _crates[character]
		SHARPSHOOTER:
			var attempts: int = _attempts[character]
			if attempts < _cfg.sharpshooter_min_attempts:
				return 0.0
			return float(_hits[character]) / float(attempts)
		FLIGHT:
			return snappedf(_flight[character], 0.1)
		FINISHER:
			return _finishers[character]
	assert(false, "沒有這個獎：%s" % award_id)
	return 0.0


## 這個獎的得主：數字最高的只有一個人、而且大於 0；同分或大家都是 0 就回傳 null（不發）。
func winner_of(award_id: StringName) -> SlimeCharacter:
	var best: SlimeCharacter = null
	var best_value := 0.0
	var tied := false
	for character in _characters:
		var value := value_of(award_id, character)
		if value > best_value:
			best = character
			best_value = value
			tied = false
		elif value == best_value and best != null:
			tied = true
	return null if tied else best


## 從有明確得主的獎裡隨機挑最多 award_count 個。每個是 { "id", "title", "winner", "detail" }。
func pick_awards() -> Array[Dictionary]:
	var ids := AWARD_IDS.duplicate()
	ids.shuffle()
	var awards: Array[Dictionary] = []
	for award_id: StringName in ids:
		if awards.size() >= _cfg.award_count:
			break
		var winner := winner_of(award_id)
		if winner == null:
			continue
		awards.append({
			"id": award_id,
			"title": AWARD_TITLES[award_id],
			"winner": winner,
			"detail": _detail(award_id, winner),
		})
	return awards


## 獎的那一句數字說明。
func _detail(award_id: StringName, character: SlimeCharacter) -> String:
	match award_id:
		GRASS:
			return "在草裡躲了 %.1f 秒" % value_of(GRASS, character)
		AIR:
			return "空中互撞贏了 %d 次" % _air_wins[character]
		CRATES:
			return "打爛 %d 個木箱" % _crates[character]
		SHARPSHOOTER:
			var hits: int = _hits[character]
			var attempts: int = _attempts[character]
			return "跳斬命中 %d／%d（%d%%）" % [hits, attempts, roundi(100.0 * hits / attempts)]
		FLIGHT:
			return "總共被擊飛 %.1f 公尺" % value_of(FLIGHT, character)
		FINISHER:
			return "拿到必殺 %d 次" % _finishers[character]
	assert(false, "沒有這個獎：%s" % award_id)
	return ""


func _on_slash_landed(attacker: SlimeCharacter, _center: Vector3, victims: Array, _kills: int) -> void:
	if not _match.is_running() or not _attempts.has(attacker):
		return
	_attempts[attacker] += 1
	if not victims.is_empty():
		_hits[attacker] += 1


## 一大一小撞到：大的（吃了「變大」）贏。一樣大兩邊都彈回去，不算誰贏。
func _on_air_clashed(first: SlimeCharacter, second: SlimeCharacter, _at: Vector3) -> void:
	if not _match.is_running():
		return
	var first_big := first.items.is_grown()
	if first_big == second.items.is_grown():
		return
	var winner := first if first_big else second
	if _air_wins.has(winner):
		_air_wins[winner] += 1


func _on_crate_smashed(attacker: SlimeCharacter, _at: Vector3) -> void:
	if not _match.is_running() or not _crates.has(attacker):
		return
	_crates[attacker] += 1


func _on_finisher_gained(character: SlimeCharacter) -> void:
	if not _match.is_running() or not _finishers.has(character):
		return
	_finishers[character] += 1
