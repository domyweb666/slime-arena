class_name StealthSystem
extends Node
## 草叢隱身的規則：誰躲在哪一叢、誰看得到誰、草叢什麼時候被壓平。
## 站在沒被壓平的草叢裡就隱身；在草裡出手或被打會現形一小段時間；走出草叢自然現形。
## 隱身的人只有同一叢草裡的人看得到。只影響外觀與 AI 選目標，不影響任何傷害判定。

## 離地超過這個高度（跳起來、被打飛）就不算躲在草裡。
const HIDE_MAX_HEIGHT := 0.5
## 跳斬落點圈與草叢「重疊」的門檻：落點圈要壓進草叢至少 草叢半徑 × 這個比例 公尺
## （圓形草叢就是圓心距小於 跳斬半徑＋草叢半徑 × 這個比例；佔地板磚的草叢照磚的邊算）。
const FLATTEN_OVERLAP_RATIO := 0.5

var _cfg: GameConfig
var _patches: Array[GrassPatch] = []
var _characters: Array[SlimeCharacter] = []
var _local: SlimeCharacter
## 角色 → 現在站在哪一叢草裡（不在草裡是 null）。每幀重算。
var _patch_of: Dictionary = {}
## 角色 → 現形還剩幾秒。
var _reveal_left: Dictionary = {}


func setup(
	patches: Array[GrassPatch], characters: Array[SlimeCharacter], local_player: SlimeCharacter
) -> void:
	_patches = patches
	_characters = characters
	_local = local_player


func _ready() -> void:
	assert(_local != null and not _characters.is_empty(), "StealthSystem 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data
	GameEvents.slash_started.connect(_on_slash_started)
	GameEvents.character_hit.connect(_on_character_hit)
	GameEvents.slash_landed.connect(_on_slash_landed)


func _process(delta: float) -> void:
	for character in _characters:
		_patch_of[character] = _find_patch(character)
		var reveal: float = _reveal_left.get(character, 0.0)
		_reveal_left[character] = maxf(reveal - delta, 0.0)
	# 本機玩家看不到的人，整個外觀藏起來。玩家自己永遠看得到自己。
	# 隱身中但看得到的人（自己、同一叢草裡的人）身體變半透明，看得出他現在是躲著的。
	for character in _characters:
		var seen := can_see(_local, character)
		if character != _local:
			character.visual.set_concealed(not seen)
		character.visual.set_ghost(seen and is_concealed(character))


## 這個角色現在是不是隱身：站在沒被壓平的草叢裡，而且沒有在現形。
func is_concealed(character: SlimeCharacter) -> bool:
	var patch: GrassPatch = _patch_of.get(character)
	if patch == null or not patch.conceals():
		return false
	var reveal: float = _reveal_left.get(character, 0.0)
	return reveal <= 0.0


## observer 看不看得到 target：自己看得到自己；沒隱身的都看得到；隱身的只有同一叢草裡的人看得到。
func can_see(observer: SlimeCharacter, target: SlimeCharacter) -> bool:
	if observer == target or not is_concealed(target):
		return true
	var observer_patch: GrassPatch = _patch_of.get(observer)
	var target_patch: GrassPatch = _patch_of.get(target)
	return observer_patch == target_patch


## 本機玩家看不看得到 target。特效、浮字這些畫給玩家看的東西用它決定要不要畫。
func visible_to_local(target: SlimeCharacter) -> bool:
	return can_see(_local, target)


## 這個角色腳下的草叢。死了、離地太高、不在任何一叢裡都回傳 null。
func _find_patch(character: SlimeCharacter) -> GrassPatch:
	if not character.is_alive() or character.visual_height >= HIDE_MAX_HEIGHT:
		return null
	for patch in _patches:
		if patch.contains(character.global_position):
			return patch
	return null


func _reveal(character: SlimeCharacter) -> void:
	_reveal_left[character] = _cfg.grass_reveal_time


## 出手（放開、開始蓄勢）的人現形。
func _on_slash_started(character: SlimeCharacter, _target: Vector3) -> void:
	_reveal(character)


## 被跳斬打中的人現形。圈外扣血不走這個事件，所以不會現形。
func _on_character_hit(
	victim: SlimeCharacter, _attacker: SlimeCharacter, _damage: int, _lethal: bool
) -> void:
	_reveal(victim)


## 跳斬落點圈壓到草叢：那一叢被壓平。
func _on_slash_landed(
	attacker: SlimeCharacter, center: Vector3, _victims: Array, _kills: int
) -> void:
	# 攻擊圈半徑用這一下實際的（吃了「變大」會比較大）。
	var reach := attacker.slash.cast_radius() - _cfg.grass_radius * (1.0 - FLATTEN_OVERLAP_RATIO)
	for patch in _patches:
		if patch.distance_to_point(center) < reach:
			patch.flatten()
