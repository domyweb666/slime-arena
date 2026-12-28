class_name SwordTrail
extends MeshInstance3D
## 刀光：跳斬往下砸的時候武器拉出一道殘影（武器掃過的面），很快淡掉。「重摔」（正式遊戲用的）以上都有。
## 每隻角色一個，SlashShow 建；點數固定，不會每幀生新節點。時間跟一般 _process 的 delta 走。

const MAX_POINTS := 14
## 殘影從劍身的哪裡開始（0 = 握把、1 = 劍尖）。
const BLADE_FROM := 0.35
## 長矛只從矛頭開始：整枝都畫會變成一大片白布。
const SPEAR_FROM := 0.76
const COLOR := Color(1.0, 0.95, 0.82)

var _character: SlimeCharacter
var _mesh: ImmediateMesh
var _material: StandardMaterial3D
## 每個點：劍身靠握把那端、劍尖、年紀（秒）。
var _inner: Array[Vector3] = []
var _tips: Array[Vector3] = []
var _ages: PackedFloat32Array = PackedFloat32Array()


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
	_material.vertex_color_use_as_albedo = true
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16.0


func _process(delta: float) -> void:
	if not is_instance_valid(_character):
		queue_free()
		return
	var frozen := _character.hit_stop.is_active()
	if _swinging() and not frozen:
		var line := _character.visual.sword_line()
		if line.size() == 2:
			_inner.append(line[0].lerp(line[1], SPEAR_FROM if _character.foe_kind == &"lancer" or _character.elite_id == "spear" else BLADE_FROM))
			_tips.append(line[1])
			_ages.append(0.0)
			if _ages.size() > MAX_POINTS:
				_inner.remove_at(0)
				_tips.remove_at(0)
				_ages.remove_at(0)
	if _ages.is_empty():
		return
	if not frozen:
		for i in _ages.size():
			_ages[i] += delta
		while not _ages.is_empty() and _ages[0] >= SlashStyle.SWORD_TRAIL_LIFE:
			_inner.remove_at(0)
			_tips.remove_at(0)
			_ages.remove_at(0)
	_rebuild()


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
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in _ages.size():
		var fresh := 1.0 - clampf(_ages[i] / SlashStyle.SWORD_TRAIL_LIFE, 0.0, 1.0)
		var alpha := SlashStyle.SWORD_TRAIL_ALPHA * fresh * fresh
		# 靠握把那邊淡、劍尖那邊濃。
		_mesh.surface_set_color(Color(COLOR, alpha * 0.15))
		_mesh.surface_add_vertex(_inner[i])
		_mesh.surface_set_color(Color(COLOR, alpha))
		_mesh.surface_add_vertex(_tips[i])
	_mesh.surface_end()
