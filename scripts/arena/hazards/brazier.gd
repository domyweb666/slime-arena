extends Hazard
## 火盆：場上幾個燒著的鐵盆，平常只是擋路。被打飛的人撞到、衝撞的招式撞到、或跳斬的圈碰到，火盆就倒，
## 往倒的方向燒一片火（FirePatch）。誰弄倒的，被燒倒的人就算誰打倒的。一個火盆只倒一次。
## 數字在 RunData.HAZARDS 的 brazier。樣子用程式拼（HazardMesh）。

const HazardMesh := preload("res://scripts/arena/hazards/hazard_mesh.gd")
const FirePatch := preload("res://scripts/arena/hazards/fire_patch.gd")

## 火盆擋路的半徑；火的中心在倒的方向離火盆多遠；火離牆至少多遠。
const BODY_RADIUS := 0.5
const FIRE_OFFSET := 1.5
const FIRE_WALL_MARGIN := 0.6
## 第一個火盆在哪個方向（從場地中心看，度；0 是畫面右邊，順時針）。跟出生點錯開。
const FIRST_ANGLE_DEG := -90.0
const COLLIDER_HEIGHT := 4.0
const BOWL_HEIGHT := 0.95
## 盆上那一撮火多高（公尺）：跟場邊的火把差不多大，遠遠就看得出這是火盆。
const FLAME_TALL := 1.7
const TIP_DEG := 82.0
const TIP_TIME := 0.22
const IRON := Color(0.2, 0.19, 0.2, 0.0)
const IRON_LIGHT := Color(0.34, 0.32, 0.33, 0.0)
const EMBER := Color(1.0, 0.45, 0.1, 0.0)
const SPARK := Color(1.0, 0.7, 0.25)


## 一個火盆。
class Bowl:
	extends RefCounted
	var at := Vector3.ZERO
	var standing := true
	var body: Node3D
	var wall: StaticBody3D
	var flame: MeshInstance3D


var bowls: Array[Bowl] = []
## 點起來的每一片火（測試與量測用）。
var fires: Array[Node3D] = []

var _data: Dictionary = RunData.hazard(&"brazier")


func _ready() -> void:
	# 角色都動完才看，撞到的那一格才算得準。
	process_priority = 10
	var count: int = _data["count"]
	for i in count:
		var direction := Vector3.RIGHT.rotated(Vector3.UP, -deg_to_rad(FIRST_ANGLE_DEG) - TAU * i / count)
		var bowl := Bowl.new()
		bowl.at = ArenaBounds.rim(direction, _data["wall_gap"])
		bowls.append(bowl)
		_build(bowl)
	GameEvents.slash_landed.connect(_on_slash_landed)


func is_deadly_at(point: Vector3, margin: float) -> bool:
	return _standing_near(point, BODY_RADIUS + margin) != null


func push_away_from(point: Vector3) -> Vector3:
	var bowl := _standing_near(point, INF)
	if bowl == null:
		return Vector3.ZERO
	var away := Vector3(point.x - bowl.at.x, 0.0, point.z - bowl.at.z)
	return away.normalized() if away.length() > 0.01 else ArenaBounds.inward(bowl.at)


## 離 point 不到 reach 公尺、還立著的火盆裡最近的那個。
func _standing_near(point: Vector3, reach: float) -> Bowl:
	var nearest: Bowl = null
	var best := reach
	for bowl in bowls:
		var distance := Vector2(point.x - bowl.at.x, point.z - bowl.at.z).length()
		if bowl.standing and distance < best:
			best = distance
			nearest = bowl
	return nearest


func _process(_delta: float) -> void:
	if _gm == null or not _gm.match_manager.is_running():
		return
	for bowl in bowls:
		if not bowl.standing:
			continue
		for character in _gm.characters:
			if _rams(character, bowl):
				tip(bowl, _heading_of(character), _credit_of(character))
				break


## 飛著（或衝撞的招式）撞到這個火盆。站著、走路貼著不算。
func _rams(character: SlimeCharacter, bowl: Bowl) -> bool:
	if not character.is_in_group(SlimeCharacter.GROUP):
		return false
	match character.state:
		SlimeCharacter.State.KNOCKBACK:
			if character.knockback.progress() <= 0.0:
				return false
		SlimeCharacter.State.SKILL:
			if not character.signature.is_threatening() or character.signature.is_airborne():
				return false
			if character.velocity.length() < 2.0:
				return false
		_:
			return false
	return character.flat_distance_to(bowl.at) < BODY_RADIUS + character.current_body_radius() + 0.08


func _heading_of(character: SlimeCharacter) -> Vector3:
	if character.state == SlimeCharacter.State.KNOCKBACK:
		return character.knockback.heading()
	var way := Vector3(character.velocity.x, 0.0, character.velocity.z)
	return way.normalized() if way.length() > 0.05 else character.facing


## 被打飛的人撞倒的算打飛他的人；自己衝過來撞倒的算他自己。
func _credit_of(character: SlimeCharacter) -> SlimeCharacter:
	if character.state != SlimeCharacter.State.KNOCKBACK:
		return character
	var by := character.knockback.launcher()
	return by if by != null else character.ring_out_killer()


func _on_slash_landed(attacker: SlimeCharacter, center: Vector3, _victims: Array, _kills: int) -> void:
	if _gm == null or not _gm.match_manager.is_running():
		return
	for bowl in bowls:
		if not bowl.standing:
			continue
		var offset := Vector3(bowl.at.x - center.x, 0.0, bowl.at.z - center.z)
		if offset.length() - BODY_RADIUS <= attacker.slash.cast_radius():
			tip(bowl, offset.normalized() if offset.length() > 0.2 else attacker.facing, attacker)


## 把火盆往 direction 推倒，火算 by 的（可以是 null）。已經倒了就什麼都不做。
func tip(bowl: Bowl, direction: Vector3, by: SlimeCharacter) -> void:
	if not bowl.standing:
		return
	bowl.standing = false
	var way := Vector3(direction.x, 0.0, direction.z)
	way = way.normalized() if way.length() > 0.05 else ArenaBounds.inward(bowl.at)
	bowl.wall.collision_layer = 0
	bowl.flame.visible = false
	# 往那個方向倒：繞著盆腳、垂直倒下去的那條軸轉。
	var axis := Vector3.UP.cross(way).normalized()
	var tween := bowl.body.create_tween()
	tween.tween_method(func(share: float) -> void: bowl.body.basis = Basis(axis, deg_to_rad(TIP_DEG) * share), 0.0, 1.0, TIP_TIME).set_ease(Tween.EASE_IN)
	var at := ArenaBounds.clamp_point(bowl.at + way * FIRE_OFFSET, FIRE_WALL_MARGIN)
	fires.append(FirePatch.light(self, at, _data["fire_radius"], _data["fire_time"], by))
	var sparks := ParticleBurst.Spec.new()
	sparks.color = SPARK
	sparks.amount = 22
	sparks.speed_min = 3.0
	sparks.speed_max = 7.5
	sparks.direction = (way + Vector3.UP * 0.6).normalized()
	sparks.spread = 40.0
	sparks.size = 0.14
	ParticleBurst.spawn(self, to_local(bowl.at + Vector3.UP * 0.8), sparks)
	Sfx.play(&"heavy_hit", -4.0, 1.5)


# ---------- 樣子 ----------

func _build(bowl: Bowl) -> void:
	var made := HazardMesh.new()
	for k in 3:
		var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 3.0 + 0.4)
		made.trunk(out * 0.42, out * 0.12 + Vector3.UP * 0.66, 0.05, 0.045, IRON, IRON, 5)
	made.trunk(Vector3.UP * 0.6, Vector3.UP * BOWL_HEIGHT, 0.2, BODY_RADIUS, IRON, EMBER, 10)
	made.trunk(Vector3.UP * (BOWL_HEIGHT - 0.07), Vector3.UP * (BOWL_HEIGHT - 0.01), BODY_RADIUS + 0.04, BODY_RADIUS + 0.04, IRON_LIGHT, IRON_LIGHT, 10)
	made.trunk(Vector3.UP * (BOWL_HEIGHT - 0.02), Vector3.UP * (BOWL_HEIGHT + 0.01), BODY_RADIUS - 0.06, BODY_RADIUS - 0.06, EMBER, EMBER, 10)
	bowl.body = Node3D.new()
	bowl.body.name = "Bowl%d" % bowls.find(bowl)
	bowl.body.position = bowl.at
	bowl.body.add_child(made.instance("Model"))
	bowl.flame = FirePatch.flame(FLAME_TALL, false, bowls.find(bowl))
	bowl.flame.position.y = BOWL_HEIGHT
	bowl.body.add_child(bowl.flame)
	add_child(bowl.body)
	bowl.wall = StaticBody3D.new()
	bowl.wall.name = "Wall"
	bowl.wall.collision_layer = SlimeCharacter.WALL_LAYER
	bowl.wall.collision_mask = 0
	var shape := CylinderShape3D.new()
	shape.radius = BODY_RADIUS - 0.05
	shape.height = COLLIDER_HEIGHT
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = 0.5
	bowl.wall.add_child(collider)
	bowl.wall.position = bowl.at
	add_child(bowl.wall)
