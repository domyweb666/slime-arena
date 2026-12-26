extends Hazard
## 深坑：場地正中間一個圓洞。人站在地上而且身體中心過了洞邊就掉下去：往下掉、縮小不見、揚塵，然後出局。
## 跳斬飛過去、被打飛經過都沒事，落地才算。剛被人打飛進來的算打飛他的人打倒的（SlimeCharacter.die_in_hazard）。
## 地面是真的挖掉一塊（執行時從場地模型的 Ground 切），所以身體會被洞邊擋住。畫的洞邊就是判定的那一圈。
## 掉下去的那一小段時間他不在 SlimeCharacter.GROUP 裡：打不到、撞不到、電腦也不會盯他。
## 倒在洞上的屍體、飛在外面的盔甲也會滑進去；結算時場上的東西收起來（這個節點被藏起來），地面自己補回去。

const HazardMesh := preload("res://scripts/arena/hazards/hazard_mesh.gd")
const PIT_SHADER := preload("res://shaders/hazard_pit.gdshader")

## 多深（公尺，只是樣子）；坑壁幾段、幾層、凹凸多少。
const DEPTH := 3.2
const WALL_SIDES := 48
const WALL_LAYERS := 7
const WALL_ROUGH := 0.10
## 收邊：一圈彎木條，寬多少、幾根、中間留多寬的縫（弧度）、上面多高（比腳下的影子低）、內側往下多深。
const RIM_WIDTH := 0.36
const RIM_BEAMS := 15
const RIM_GAP := 0.018
const RIM_TOP := 0.022
const RIM_BOTTOM := -0.24
const RIM_COLORS: Array[Color] = [Color("a5764a"), Color("946540"), Color("b28455")]
const GAP_COLOR := Color("2a1a14")
const ROCK_COLOR := Color("7d7061")
const ROCKS := 22
const SEED := 20261227
## 地面挖到木條底下，不會從縫裡看到外面。
const CUT_EXTRA := 0.12

## 掉下去幾秒、掉多深、最後縮到幾成、前面多久滑到洞裡（身體不會卡在洞邊）、滑到離洞邊多遠、邊掉邊倒幾度。
const FALL_TIME := 0.6
const FALL_DEPTH := 2.7
const FALL_END_SCALE := 0.12
const SLIDE_TIME := 0.22
const SLIDE_INSIDE := 0.85
const FALL_TILT_DEG := 65.0
## 被打飛的最後這一段、離地這麼低就算落地了（不然會看到人在洞上滑）。
const SKIM_PROGRESS := 0.5
const SKIM_HEIGHT := 0.15
## 屍體的腰、盔甲低於這個高度才算躺在洞上；掉到多深就停（在坑底下面，看不到）。
const LYING_HEIGHT := 0.55
## 屍體的頭或腳伸到洞邊裡面這麼多就懸空了，整個人滑進去；滑幾秒、過多久才開始往下掉。
const BODY_ENDS: Array[StringName] = [&"head", &"foot.l", &"foot.r"]
const BODY_OVERHANG := 0.15
const BODY_SLIDE_TIME := 0.40
const BODY_DROP_AFTER := 0.18
const SINK_DEPTH := 5.0
const SINK_GRAVITY := 16.0
const DUST := "dust-puff"
const EDGE_DUST_WIDTH := 2.2
const FALL_DUST_WIDTH := 4.2


## 正在掉的一個人。
class Fall:
	extends RefCounted
	var time := 0.0
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	## 上一幀放在哪：被別人搬走了（突然死亡重新站位）就不掉了。
	var at := Vector3.ZERO
	var axis := Vector3.RIGHT
	var mode := Node.PROCESS_MODE_INHERIT


var radius: float = float(RunData.hazard(&"pit")["diameter"]) * 0.5
## 自己掉進去幾次、被人砸進去幾次（測試與模擬用）。
var own_falls := 0
var knocked_falls := 0

var _falling: Dictionary[SlimeCharacter, Fall] = {}
## 已經掉下去、身體藏起來的人。
var _gone: Array[SlimeCharacter] = []
## 正在往下沉的屍體、盔甲沉了幾秒。
var _sinking: Dictionary[Node3D, float] = {}
## 挖過的地面與它原本的網格、挖過的網格。
var _grounds: Array[MeshInstance3D] = []
var _whole: Array[Mesh] = []
var _cut: Array[Mesh] = []


func _ready() -> void:
	# 排在角色後面：角色先擺好屍體，這裡再往下挪。
	process_priority = 100
	_build_hole()
	_build_rim()
	visibility_changed.connect(_on_visibility_changed)


func setup(gm: GameManager) -> void:
	super(gm)
	for node in gm.arena.find_children("Ground", "MeshInstance3D", true, false):
		var ground := node as MeshInstance3D
		_grounds.append(ground)
		_whole.append(ground.mesh)
		_cut.append(HazardMesh.cut_hole(ground, global_position, radius + CUT_EXTRA))
	_on_visibility_changed()
	for character in gm.characters:
		_clip_shadow(character)


func is_deadly_at(point: Vector3, margin: float) -> bool:
	return _flat_offset(point).length() < radius + margin


func push_away_from(point: Vector3) -> Vector3:
	var away := _flat_offset(point)
	return away.normalized() if away.length() > 0.01 else Vector3.RIGHT


func _flat_offset(point: Vector3) -> Vector3:
	return Vector3(point.x - global_position.x, 0.0, point.z - global_position.z)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	for character: SlimeCharacter in _falling.keys():
		_step_fall(character, _falling[character], delta)
	for i in range(_gone.size() - 1, -1, -1):
		# 復活了（一條命以上的玩法）、測試把人叫起來：身體還給他。
		if not is_instance_valid(_gone[i]) or _gone[i].is_alive():
			var back := _gone[i]
			_gone.remove_at(i)
			if is_instance_valid(back):
				_show_body(back)
	if SuddenDeath.is_truce(get_tree()):
		return
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var character := node as SlimeCharacter
		if not character.is_alive():
			_sink_body(character, delta)
		elif _flat_offset(character.global_position).length() < radius and _is_down(character):
			_start_fall(character)


func is_falling(character: SlimeCharacter) -> bool:
	return _falling.has(character)


func _is_down(character: SlimeCharacter) -> bool:
	if character.state == SlimeCharacter.State.KNOCKBACK:
		return character.knockback.progress() > SKIM_PROGRESS and character.visual_height < SKIM_HEIGHT
	return character.is_grounded()


# ---------- 活人掉下去 ----------

func _start_fall(character: SlimeCharacter) -> void:
	character.slash.interrupt()
	if character.signature != null:
		character.signature.interrupt()
	if character.skill != null:
		character.skill.interrupt()
	character.state = SlimeCharacter.State.STUNNED
	character.move_input = Vector2.ZERO
	character.velocity = Vector3.ZERO
	character.visual_height = 0.0
	var fall := Fall.new()
	fall.from = character.global_position
	fall.at = fall.from
	var out := _flat_offset(fall.from)
	fall.to = global_position + out.limit_length(maxf(radius - SLIDE_INSIDE * character.stats.body_scale, 0.0))
	var toward := -out if out.length() > 0.05 else character.facing
	fall.axis = Vector3.UP.cross(toward).normalized()
	fall.mode = character.process_mode
	_falling[character] = fall
	character.process_mode = Node.PROCESS_MODE_DISABLED
	character.remove_from_group(SlimeCharacter.GROUP)
	character.visual.ragdoll().reset()
	SpriteVfx.spawn(self, DUST, to_local(fall.from + out.normalized() * 0.3), EDGE_DUST_WIDTH)
	Sfx.play(&"whoosh", -2.0, 0.6)


func _step_fall(character: SlimeCharacter, fall: Fall, delta: float) -> void:
	if not is_instance_valid(character):
		_falling.erase(character)
		return
	if character.global_position.distance_to(fall.at) > 0.05 or not character.is_alive():
		_stop_fall(character)
		_show_body(character)
		return
	fall.time += delta
	var share := minf(fall.time / FALL_TIME, 1.0)
	fall.at = fall.from.lerp(fall.to, smoothstep(0.0, SLIDE_TIME, fall.time))
	character.global_position = fall.at
	var visual := character.visual
	var size := lerpf(1.0, FALL_END_SCALE, smoothstep(0.35, 1.0, share))
	visual.transform = Transform3D(
		Basis(fall.axis, deg_to_rad(FALL_TILT_DEG) * smoothstep(0.0, 0.7, share)).scaled(Vector3.ONE * size), Vector3.DOWN * FALL_DEPTH * share * share
	)
	if share < 1.0:
		return
	_stop_fall(character)
	visual.hide()
	_gone.append(character)
	SpriteVfx.spawn(self, DUST, to_local(fall.at), FALL_DUST_WIDTH)
	Sfx.play(&"land", -1.0, 0.55)
	if _gm != null:
		_gm.camera_rig.add_shake(Cfg.data.shake_hit * (1.0 if character.is_local_player else Cfg.data.bystander_shake_scale))
		if not _gm.match_manager.is_running():
			return
	if character.ring_out_killer() == null:
		own_falls += 1
	else:
		knocked_falls += 1
	character.die_in_hazard()


func _stop_fall(character: SlimeCharacter) -> void:
	character.process_mode = _falling[character].mode
	character.add_to_group(SlimeCharacter.GROUP)
	_falling.erase(character)


func _show_body(character: SlimeCharacter) -> void:
	character.visual.transform = Transform3D.IDENTITY
	character.visual.show()


# ---------- 屍體與盔甲 ----------

## 倒下的人飛到洞上：身體、掉下來的盔甲一起滑進洞裡。只挪外觀，布娃娃每幀照樣算自己的。
func _sink_body(character: SlimeCharacter, delta: float) -> void:
	var visual := character.visual
	if character in _gone or not visual.is_corpse_shown():
		return
	var body := visual.body_point()
	var height := visual.ragdoll().pelvis().y if visual.ragdoll().is_loose() else character.visual_height
	var model := visual.core().get_node(^"Yaw/Model") as Node3D
	if _sinks(model, body if not _hangs_over(model) else global_position, height, delta):
		var center := (model.get_parent() as Node3D).global_position
		model.global_position = center + _sink_offset(model, body)
		# 影子不能留在原地；復活時外觀自己會再打開。
		(visual.get_node(^"Shadow") as Node3D).hide()
	for piece in visual.loose_armor():
		if _sinks(piece, piece.global_position, piece.global_position.y, delta):
			piece.global_position.y = _sink_offset(piece, piece.global_position).y


## 腰還在外面，頭或腳已經伸到洞上。
func _hangs_over(model: Node3D) -> bool:
	if _sinking.has(model):
		return true
	var skeleton := model.get_node(GladiatorVisual.SKELETON_PATH) as Skeleton3D
	for bone in BODY_ENDS:
		var index := skeleton.find_bone(bone)
		if index < 0:
			index = skeleton.find_bone(String(bone).replace(".", "_"))
		if index >= 0 and _flat_offset(skeleton.global_transform * skeleton.get_bone_global_pose(index).origin).length() < radius - BODY_OVERHANG:
			return true
	return false


func _sinks(thing: Node3D, at: Vector3, height: float, delta: float) -> bool:
	if not _sinking.has(thing):
		if _flat_offset(at).length() > radius - 0.05 or height > LYING_HEIGHT:
			return false
		_sinking[thing] = 0.0
		thing.tree_exiting.connect(func() -> void: _sinking.erase(thing), CONNECT_ONE_SHOT)
	_sinking[thing] += delta
	return true


## 沉了多深，還有往洞中間滑多少（身體比人的半徑長，不滑會插進洞邊的地裡）。
func _sink_offset(thing: Node3D, at: Vector3) -> Vector3:
	var time := _sinking[thing]
	var out := _flat_offset(at)
	var slide := out.limit_length(maxf(radius - 1.2, 0.0)) - out
	var dropping := maxf(time - BODY_DROP_AFTER, 0.0)
	return slide * smoothstep(0.0, BODY_SLIDE_TIME, time) + Vector3.DOWN * minf(SINK_GRAVITY * 0.5 * dropping * dropping, SINK_DEPTH)


# ---------- 樣子 ----------

## 結算台會把場上的東西藏起來：洞補回去，掉下去的人還給他身體。
func _on_visibility_changed() -> void:
	var open := is_visible_in_tree()
	for i in _grounds.size():
		if is_instance_valid(_grounds[i]):
			_grounds[i].mesh = _cut[i] if open else _whole[i]
	if open:
		return
	for character: SlimeCharacter in _falling.keys():
		_stop_fall(character)
		_show_body(character)
	for character in _gone:
		_show_body(character)
	_gone.clear()


## 腳下的影子不畫在洞上。
func _clip_shadow(character: SlimeCharacter) -> void:
	var shadow := character.visual.get_node_or_null(^"Shadow") as MeshInstance3D
	assert(shadow != null, "大劍客外觀底下找不到 Shadow")
	var material := shadow.material_override as ShaderMaterial
	material.shader = HazardMesh.with_hole(material.shader)
	material.set_shader_parameter(&"hole", Vector3(global_position.x, global_position.z, radius))


func _build_hole() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	# 一層一圈的點，凹凸不平；第一圈藏在木條後面。
	var rings: Array[PackedVector3Array] = []
	for layer in WALL_LAYERS + 1:
		var share := float(layer) / WALL_LAYERS
		var ring := PackedVector3Array()
		for i in WALL_SIDES:
			var reach := radius + 0.06 - 0.16 * share + (rng.randf_range(-WALL_ROUGH, WALL_ROUGH) if layer > 0 else 0.0)
			ring.append(Vector3(cos(TAU * i / WALL_SIDES) * reach, -DEPTH * share, sin(TAU * i / WALL_SIDES) * reach))
		rings.append(ring)
	var points := PackedVector3Array()
	for i in WALL_SIDES:
		var j := (i + 1) % WALL_SIDES
		for layer in WALL_LAYERS:
			var a := rings[layer][i]
			var b := rings[layer][j]
			var c := rings[layer + 1][j]
			var d := rings[layer + 1][i]
			points.append_array([a, b, c, a, c, d])
		points.append_array([rings[WALL_LAYERS][i], rings[WALL_LAYERS][j], Vector3.DOWN * (DEPTH + 0.1)])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := ShaderMaterial.new()
	material.shader = PIT_SHADER
	material.set_shader_parameter(&"depth", DEPTH)
	var hole := MeshInstance3D.new()
	hole.name = "Hole"
	hole.mesh = mesh
	hole.material_override = material
	hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hole)


func _build_rim() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var rim := HazardMesh.new()
	rim.ring(radius, radius + RIM_WIDTH + 0.05, 0.004, GAP_COLOR)
	for i in RIM_BEAMS:
		var start := TAU * i / RIM_BEAMS + RIM_GAP
		var end := TAU * (i + 1) / RIM_BEAMS - RIM_GAP
		rim.curved_beam(
			radius, radius + RIM_WIDTH + rng.randf_range(-0.05, 0.05), start, end, RIM_TOP, RIM_BOTTOM,
			RIM_COLORS[i % RIM_COLORS.size()].darkened(rng.randf() * 0.12)
		)
	for i in ROCKS:
		var angle := TAU * (i + rng.randf_range(-0.3, 0.3)) / ROCKS
		var size := rng.randf_range(0.09, 0.2)
		var at := Vector3(cos(angle), 0.0, sin(angle)) * (radius + RIM_WIDTH + 0.08 + rng.randf() * 0.14)
		rim.rock(at, Vector3(size, size * 0.5, size), ROCK_COLOR.lightened(rng.randf_range(-0.1, 0.12)), rng)
	add_child(rim.instance("Rim"))
