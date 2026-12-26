class_name ItemSlot
extends Node
## 角色身上的道具欄（掛在 SlimeCharacter 底下，從 character.items 拿）。
## 一次只能有一個道具；use() 用掉它並套用效果。死亡時由角色清空（連同還在生效的護盾、變大）。
## 玩家（道具鈕、Q 鍵）與 AI 都只呼叫 use()，規則同一套。

## 身上沒有道具時 held 的值。
const NONE := -1

## 身上的道具（PowerItem.Type），沒有就是 NONE。
var held := NONE
## 果凍護盾還剩幾秒（0 = 沒有護盾）。
var shield_left := 0.0
## 變大還剩幾秒（0 = 正常大小）。
var grow_left := 0.0

var _character: SlimeCharacter
var _cfg: GameConfig


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "ItemSlot 必須掛在 SlimeCharacter 底下")
	_cfg = Cfg.data


func has_item() -> bool:
	return held != NONE


func has_shield() -> bool:
	return shield_left > 0.0


func is_grown() -> bool:
	return grow_left > 0.0


## 拿到一個道具。身上已經有了就什麼都不做，回傳 false。
func give(type: PowerItem.Type) -> bool:
	if has_item():
		return false
	held = type
	GameEvents.item_acquired.emit(_character, type)
	return true


## 現在能不能用道具：活著、沒被鎖、沒在被擊飛或暈（被黏住）。空中也可以用。
func can_use() -> bool:
	if not has_item() or not _character.is_alive() or _character.controls_locked:
		return false
	return _character.state not in [SlimeCharacter.State.KNOCKBACK, SlimeCharacter.State.STUNNED]


## 用掉身上的道具並套用效果。用不了（沒道具、被暈住等）回傳 false。
func use() -> bool:
	if not can_use():
		return false
	var type := held as PowerItem.Type
	held = NONE
	match type:
		PowerItem.Type.SHIELD:
			shield_left = _cfg.shield_duration
		PowerItem.Type.SPRING:
			_character.slash.cooldown_left = 0.0
		PowerItem.Type.MINE:
			_place_mine()
		PowerItem.Type.QUAKE:
			_quake()
		PowerItem.Type.GROW:
			grow_left = _cfg.grow_duration
		_:
			push_error("ItemSlot：不認得的道具 %d" % type)
			return false
	GameEvents.item_used.emit(_character, type)
	return true


## 護盾擋下一次跳斬：有護盾就把它打破並回傳 true。
func absorb_hit() -> bool:
	if not has_shield():
		return false
	shield_left = 0.0
	return true


## 每幀由角色呼叫：護盾與變大倒數。
func tick(delta: float) -> void:
	shield_left = maxf(shield_left - delta, 0.0)
	grow_left = maxf(grow_left - delta, 0.0)


## 死亡時清空：道具、護盾、變大都沒了。
func clear() -> void:
	held = NONE
	shield_left = 0.0
	grow_left = 0.0


## 黏液地雷放在腳下（地面上，跟角色同一層）。
func _place_mine() -> void:
	var mine := SlimeMine.new()
	mine.name = "SlimeMine"
	mine.setup(_character, _character.global_position)
	_character.get_parent().add_child(mine)


## 震地：半徑內站在地上的人（不含自己、復活無敵中的人）往外推開，不扣血。
## 在空中的人躲得掉；推的方式跟被跳斬擊飛同一套（Knockback），只是距離比較短。
func _quake() -> void:
	var center := _character.global_position
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if not _character.is_foe(other) or not other.is_alive() or other.is_invulnerable():
			continue
		if not other.is_grounded() or other.flat_distance_to(center) > _cfg.quake_radius:
			continue
		var away := other.global_position - center
		away.y = 0.0
		if away.length() < 0.05:
			away = _character.facing
		other.push_away(away.normalized(), _cfg.quake_push_distance)
