class_name SwordTrail
extends MeshInstance3D
## 刀光：跳斬往下砸的時候，武器尖端掃過的地方拉出一道弧光。尖端那側是亮的窄邊，往握把很快淡到看不見，越舊越窄越淡。
## 「重摔」（正式遊戲用的）以上都有。用加亮的，不會讓後面的東西變灰。
## 每隻角色一個，SlashShow 建；點數固定，不會每幀生新節點。時間跟一般 _process 的 delta 走。

const MAX_POINTS := 14
## 兩個取樣點之間用曲線補成幾段（一幀掃過一大片，直接連會有折角）。
const SMOOTH := 6
## 弧光從武器的哪裡開始（0 = 握把、1 = 尖端）：靠身體那段不畫，才不會蓋到臉和頭盔。
const BLADE_FROM := 0.5
## 長矛只從矛頭開始：整枝都畫會變成一大片白布。
const SPEAR_FROM := 0.76
## 弧光的橫切面：[離尖端多遠（0 = 尖端、1 = 最裡面）, 幾成亮]。
const PROFILE: Array[Vector2] = [Vector2(0.0, 0.7), Vector2(0.2, 0.36), Vector2(0.55, 0.1), Vector2(1.0, 0.0)]
## 尖端那條亮邊半寬是武器長度的幾成（最窄、最寬幾公尺）。一直面向鏡頭，刀面側著的時候也看得到。
const EDGE_WIDTH := 0.075
const EDGE_LIMIT := Vector2(0.075, 0.14)
## 弧光從頭前面經過時淡掉：畫面上離頭這麼近（公尺，照體型放大）剩 HEAD_KEEP，再遠到後面那個數字就是全亮。
const HEAD_CLEAR := Vector2(0.4, 0.8)
const HEAD_KEEP := 0.12
## 亮邊與裡面的顏色（跟砸地的金光同一家）。
const EDGE_COLOR := Color(1.0, 0.93, 0.72)
const INNER_COLOR := Color(1.0, 0.74, 0.32)
## 不是細長刀刃的武器：炸彈不畫，木槌、斧頭淡一點。
const STRENGTH: Dictionary[StringName, float] = {&"bomber": 0.0, &"big": 0.5, &"bull": 0.55}
## 兩手都有刀的。
const TWO_BLADES: Array[StringName] = [&"monkey"]

var _character: SlimeCharacter
var _mesh: ImmediateMesh
var _material: StandardMaterial3D
## 每把刀一條：弧光最裡面那端、尖端（兩把刀的點一起記，所以共用年紀）。
var _inner: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
var _tips: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
var _ages: PackedFloat32Array = PackedFloat32Array()
var _strength := 1.0
var _blades := 1
## 武器現在多長；這一幀鏡頭的方向、頭在哪。
var _length := 1.0
var _look := Vector3.UP
var _head := Vector3.ZERO


func setup(character: SlimeCharacter) -> void:
	_character = character


func _ready() -> void:
	assert(_character != null, "SwordTrail 要先呼叫 setup() 再加進場景")
	name = "SwordTrail_" + _character.name
	top_level = true
	global_transform = Transform3D.IDENTITY
	_mesh = ImmediateMesh.new()
	mesh = _mesh
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_material.vertex_color_is_srgb = true
	_material.vertex_color_use_as_albedo = true
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16.0
	var who: StringName = _character.kind.id if _character.kind != null else StringName(_character.elite_id)
	_strength = STRENGTH.get(who, 1.0)
	_blades = 2 if who in TWO_BLADES else 1


func _process(delta: float) -> void:
	if not is_instance_valid(_character):
		queue_free()
		return
	var frozen := _character.hit_stop.is_active()
	if _strength > 0.0 and _swinging() and not frozen:
		_add_point()
	if _ages.is_empty():
		return
	if not frozen:
		for i in _ages.size():
			_ages[i] += delta
		while not _ages.is_empty() and _ages[0] >= SlashStyle.SWORD_TRAIL_LIFE:
			_drop_oldest()
	_rebuild()


func _add_point() -> void:
	var line := _character.visual.sword_line()
	_length = line[0].distance_to(line[1])
	var from := SPEAR_FROM if _character.foe_kind == &"lancer" or _character.elite_id == "spear" else BLADE_FROM
	_inner[0].append(line[0].lerp(line[1], from))
	_tips[0].append(line[1])
	if _blades > 1:
		# 左手那把跟右手的一樣長。
		var skeleton := _skeleton()
		var grip := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(&"handslot.l"))
		var tip := grip.origin + grip.basis.y.normalized() * line[0].distance_to(line[1])
		_inner[1].append(grip.origin.lerp(tip, from))
		_tips[1].append(tip)
	_ages.append(0.0)
	if _ages.size() > MAX_POINTS:
		_drop_oldest()


func _drop_oldest() -> void:
	for blade in _blades:
		_inner[blade].remove_at(0)
		_tips[blade].remove_at(0)
	_ages.remove_at(0)


## 現在有幾個點（測試與截圖用）。
func point_count() -> int:
	return _ages.size()


## 正在往下砸。
func _swinging() -> bool:
	var slash := _character.slash
	return (
		SlashStyle.heavy() and slash.is_heavy_cast()
		and _character.state == SlimeCharacter.State.AIRBORNE and slash.air_phase() == 2
	)


func _rebuild() -> void:
	_mesh.clear_surfaces()
	if _ages.size() < 2:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var skeleton := _skeleton()
	_look = camera.global_basis.z
	_head = skeleton.global_transform * (skeleton.get_bone_global_pose(skeleton.find_bone(&"head")) * Vector3(0.0, 0.25, 0.0))
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in _blades:
		_add_arc(_inner[blade], _tips[blade])
	_mesh.surface_end()


func _skeleton() -> Skeleton3D:
	return _character.visual.ragdoll().get_parent().find_child("Skeleton3D", true, false) as Skeleton3D


## 這個位置在畫面上離頭多近：越近越淡。
func _clear_of_head(at: Vector3) -> float:
	var away := (at - _head).slide(_look).length() / _character.visual.grow_scale()
	return lerpf(HEAD_KEEP, 1.0, smoothstep(HEAD_CLEAR.x, HEAD_CLEAR.y, away))


## 一條弧光：照時間切成一排一排，每排先是面向鏡頭的亮邊（外、中、內），再照 PROFILE 從尖端排到裡面。
func _add_arc(inner: PackedVector3Array, tips: PackedVector3Array) -> void:
	var edge := clampf(_length * EDGE_WIDTH, EDGE_LIMIT.x, EDGE_LIMIT.y)
	var last_spots := PackedVector3Array()
	var last_colors := PackedColorArray()
	for row in (_ages.size() - 1) * SMOOTH + 1:
		@warning_ignore("integer_division")
		var i := mini(row / SMOOTH, _ages.size() - 2)
		var t := float(row - i * SMOOTH) / SMOOTH
		var fresh := 1.0 - clampf(lerpf(_ages[i], _ages[i + 1], t) / SlashStyle.SWORD_TRAIL_LIFE, 0.0, 1.0)
		var tip := _smooth_point(tips, i, t)
		var inside := tip.lerp(_smooth_point(inner, i, t), fresh)
		var along := _smooth_point(tips, i, minf(t + 0.1, 1.0)) - _smooth_point(tips, i, maxf(t - 0.1, 0.0))
		var side := along.cross(_look).normalized() * edge * fresh
		var light := SlashStyle.SWORD_TRAIL_ALPHA * _strength * fresh
		var spots := PackedVector3Array([tip + side, tip, tip - side])
		var bright := Color(EDGE_COLOR, light * _clear_of_head(tip))
		var colors := PackedColorArray([Color(INNER_COLOR, 0.0), bright, Color(INNER_COLOR, 0.0)])
		for cut in PROFILE:
			var spot := tip.lerp(inside, cut.x)
			spots.append(spot)
			colors.append(Color(INNER_COLOR, light * fresh * cut.y * _clear_of_head(spot)))
		if row > 0:
			for k in spots.size() - 1:
				if k == 2:
					continue
				for corner: Array in [[last_spots, last_colors, k], [spots, colors, k], [spots, colors, k + 1], [last_spots, last_colors, k], [spots, colors, k + 1], [last_spots, last_colors, k + 1]]:
					_mesh.surface_set_color(corner[1][corner[2]])
					_mesh.surface_add_vertex(corner[0][corner[2]])
		last_spots = spots
		last_colors = colors


## 第 i 點到第 i+1 點之間的曲線（Catmull-Rom），前後沒有點的那頭照原方向延伸。
static func _smooth_point(points: PackedVector3Array, i: int, t: float) -> Vector3:
	var from := points[i]
	var to := points[i + 1]
	var before := points[i - 1] if i > 0 else from * 2.0 - to
	var after := points[i + 2] if i + 2 < points.size() else to * 2.0 - from
	return from.cubic_interpolate(to, before, after, t)
