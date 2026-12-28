class_name SpearShot
extends Node3D
## 丟出去的矛：直線往前飛，打到第一個人就停；飛到最遠、碰到牆或高的石頭就插在地上，過一下消失。
## 自己走自己的時間，丟的人之後被打飛、定格都不影響它。跳得夠高的人從上面過去。

const MODEL := preload("res://assets/gladiator/elite/spear_flying.glb")
## 獵人新造型的倒鉤魚叉；長度跟上面那支一樣，判定不受影響。玩家的擲矛維持上面那支。
const HARPOON := preload("res://assets/foes/spear_flying_v2.glb")
const HEIGHT := 1.05
const STUCK_TIME := 0.7
## 矛尖離石頭這麼近就算插到了。
const STONE_GAP := 0.15
const STUCK_TILT := 1.05
## 握把到地面那一點的長度（尖端離握把 2.08，插進土裡一點）。
const STUCK_LENGTH := 1.85

var origin := Vector3.ZERO
var direction := Vector3.BACK
## 往前飛到哪了（公尺）。
var front := 0.0
var is_stuck := false

var _thrower: SlimeCharacter
var _data: Dictionary
var _stuck_left := STUCK_TIME
var _spear: Node3D
## 飛幾公尺會插到高的石頭；路上沒有就是 INF。
var _stone_at := INF


static func create(thrower: SlimeCharacter, data: Dictionary, toward: Vector3) -> SpearShot:
	var shot := SpearShot.new()
	shot.name = "SpearShot"
	shot._thrower = thrower
	shot._data = data
	shot.origin = Vector3(thrower.global_position.x, 0.0, thrower.global_position.z)
	shot.direction = toward
	return shot


func _ready() -> void:
	_stone_at = ArenaObstacles.distance_along(origin, direction, STONE_GAP, _data["length"], ArenaObstacles.HIGH)
	_spear = make_model(_thrower)
	add_child(_spear)
	add_child(PlayerSkillVfx.make_trail(self))
	_place()


func _process(delta: float) -> void:
	# 分出勝負了：不再打人。
	if not is_instance_valid(_thrower) or _thrower.controls_locked:
		queue_free()
		return
	if is_stuck:
		_stuck_left -= delta
		_spear.scale = Vector3.ONE * clampf(_stuck_left / 0.2, 0.01, 1.0)
		if _stuck_left <= 0.0:
			queue_free()
		return
	var from := front
	front = minf(front + float(_data["speed"]) * delta, minf(_data["length"], _stone_at))
	var victim := _first_hit(from)
	if victim != null:
		_hit(victim)
		return
	if front >= minf(_data["length"], _stone_at) or not ArenaBounds.contains(tip()):
		is_stuck = true
	_place()


## 矛現在在哪（地面上的位置）。
func tip() -> Vector3:
	return origin + direction * front


func _place() -> void:
	place_model(_spear, tip(), direction, is_stuck)


static func make_model(thrower: SlimeCharacter) -> Node3D:
	var hunter := thrower.elite_id == "spear" and FoeLook.has_new(&"spear")
	var spear := (HARPOON if hunter else MODEL).instantiate() as Node3D
	var look := GladiatorVisual.elite_material(thrower.body_color)
	for mesh in spear.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_override = look
	return spear


## 把矛擺到地面上的 at、尖端朝 toward；stuck 是插在地上。
static func place_model(spear: Node3D, at: Vector3, toward: Vector3, stuck: bool) -> void:
	# 模型的尖端朝 +Z、原點在握把，插地時往下壓低。
	spear.basis = Basis(Vector3.UP, atan2(toward.x, toward.z)) * Basis(Vector3.RIGHT, STUCK_TILT if stuck else 0.0)
	# 插地的時候尖端就插在 at，矛身斜斜立著，遠遠也看得到。
	spear.position = at - spear.basis.z * STUCK_LENGTH if stuck else at + Vector3.UP * HEIGHT


func _first_hit(from: float) -> SlimeCharacter:
	var cfg := Cfg.data
	var lane := MoveArea.lane(origin, direction, _data["length"], _data["width"])
	var best: SlimeCharacter = null
	var best_along := INF
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if not _thrower.is_foe(other) or not other.is_alive() or other.is_invulnerable() or other.visual_height > cfg.low_hit_height:
			continue
		var reach := cfg.slash_hit_leniency + other.extra_radius()
		var along := (other.global_position - origin).dot(direction)
		if not lane.contains(other.global_position, reach) or along < from - reach - cfg.body_radius or along > front + reach:
			continue
		if along < best_along:
			best = other
			best_along = along
	return best


## 被盾擋下也停在他身上，只是沒有傷害。
func _hit(victim: SlimeCharacter) -> void:
	var victims: Array[SlimeCharacter] = []
	if DamageSystem.move_attack(_thrower, victim, _data["damage"], direction, _data["push"]):
		victims.append(victim)
		GameEvents.skill_landed.emit(_thrower, "spear", victim.global_position, victims, int(not victim.is_alive()))
	queue_free()
