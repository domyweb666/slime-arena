extends Node3D
## 地上一片火。火盆倒了、「一路放火」那張牌都用這一支：
##   const FirePatch := preload("res://scripts/arena/hazards/fire_patch.gd")
##   FirePatch.light(掛在誰底下, 位置, 半徑, 燒幾秒, 算誰的, 放火的人那一邊怕不怕)
## 站在火裡的人每隔 tick 秒扣 damage 血，剛踩進去的前 grace 秒不扣；人在空中、復活無敵中不扣。
## 被燒倒算 by 打倒的（by 是 null、或燒到 by 自己那一邊，就不算任何人的）。好幾片火疊在一起只算一片，不會加倍扣。
## 數字預設照 RunData.HAZARDS 的 brazier；要改就改 light() 回傳的那個節點的 damage、tick、grace。
## 電腦會把火當成不能踩的地方繞開、落點也不取在火裡（借 Hazard 那一套，跟場上的木桶一樣）。
## 樣子：地上一整片填滿的橘色（沒有邊線，跟對手落點的紅圈分得開），上面站著幾撮會動的火苗（跟場邊火把同一支著色器）。
## 顏色：會燒到本機玩家的是橘紅的火；本機玩家自己放、燒不到自己的是金邊黃火（紅色只給要躲的東西）。

const GROUP := &"fire_patches"
## 火苗跟場邊的火把同一套：一片面向鏡頭的光，火舌用雜訊往上捲（assets/arena/arena_loader.gd 的 _light_fire）。
const FLAME_SHADER := preload("res://shaders/style2/fire.gdshader")
const FLAME_NOISE := "res://assets/arena/style2/dirt.png"
## 自己放的火：把那支著色器裡火舌的三個顏色換成偏金黃的（直接從原本那支改出來，原本的改了這裡會跟著改）。
const FLAME_COLORS := "vec3 flame = vec3(1.0, 0.20, 0.03) * smoothstep(0.02, 0.35, heat) + vec3(0.6, 0.62, 0.08) * smoothstep(0.28, 0.65, heat) + vec3(0.2, 0.5, 0.55) * smoothstep(0.62, 1.0, heat);"
const OWN_FLAME_COLORS := "vec3 flame = vec3(1.0, 0.58, 0.02) * smoothstep(0.02, 0.35, heat) + vec3(0.42, 0.36, 0.12) * smoothstep(0.28, 0.65, heat) + vec3(0.2, 0.3, 0.45) * smoothstep(0.62, 1.0, heat);"
## 火苗的材質一共只有這幾個（每個晃的節奏不一樣），所有的火共用，不會每放一片火就多幾個。
const FLAME_SEEDS := 4
## 燒完之後火苗多久縮掉。
const FADE_TIME := 0.45
const RING_HEIGHT := 0.04
const DANGER_FILL := Color(1.0, 0.36, 0.03, 0.62)
const OWN_EDGE := FlatPalette.GOLD
const OWN_FILL := Color(1.0, 0.78, 0.2, 0.42)
## 一片火幾撮火苗：每平方公尺幾撮、最少最多幾撮（手機上每撮是一片半透明的大面，不能多）。
const FLAMES_PER_AREA := 0.6
const FLAMES_MIN := 3
const FLAMES_MAX := 10
## 火苗多高：半徑的幾倍，最矮最高幾公尺；每撮再照這個範圍有高有矮。
const FLAME_TALL_RATIO := 0.95
const FLAME_TALL_MIN := 1.1
const FLAME_TALL_MAX := 2.1
const FLAME_TALL_SPREAD := Vector2(0.75, 1.15)
## 火苗最遠站到半徑的幾成（再外面火舌會伸出那一片地）。
const FLAME_REACH := 0.78

## 每個人在火裡的狀況：[離下一次扣血還有幾秒, 上一次有火燒到他是第幾幀, 那一幀是哪一片火]。所有的火共用，疊在一起才不會加倍。
static var _heat: Dictionary = {}
static var _flame_materials: Dictionary[String, ShaderMaterial] = {}
static var _own_flame_shader: Shader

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
var _flames: Node3D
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


## 一撮往上竄的火苗（火盆上那一撮也用這個）：tall 公尺高，腳在節點的原點。own 是本機玩家自己放的（偏金黃）。
## which 選第幾個材質（晃的節奏不一樣），隨便給，會自己繞回來。
static func flame(tall: float, own := false, which := 0) -> MeshInstance3D:
	assert(tall > 0.0, "火苗的高度要大於 0：%.2f" % tall)
	var quad := QuadMesh.new()
	quad.size = Vector2(tall, tall) * 1.35
	quad.center_offset = Vector3(0.0, quad.size.y * 0.3, 0.0)
	var made := MeshInstance3D.new()
	made.name = "Flame"
	made.mesh = quad
	made.material_override = _flame_material(own, posmod(which, FLAME_SEEDS))
	made.extra_cull_margin = quad.size.y
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return made


static func _flame_material(own: bool, which: int) -> ShaderMaterial:
	var key := "%s%d" % ["own" if own else "danger", which]
	if not _flame_materials.has(key):
		assert(ResourceLoader.exists(FLAME_NOISE), "FirePatch：火苗的雜訊圖讀不到：%s" % FLAME_NOISE)
		var material := ShaderMaterial.new()
		material.shader = _own_shader() if own else FLAME_SHADER
		material.set_shader_parameter(&"noise_tex", load(FLAME_NOISE))
		material.set_shader_parameter(&"seed", 1.7 * which + (0.9 if own else 0.0))
		_flame_materials[key] = material
	return _flame_materials[key]


static func _own_shader() -> Shader:
	if _own_flame_shader == null:
		_own_flame_shader = Shader.new()
		_own_flame_shader.code = FLAME_SHADER.code.replace(FLAME_COLORS, OWN_FLAME_COLORS)
		assert(_own_flame_shader.code != FLAME_SHADER.code, "火的著色器裡找不到火舌顏色那一行，自己放的火換不了顏色")
	return _own_flame_shader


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
	# 會燒到人的那一種沒有邊線，整片填滿：紅色的圈線留給「對手要砸下來」的預告。
	_ring.set_ring_width(0.07 if own else 0.0)
	_ring.set_colors(OWN_EDGE, OWN_FILL if own else DANGER_FILL)
	add_child(_ring)
	_flames = Node3D.new()
	_flames.name = "Flames"
	add_child(_flames)
	# 火苗照向日葵的排法從中間往外擺，整片都有、不會擠在一起；高矮照位置錯開。
	var count := clampi(roundi(PI * radius * radius * FLAMES_PER_AREA), FLAMES_MIN, FLAMES_MAX)
	var tall := clampf(radius * FLAME_TALL_RATIO, FLAME_TALL_MIN, FLAME_TALL_MAX)
	for i in count:
		var out := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4) * (radius * FLAME_REACH * sqrt((i + 0.5) / count))
		var one := flame(tall * lerpf(FLAME_TALL_SPREAD.y, FLAME_TALL_SPREAD.x, fposmod(i * 0.618, 1.0)), own, i)
		one.position = out
		_flames.add_child(one)
	_flames.scale = Vector3.ONE * 0.01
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
	_flames.scale = Vector3.ONE * clampf(_age / 0.18, 0.01, 1.0)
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
	_spot.remove_from_group(Hazard.GROUP)
	var tween := create_tween()
	tween.tween_method(_ring.set_opacity, 0.45, 0.0, FADE_TIME)
	tween.parallel().tween_property(_flames, ^"scale", Vector3(1.0, 0.01, 1.0), FADE_TIME)
	tween.tween_callback(queue_free)


## 本機玩家自己放、燒不到自己的火：不用紅色。
func _is_own() -> bool:
	return spares_owner and is_instance_valid(by) and by.is_local_player
