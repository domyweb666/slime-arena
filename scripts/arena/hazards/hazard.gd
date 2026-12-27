class_name Hazard
extends Node3D
## 場地機關的基底（尖刺牆、深坑）。GameManager 照 MatchRules.hazards 建，掛在自己底下，中心在場地中心。
## 加一種：另開一支 extends Hazard 的檔，在 SCRIPTS 加一行。
## 加進場景（_ready）之後 is_deadly_at、push_away_from 就要能用：出生點與縮圈的圓心比 setup 更早來問。

const GROUP := &"hazards"
## 用路徑不用 preload：子類別繼承這支，preload 會互相等。
const SCRIPTS: Dictionary[StringName, String] = {
	&"spikes": "res://scripts/arena/hazards/spikes.gd",
	&"pit": "res://scripts/arena/hazards/pit.gd",
	# 第二段的六種規則：先是空的（什麼都不做），做規則的人填。
	&"brazier": "res://scripts/arena/hazards/brazier.gd",
	&"log": "res://scripts/arena/hazards/log.gd",
	&"ring": "res://scripts/arena/hazards/ring.gd",
	&"pen": "res://scripts/arena/hazards/pen.gd",
	&"bounty": "res://scripts/arena/hazards/bounty.gd",
	&"siege": "res://scripts/arena/hazards/siege.gd",
}
## safe_point 一次挪多少、最多挪幾次。
const PUSH_STEP := 0.25
const PUSH_STEPS := 60
## 繞路時一次多轉幾度、最多轉幾次。
const STEER_TURN_DEG := 22.5
const STEER_TURNS := 6

var id := &""

var _gm: GameManager


static func create(hazard_id: StringName) -> Hazard:
	assert(SCRIPTS.has(hazard_id), "沒有這種機關：%s" % hazard_id)
	var made := (load(SCRIPTS[hazard_id]) as GDScript).new() as Hazard
	made.id = hazard_id
	made.name = "Hazard_%s" % hazard_id
	made.add_to_group(GROUP)
	return made


# ---------- 每一種自己寫 ----------

## 場上的東西（角色、勝負、縮圈）都建好了。
func setup(gm: GameManager) -> void:
	_gm = gm


## 站到 point（只看 XZ）會不會出局，邊緣往外多算 margin 公尺。
func is_deadly_at(_point: Vector3, _margin: float) -> bool:
	return false


## 在危險的地方，要往哪個方向走才最快離開（水平、長度 1）。
func push_away_from(_point: Vector3) -> Vector3:
	return Vector3.ZERO


## 有人飛著撞上牆（圍牆或場內的石頭）。at 是牆上那一點，normal 往場內，speed 是撞上那一刻多快。
## 同一次擊飛彈好幾下會來好幾次：要分是不是同一次，看 character.knockback.flight；算誰的看 character.knockback.launcher()。
func on_wall_hit(_character: SlimeCharacter, _at: Vector3, _normal: Vector3, _speed: float) -> void:
	pass


## 有東西貼著地掃過來（滾木、衝出來的牛）：還有幾秒掃到 point；沒有、掃不到就是 INF。人在空中就過得去，
## 電腦會算好時間跳起來（AIController._jump_over_sweep）。sweep_id 每掃一次換一個數字，電腦一次只擲一次骰子決定躲不躲。
func sweep_reaches_in(_point: Vector3) -> float:
	return INF


func sweep_id() -> int:
	return 0


# ---------- 大家來問的 ----------

## 這一點踩下去會出局的機關；沒有就是 null。
static func deadly_at(tree: SceneTree, point: Vector3, margin: float) -> Hazard:
	for node in tree.get_nodes_in_group(GROUP):
		var hazard := node as Hazard
		if hazard.is_deadly_at(point, margin):
			return hazard
	return null


## 會出局的點挪到最近的安全處（還在牆內）；本來就安全就不動。
static func safe_point(tree: SceneTree, point: Vector3, margin: float) -> Vector3:
	var moved := point
	for i in PUSH_STEPS:
		var hazard := deadly_at(tree, moved, margin)
		if hazard == null:
			return moved
		moved = ArenaBounds.clamp_point(moved + hazard.push_away_from(moved) * PUSH_STEP, margin)
		moved.y = point.y
	return moved


## 從 here 往 direction 走，前面 ahead 公尺會踩到就轉開，已經太近就先離開。side 是兩邊一樣好時走哪一邊（1 或 -1）。
static func steer(tree: SceneTree, here: Vector3, direction: Vector3, margin: float, ahead: float, side: float) -> Vector3:
	var hazard := deadly_at(tree, here, margin)
	if hazard != null:
		return hazard.push_away_from(here)
	var length := direction.length()
	if length < 0.001:
		return direction
	var forward := direction / length
	if deadly_at(tree, here + forward * ahead, margin) == null:
		return direction
	for turn in range(1, STEER_TURNS + 1):
		for hand: float in [side, -side]:
			var way := forward.rotated(Vector3.UP, deg_to_rad(STEER_TURN_DEG * turn) * hand)
			if deadly_at(tree, here + way * ahead, margin) == null:
				return way * length
	return Vector3.ZERO


static func wall_hit(character: SlimeCharacter, at: Vector3, normal: Vector3, speed: float) -> void:
	for node in character.get_tree().get_nodes_in_group(GROUP):
		(node as Hazard).on_wall_hit(character, at, normal, speed)
