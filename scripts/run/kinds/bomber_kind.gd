extends EnemyKind
## 炸彈兵：背著炸藥桶追人，跳得到就先跳斬一下（比別人輕，一場只跳這一下），落地接著追，靠近就停下來點火；被砸飛、倒下也會點著。點了火就停不了，把他砸進人堆最划算。
## 血比一下跳斬多一點點：第一下砸不死、剩一口氣，才會真的飛出去炸別人。
## 倒數、紅圈與爆炸在 bomber_fuse.gd。

const Fuse := preload("res://scripts/run/kinds/bomber_fuse.gd")
const LIGHT_DISTANCE := 2.0
## 他的跳斬只有平常的幾成痛：後面還接一顆 45 的炸彈。
const SLASH_SCALE := 0.5

var fuse: Fuse
## 會不會跳斬。測試關掉它來單看追人、點火。
var slashes := true
## 跳過那一下了：之後只追人點火。不這樣他每一下都把人砸飛 7 公尺，永遠走不到點火的距離。
var _slashed := false


func begin() -> void:
	# 桶子留在身上，不像盔甲一樣噴飛：身體飛到哪就炸在哪。
	var barrel := barrel_mesh()
	if barrel != null:
		barrel.set_meta(&"extras", {})
	GameEvents.character_hit.connect(_on_character_hit)
	character.stats.slash_damage = roundi(character.stats.slash_damage * SLASH_SCALE)
	slash_scale = SLASH_SCALE
	GameEvents.slash_started.connect(_on_slash_started)


## 背上那個桶；沒有造型檔就是 null。
func barrel_mesh() -> MeshInstance3D:
	return character.visual.find_child("Barrel", true, false) as MeshInstance3D


func think(ai: AIController, _delta: float) -> bool:
	if fuse != null:
		character.slash.cancel_aim()
		character.move_input = Vector2.ZERO
		return true
	var target := _nearest_foe()
	if target == null:
		return false
	if character.flat_distance_to(target.global_position) <= LIGHT_DISTANCE:
		character.slash.cancel_aim()
		character.move_input = Vector2.ZERO
		light()
		return true
	# 跳斬放得出來、也輪到他：這一幀照一般電腦打（走進射程、瞄準、跳過去），落地冷卻中再回來追人點火。
	if slashes and not _slashed and character.can_slash() and ai.wants_to_slash():
		return false
	character.slash.cancel_aim()
	var toward := target.global_position - character.global_position
	toward.y = 0.0
	ai.go(toward.normalized())
	return true


func light() -> void:
	if fuse != null:
		return
	fuse = Fuse.new()
	fuse.name = "BomberFuse"
	fuse.bomber = self
	character.get_parent().add_child(fuse)


func _on_slash_started(who: SlimeCharacter, _at: Vector3) -> void:
	if who == character:
		_slashed = true


func _on_character_hit(victim: SlimeCharacter, _attacker: SlimeCharacter, _damage: int, lethal: bool) -> void:
	if victim == character and not lethal:
		light()


## 掉進洞裡的不炸。
func on_died(killer: SlimeCharacter) -> void:
	if Hazard.deadly_at(get_tree(), character.global_position, 0.0) != null:
		if fuse != null:
			fuse.put_out()
		return
	light()
	fuse.credit = killer


func _nearest_foe() -> SlimeCharacter:
	var best: SlimeCharacter = null
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if not character.is_foe(other) or not other.is_alive() or other.is_invulnerable():
			continue
		if best == null or character.flat_distance_to(other.global_position) < character.flat_distance_to(best.global_position):
			best = other
	return best
