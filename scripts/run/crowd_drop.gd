class_name CrowdDrop
extends Node3D
## 觀眾丟下來的一樣東西（RunData.DROPS）：從看台沿一道弧線飛進來，落點先有影子，落地 15 秒沒人要就收掉。
## 雞腿、戰鼓走過去就撿到（誰都可以），腳下有金圈；木桶不是撿的，立著擋路，被砸到或有人飛著撞上來就炸。
## 模型用 Sculta 做的（tools/art/crowd/），顏色寫在這裡。

## 有人撿走了；木桶炸了（by 是算誰的，可以是 null）。
signal taken(by: SlimeCharacter)
signal burst(by: SlimeCharacter, victims: Array[SlimeCharacter])

const GROUP := &"crowd_drops"
const LIFETIME := 15.0
## 剩這幾秒開始一閃一閃。
const BLINK_TIME := 3.0
const BLINK_SPEED := 5.0
## 飛幾秒、從多高的看台丟出來、弧線比直線多高（公尺）、路上翻幾圈。
const FLY_TIME := 0.95
const THROW_HEIGHT := 2.6
const ARC_HEIGHT := 3.4
const FLY_TURNS := 1.0
## 落地壓扁彈回來花幾秒。
const LAND_TIME := 0.22
const PICKUP_RADIUS := 1.0
const RING_HEIGHT := 0.036
const BOB_HEIGHT := 0.08
const BOB_SPEED := 3.2
const SWAY := 0.35
## 木桶多寬；離它這麼近算撞到；把壓在下面的人推開一秒幾公尺。
const BARREL_RADIUS := 0.45
const BARREL_COLLIDER_HEIGHT := 4.0
const SHOVE_SPEED := 5.0
const SHADOW_RADIUS := 0.45

const MODELS := "res://assets/crowd/drops.glb"
const OUTLINE_SHADER := preload("res://shaders/style2/ink_outline.gdshader")
const PROP_SHADER := preload("res://shaders/style2/hero_prop.gdshader")
## 模型裡的材質名 → 顏色、金屬感。
const COLORS: Dictionary[String, Array] = {
	"meat": [Color("a8551f"), 0.35], "crust": [Color("7a3514"), 0.2], "bone": [Color("e8dcc0"), 0.0],
	"wood": [Color("7b5230"), 0.0], "wood_dark": [Color("4a2f1c"), 0.0], "iron": [Color("4b4f58"), 0.7],
	"blue": [Color("2c5f8f"), 0.1], "gold": [Color("c9922e"), 0.8], "skin": [Color("ead9b0"), 0.0], "stick": [Color("8a5a30"), 0.0],
}

static var _materials: Dictionary[String, ShaderMaterial] = {}

var id := &""

var _gm: GameManager
var _from := Vector3.INF
var _fly_left := 0.0
var _age := 0.0
var _gone := false
var _body: Node3D
var _shadow: MeshInstance3D
var _ring: GroundRing
var _collider: CollisionShape3D
var _wall: StaticBody3D
var _spot: CrowdBarrelSpot


## from 是從看台哪裡丟出來的；不給就直接擺在地上。
static func create(drop_id: StringName, gm: GameManager, from := Vector3.INF) -> CrowdDrop:
	assert(not RunData.drop(drop_id).is_empty(), "沒有這樣東西：%s" % drop_id)
	var made := CrowdDrop.new()
	made.id = drop_id
	made.name = "CrowdDrop"
	made._gm = gm
	made._from = from
	return made


func _ready() -> void:
	add_to_group(GROUP)
	# 角色都動完才看，撞到的那一格才算得準。
	process_priority = 10
	_shadow = DropShadow.create(SHADOW_RADIUS, 0.0)
	add_child(_shadow)
	_body = _build_body()
	add_child(_body)
	if _from == Vector3.INF:
		_land()
		return
	_fly_left = FLY_TIME
	Sfx.play(&"whoosh", -6.0, 0.9)
	_fly(0.0)


func is_barrel() -> bool:
	return id == &"barrel"


## 落地了、還在、還有用。
func is_ready_to_use() -> bool:
	return _fly_left <= 0.0 and not _gone


## 這個人現在撿了有沒有用：滿血不撿雞腿（留給別人），戰鼓還沒敲完也不撿第二個。
func is_wanted_by(character: SlimeCharacter) -> bool:
	match id:
		&"chicken":
			return character.health.hp < character.health.max_hp and not character.health.one_hit
		&"drum":
			return character.slash.free_left < int(RunData.drop(id)["slashes"])
	return false


func _process(delta: float) -> void:
	if _gone:
		return
	if _fly_left > 0.0:
		_fly_left -= delta
		if _fly_left > 0.0:
			_fly(1.0 - _fly_left / FLY_TIME)
		else:
			_land()
		return
	_age += delta
	if _age >= LIFETIME or not _gm.safe_zone.is_inside(global_position):
		_vanish()
		return
	_body.visible = LIFETIME - _age > BLINK_TIME or fmod(_age * BLINK_SPEED, 1.0) < 0.65
	if is_barrel():
		_update_barrel(delta)
		return
	_body.position.y = BOB_HEIGHT * (1.0 + sin(_age * BOB_SPEED))
	_body.rotation.y = SWAY * sin(_age * 1.7)
	if not _gm.match_manager.is_running():
		return
	for character in _gm.characters:
		if character.is_alive() and character.is_grounded() and character.flat_distance_to(global_position) < PICKUP_RADIUS and is_wanted_by(character):
			_give(character)
			return


# ---------- 飛進來 ----------

func _fly(ratio: float) -> void:
	var start := _from - global_position
	var place := start.lerp(Vector3.ZERO, ratio)
	place.y = start.y * (1.0 - ratio) + ARC_HEIGHT * 4.0 * ratio * (1.0 - ratio)
	_body.position = place
	_body.rotation.z = TAU * FLY_TURNS * ratio * (1.0 if start.x < 0.0 else -1.0)
	# 影子一開始就在落點，東西越近越大。
	DropShadow.place(_shadow, SHADOW_RADIUS * lerpf(0.55, 1.15, ratio), 0.0)


func _land() -> void:
	_fly_left = 0.0
	_body.position = Vector3.ZERO
	_body.rotation = Vector3.ZERO
	DropShadow.place(_shadow, SHADOW_RADIUS, 0.45)
	if _from != Vector3.INF:
		Sfx.play(&"land", -6.0, 1.2)
		SpriteVfx.spawn(self, "dust-puff", Vector3.UP * 0.15, 1.6)
		_body.scale = Vector3(1.25, 0.65, 1.25)
		create_tween().tween_property(_body, ^"scale", Vector3.ONE, LAND_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if is_barrel():
		_stand_up()
	else:
		_build_ring()


func _vanish() -> void:
	_gone = true
	SpriteVfx.spawn(get_parent(), "dust-puff", position + Vector3.UP * 0.2, 1.4)
	queue_free()


# ---------- 撿起來 ----------

func _give(character: SlimeCharacter) -> void:
	_gone = true
	var data := RunData.drop(id)
	match id:
		&"chicken":
			character.health.heal(roundi(character.health.max_hp * float(data["heal"])))
		&"drum":
			character.slash.grant_free(data["slashes"])
	Sfx.play(&"pickup", 0.0 if character.is_local_player else -8.0)
	SpriteVfx.spawn(get_parent(), "star-burst-pickup", position + Vector3.UP * 0.8, 2.0)
	taken.emit(character)
	queue_free()


# ---------- 木桶 ----------

func _stand_up() -> void:
	_wall = StaticBody3D.new()
	_wall.name = "Wall"
	_wall.collision_layer = SlimeCharacter.WALL_LAYER
	_wall.collision_mask = 0
	var shape := CylinderShape3D.new()
	shape.radius = BARREL_RADIUS
	shape.height = BARREL_COLLIDER_HEIGHT
	_collider = CollisionShape3D.new()
	_collider.shape = shape
	_collider.position.y = 0.5
	_collider.disabled = true
	_wall.add_child(_collider)
	add_child(_wall)
	_spot = CrowdBarrelSpot.new()
	_spot.name = "Spot"
	_spot.radius = BARREL_RADIUS
	_spot.add_to_group(Hazard.GROUP)
	add_child(_spot)
	GameEvents.slash_landed.connect(_on_slash_landed)


func _update_barrel(delta: float) -> void:
	if _collider.disabled and not _shove_people(delta):
		_collider.disabled = false
	if not _gm.match_manager.is_running():
		return
	for character in _gm.characters:
		if _hit_by(character):
			var by := character.knockback.launcher() if character.state == SlimeCharacter.State.KNOCKBACK else null
			if by == null and character.state == SlimeCharacter.State.KNOCKBACK:
				by = character.ring_out_killer()
			explode(by, character)
			return


## 桶子剛好掉在人身上：把他推到旁邊，推開之前先不擋路。回傳還有沒有人壓在下面。
func _shove_people(delta: float) -> bool:
	var busy := false
	for character in _gm.characters:
		if not character.is_alive() or not character.is_grounded():
			continue
		var need := BARREL_RADIUS + character.solid_radius() - character.flat_distance_to(global_position)
		if need <= 0.0:
			continue
		busy = true
		character.global_position += _spot.push_away_from(character.global_position) * minf(need + 0.01, SHOVE_SPEED * delta)
		character.keep_in_arena()
	return busy


## 飛著（或衝撞的招式）撞到這個桶子。站著、走路貼著不算。
func _hit_by(character: SlimeCharacter) -> bool:
	match character.state:
		SlimeCharacter.State.KNOCKBACK:
			# 剛被打、還停在原地的那幾格，碰撞紀錄是走路時留下的，不算。
			if character.knockback.progress() <= 0.0:
				return false
		SlimeCharacter.State.SKILL:
			if not character.signature.is_threatening() and not character.signature.dizzy:
				return false
		_:
			return false
	for i in character.get_slide_collision_count():
		if character.get_slide_collision(i).get_collider() == _wall:
			return true
	return false


func _on_slash_landed(attacker: SlimeCharacter, center: Vector3, _victims: Array, _kills: int) -> void:
	if _gone:
		return
	var gap := Vector2(center.x - global_position.x, center.z - global_position.z).length() - BARREL_RADIUS
	if gap <= attacker.slash.cast_radius():
		explode(attacker)


## 炸開，算 by 的（他自己與同隊不會受傷）；by 是 null 就誰都炸、不算任何人的。flyer 是撞上來的那個人，飛再高也炸得到。
func explode(by: SlimeCharacter, flyer: SlimeCharacter = null) -> void:
	if _gone:
		return
	_gone = true
	var data := RunData.drop(id)
	var center := global_position
	var knock := Cfg.data.bomb_knockback_distance
	_wall.collision_layer = 0
	_spot.remove_from_group(Hazard.GROUP)
	var victims := DamageSystem.blast(get_tree(), center, data["radius"], data["damage"], knock, by)
	if flyer != null and not flyer in victims and flyer.is_alive() and not flyer.is_invulnerable():
		if by == null:
			flyer.take_bomb_hit(data["damage"], _spot.push_away_from(flyer.global_position))
			victims.append(flyer)
		elif by.is_foe(flyer):
			flyer.receive_hit(by, data["damage"], _spot.push_away_from(flyer.global_position), knock)
			victims.append(flyer)
	_gm.sudden_death.play_blast(center, data["radius"])
	burst.emit(by, victims)
	queue_free()


# ---------- 樣子 ----------

func _build_ring() -> void:
	_ring = GroundRing.new()
	_ring.name = "Ring"
	_ring.position.y = RING_HEIGHT
	_ring.set_radius(PICKUP_RADIUS)
	_ring.set_ring_width(0.12)
	_ring.set_colors(FlatPalette.GOLD, Color(FlatPalette.GOLD, 0.25))
	add_child(_ring)


## 三樣東西在同一個模型檔，名字開頭是哪一樣就留哪幾塊。
func _build_body() -> Node3D:
	var body := (load(MODELS) as PackedScene).instantiate() as Node3D
	body.name = "Body"
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if not part.name.begins_with(id):
			part.free()
			continue
		part.material_override = _paint(part.mesh.surface_get_material(0).resource_name)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return body


static func _paint(color_name: String) -> ShaderMaterial:
	if not _materials.has(color_name):
		assert(COLORS.has(color_name), "沒有這個顏色：%s" % color_name)
		var material := ShaderMaterial.new()
		material.shader = PROP_SHADER
		material.set_shader_parameter(&"albedo", COLORS[color_name][0])
		material.set_shader_parameter(&"gloss", COLORS[color_name][1])
		var outline := ShaderMaterial.new()
		outline.shader = OUTLINE_SHADER
		material.next_pass = outline
		_materials[color_name] = material
	return _materials[color_name]
