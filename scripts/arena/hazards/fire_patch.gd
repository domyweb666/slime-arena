extends Node3D
## 地上一片火。火盆倒了、「一路放火」那張牌都用這一支：
##   const FirePatch := preload("res://scripts/arena/hazards/fire_patch.gd")
##   FirePatch.light(掛在誰底下, 位置, 半徑, 燒幾秒, 算誰的, 放火的人那一邊怕不怕)
## 站在火裡的人每隔 tick 秒扣 damage 血，剛踩進去的前 grace 秒不扣；人在空中、復活無敵中不扣。
## 被燒倒算 by 打倒的（by 是 null、或燒到 by 自己那一邊，就不算任何人的）。好幾片火疊在一起只算一片，不會加倍扣。
## 數字預設照 RunData.HAZARDS 的 brazier；要改就改 light() 回傳的那個節點的 damage、tick、grace。
## 電腦會把火當成不能踩的地方繞開、落點也不取在火裡（借 Hazard 那一套，跟場上的木桶一樣）。
## 顏色：會燒到本機玩家的是紅邊紅火；本機玩家自己放、燒不到自己的是金邊黃火（紅色只給要躲的東西）。

const GROUP := &"fire_patches"
const CHIPS_PATH := "res://assets/flat/vfx/chips/chips.png"
## 燒完之後火苗多久散光。
const FADE_TIME := 0.45
const RING_HEIGHT := 0.04
const DANGER_EDGE := EliteVfx.RED
const DANGER_FILL := Color(1.0, 0.25, 0.04, 0.34)
const DANGER_FLAME: Array[Color] = [Color(1.0, 0.86, 0.35), Color(1.0, 0.42, 0.08), Color(0.75, 0.08, 0.02, 0.0)]
const OWN_EDGE := FlatPalette.GOLD
const OWN_FILL := Color(1.0, 0.78, 0.2, 0.26)
const OWN_FLAME: Array[Color] = [Color(1.0, 0.98, 0.75), Color(1.0, 0.8, 0.25), Color(0.9, 0.55, 0.1, 0.0)]
## 每平方公尺幾片火苗、最少最多幾片。
const FLAMES_PER_AREA := 3.2
const FLAMES_MIN := 10
const FLAMES_MAX := 56

## 每個人在火裡的狀況：[離下一次扣血還有幾秒, 上一次有火燒到他是第幾幀, 那一幀是哪一片火]。所有的火共用，疊在一起才不會加倍。
static var _heat: Dictionary = {}

var radius := 0.0
var time_left := 0.0
## 算誰的；放火的人那一邊（自己與同隊）踩了不扣。
var by: SlimeCharacter
var spares_owner := false
var damage: int = RunData.hazard(&"brazier")["damage"]
var tick: float = RunData.hazard(&"brazier")["tick"]
var grace: float = RunData.hazard(&"brazier")["grace"]
## 燒到幾個人次（測試與量測用）。
var burns := 0

var _ring: GroundRing
var _flames: CPUParticles3D
var _spot: CrowdBarrelSpot
var _age := 0.0


## 在 at（世界座標）放一片火，掛在 parent 底下。
static func light(parent: Node, at: Vector3, size: float, seconds: float, owner_: SlimeCharacter = null, spares_owner_side := false) -> Node3D:
	assert(parent != null and parent.is_inside_tree(), "火要掛在場景裡的節點底下")
	assert(size > 0.0 and seconds > 0.0, "火的半徑與秒數要大於 0：%.2f、%.2f" % [size, seconds])
	var made = new()
	made.name = "FirePatch"
	made.radius = size
	made.time_left = seconds
	made.by = owner_
	made.spares_owner = spares_owner_side
	parent.add_child(made)
	made.global_position = Vector3(at.x, 0.0, at.z)
	return made


## 這一點現在有沒有火在燒（任何一片）。
static func burning_at(tree: SceneTree, point: Vector3) -> bool:
	for node in tree.get_nodes_in_group(GROUP):
		if node.is_burning() and node.covers(point):
			return true
	return false


## 一撮往上竄的火苗（火盆上那一小撮也用這個）。寬 width 公尺的圓裡冒出來，amount 片，tall 是竄多高的倍數。
static func flames(width: float, amount: int, tall: float, colors: Array[Color]) -> CPUParticles3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	if ResourceLoader.exists(CHIPS_PATH):
		material.albedo_texture = load(CHIPS_PATH) as Texture2D
		material.particles_anim_h_frames = 2
		material.particles_anim_v_frames = 2
		material.particles_anim_loop = false
	else:
		push_error("FirePatch：火苗的圖讀不到：%s，先用方塊頂著" % CHIPS_PATH)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 0.7)
	quad.material = material
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 0.55))
	shrink.add_point(Vector2(0.25, 1.0))
	shrink.add_point(Vector2(1.0, 0.15))
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	ramp.colors = PackedColorArray(colors)
	var particles := CPUParticles3D.new()
	particles.name = "Flames"
	particles.mesh = quad
	particles.amount = amount
	particles.lifetime = 0.6
	particles.randomness = 0.5
	particles.lifetime_randomness = 0.35
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	particles.emission_ring_axis = Vector3.UP
	particles.emission_ring_height = 0.05
	particles.emission_ring_radius = width * 0.5
	particles.emission_ring_inner_radius = 0.0
	particles.direction = Vector3.UP
	particles.spread = 14.0
	particles.gravity = Vector3(0.0, 2.5, 0.0)
	particles.initial_velocity_min = 1.1 * tall
	particles.initial_velocity_max = 2.4 * tall
	particles.angle_min = -25.0
	particles.angle_max = 25.0
	particles.anim_offset_min = 0.0
	particles.anim_offset_max = 1.0
	particles.scale_amount_min = 0.7
	particles.scale_amount_max = 1.5
	particles.scale_amount_curve = shrink
	particles.color_ramp = ramp
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return particles


func _ready() -> void:
	add_to_group(GROUP)
	# 上一場留下來的紀錄（人已經不在了）清掉。
	for character in _heat.keys():
		if not is_instance_valid(character):
			_heat.erase(character)
	# 角色都動完才看，踩進來的那一格才算得準。
	process_priority = 10
	var own := _is_own()
	_ring = GroundRing.new()
	_ring.name = "Ring"
	_ring.position.y = RING_HEIGHT
	_ring.set_radius(radius)
	_ring.set_ring_width(0.07)
	_ring.set_colors(OWN_EDGE if own else DANGER_EDGE, OWN_FILL if own else DANGER_FILL)
	add_child(_ring)
	_flames = flames(radius * 1.8, clampi(roundi(PI * radius * radius * FLAMES_PER_AREA), FLAMES_MIN, FLAMES_MAX), 1.0, OWN_FLAME if own else DANGER_FLAME)
	add_child(_flames)
	_spot = CrowdBarrelSpot.new()
	_spot.name = "Spot"
	_spot.radius = radius
	_spot.add_to_group(Hazard.GROUP)
	add_child(_spot)
	Sfx.play(&"whoosh", -4.0, 0.55)


func is_burning() -> bool:
	return time_left > 0.0


## point 在不在這片火裡（只看 XZ）。
func covers(point: Vector3) -> bool:
	return Vector2(point.x - global_position.x, point.z - global_position.z).length() <= radius


func _process(delta: float) -> void:
	_age += delta
	if time_left <= 0.0:
		return
	time_left -= delta
	# 剛點起來從中間燒開，快燒完時一閃一閃。
	_ring.set_radius(radius * minf(_age / 0.18, 1.0))
	_ring.set_opacity(1.0 if time_left > 1.0 or fmod(time_left * 6.0, 1.0) < 0.6 else 0.45)
	if time_left <= 0.0:
		_go_out()
		return
	# 勝負已分、結算台把場上的東西收起來、突然死亡預告大家停手：火照樣燒完，但不扣血。
	var gm := get_tree().current_scene as GameManager
	if not is_visible_in_tree() or SuddenDeath.is_truce(get_tree()) or (gm != null and gm.match_manager != null and not gm.match_manager.is_running()):
		return
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var character := node as SlimeCharacter
		if not character.is_alive() or character.is_invulnerable() or not character.is_grounded() or not covers(character.global_position):
			continue
		if spares_owner and is_instance_valid(by) and not by.is_foe(character):
			continue
		_heat_up(character, delta)


## 這一幀燒到他：同一幀已經有別片火算過就不再算；上一幀沒被燒到就是剛踩進來，從 grace 開始數。
func _heat_up(character: SlimeCharacter, delta: float) -> void:
	var frame := Engine.get_process_frames()
	var entry: Array = _heat.get(character, [])
	if entry.is_empty() or frame - int(entry[1]) > 1:
		entry = [grace, frame, get_instance_id()]
		_heat[character] = entry
	elif int(entry[1]) == frame and int(entry[2]) != get_instance_id():
		return
	entry[1] = frame
	entry[2] = get_instance_id()
	entry[0] = float(entry[0]) - delta
	if float(entry[0]) > 0.0:
		return
	entry[0] = float(entry[0]) + tick
	_burn(character)


func _burn(character: SlimeCharacter) -> void:
	burns += 1
	var away := character.global_position - global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.05 else character.facing
	var attacker := by if is_instance_valid(by) and by.is_foe(character) else null
	if attacker != null:
		character.receive_light_hit(attacker, damage, away)
	elif damage >= character.health.hp:
		character.die_in_hazard()
	else:
		character.health.take_damage(damage)
		character.visual.flash()
		GameEvents.zone_burned.emit(character, damage)


func _go_out() -> void:
	time_left = 0.0
	_flames.emitting = false
	_spot.remove_from_group(Hazard.GROUP)
	var tween := create_tween()
	tween.tween_method(_ring.set_opacity, 0.45, 0.0, FADE_TIME)
	tween.tween_interval(_flames.lifetime)
	tween.tween_callback(queue_free)


## 本機玩家自己放、燒不到自己的火：不用紅色。
func _is_own() -> bool:
	return spares_owner and is_instance_valid(by) and by.is_local_player
