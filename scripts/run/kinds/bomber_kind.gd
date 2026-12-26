extends EnemyKind
## 炸彈兵：不跳斬，背著炸藥桶追人，靠近就停下來點火；被砸飛、倒下也會點著。點了火就停不了，把他砸進人堆最划算。
## 血比一下跳斬多一點點：第一下砸不死、剩一口氣，才會真的飛出去炸別人。
## 倒數、紅圈與爆炸在 bomber_fuse.gd。

const Fuse := preload("res://scripts/run/kinds/bomber_fuse.gd")
const LIGHT_DISTANCE := 2.0

var fuse: Fuse


func begin() -> void:
	# 桶子留在身上，不像盔甲一樣噴飛：身體飛到哪就炸在哪。
	var barrel := barrel_mesh()
	if barrel != null:
		barrel.set_meta(&"extras", {})
	GameEvents.character_hit.connect(_on_character_hit)


## 背上那個桶；沒有造型檔就是 null。
func barrel_mesh() -> MeshInstance3D:
	return character.visual.find_child("Barrel", true, false) as MeshInstance3D


func think(ai: AIController, _delta: float) -> bool:
	character.slash.cancel_aim()
	character.move_input = Vector2.ZERO
	if fuse != null:
		return true
	var target := _nearest_foe()
	if target == null:
		return false
	if character.flat_distance_to(target.global_position) <= LIGHT_DISTANCE:
		light()
		return true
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
