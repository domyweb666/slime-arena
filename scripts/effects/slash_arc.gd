class_name SlashArc
extends MeshInstance3D
## 普攻揮出去的劍光：跟著揮的人走，掃完自己消失。揮的人被定格時一起停住，這一下被打斷就馬上收掉。

const SHADER := preload("res://shaders/slash_arc.gdshader")
const STEPS := 28
const INNER_RATIO := 0.35
## 弧比判定的扇形往兩邊各多幾度。
const EXTRA_ANGLE_DEG := 18.0
## 三下各自：從哪邊掃到哪邊（1 = 右往左，-1 = 左往右）、弧面往側邊歪幾度、離地幾公尺、月牙多厚。
## 第三下是斜劈：歪太多半片會埋進地裡，從上面也只看得到一條線，所以只歪一點、改成厚一倍。
const SIDES: Array[float] = [1.0, -1.0, 1.0]
const ROLLS_DEG: Array[float] = [-8.0, 8.0, -14.0]
const HEIGHTS: Array[float] = [1.0, 1.0, 1.05]
const THICKNESS: Array[float] = [0.42, 0.42, 0.62]
## 打到人之前多久開始掃、掃完整片花幾秒、尾巴收掉花幾秒。
const LEAD := 0.09
const SWEEP_TIME := 0.13
const FADE_TIME := 0.15
const TAIL := 0.75

static var _shared_mesh: ArrayMesh
static var _shared_key := Vector2.ZERO

var _character: SlimeCharacter
var _step := 0
var _material: ShaderMaterial


static func create(character: SlimeCharacter, step: int) -> SlashArc:
	var arc := SlashArc.new()
	arc.name = "SlashArc"
	arc._character = character
	arc._step = step
	return arc


func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = _arc_mesh(_character.stats.attack_range, _character.stats.attack_angle_deg)
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.set_shader_parameter(&"edge_color", FlatPalette.CREAM)
	_material.set_shader_parameter(&"body_color", _character.body_color)
	_material.set_shader_parameter(&"thickness", THICKNESS[_step])
	_material.set_shader_parameter(&"tail", TAIL)
	material_override = _material
	visible = false


func _process(_delta: float) -> void:
	if not is_instance_valid(_character) or not _character.melee.is_attacking() or _character.melee.step != _step:
		queue_free()
		return
	var melee := _character.melee
	var time := melee.swing_time() * melee.speed_scale() - (MeleeAttack.HIT_TIMES[_step] - LEAD)
	if time > SWEEP_TIME + FADE_TIME:
		queue_free()
		return
	visible = time >= 0.0 and _character.visual.is_visible_in_tree()
	_material.set_shader_parameter(&"sweep", time / SWEEP_TIME if time < SWEEP_TIME else 1.0 + (time - SWEEP_TIME) / FADE_TIME * TAIL)
	# 弧的正面是 +Z、從 -X 掃到 +X（人面向 +Z 時右手在 -X）；反手就左右翻過來。
	var turn := Basis(Vector3.UP, atan2(melee.direction.x, melee.direction.z))
	var roll := Basis(Vector3.BACK, deg_to_rad(ROLLS_DEG[_step]))
	global_transform = Transform3D(
		turn * roll * Basis.from_scale(Vector3(SIDES[_step], 1.0, 1.0) * _character.body_scale()),
		_character.global_position + Vector3.UP * (HEIGHTS[_step] * _character.body_scale() + _character.visual_height)
	)


## 平躺的一片弧，全場共用（範圍一樣的人）。
static func _arc_mesh(reach: float, angle_deg: float) -> ArrayMesh:
	var key := Vector2(reach, angle_deg)
	if _shared_mesh != null and _shared_key == key:
		return _shared_mesh
	var half := deg_to_rad(minf(angle_deg * 0.5 + EXTRA_ANGLE_DEG, 175.0))
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in STEPS + 1:
		var along := float(i) / STEPS
		var angle := lerpf(-half, half, along)
		var out := Vector3(sin(angle), 0.0, cos(angle))
		points.append(out * reach * INNER_RATIO)
		points.append(out * reach)
		uvs.append(Vector2(along, 0.0))
		uvs.append(Vector2(along, 1.0))
		if i < STEPS:
			var at := i * 2
			indices.append_array([at, at + 1, at + 2, at + 1, at + 3, at + 2])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	_shared_mesh = ArrayMesh.new()
	_shared_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_shared_key = key
	return _shared_mesh
