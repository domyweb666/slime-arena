extends "res://design/裝備系統樣張-1228/gear_puppet.gd"
## 會換頭的素體：每人一份臉跟膚色不同的素體，再掛自己的頭髮鬍子。角色頭表.json 決定誰用哪顆頭、盔要怎麼配合。

const HERE := "res://design/頭部樣張-1228/"
const HAND := ["右手", "左前臂"]
static var _table := {}

var helm: Array[Node3D] = []
var far_gear: Array[Node3D] = []
var flesh: MeshInstance3D
var _who := ""


func wear(who: String) -> void:
	if _table.is_empty():
		_table = JSON.parse_string(FileAccess.get_file_as_string(HERE + "角色頭表.json"))
	_who = who
	super(who)
	flesh = body.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool: return m.skin != null and not m.name in _meshes)[0]
	var before := _faces
	for one: String in _table[who]["頭零件"]:
		var paint := flesh.material_override
		if one.begins_with("face_"):
			paint = paint.duplicate()
			paint.next_pass = null
		_hang(one, &"Head", paint)
	print("[head] %s 頭上多 %d 面" % [who, _faces - before])


func set_up(glb: String) -> void:
	var mine: String = _table[_who]["素體"]
	super(glb if mine.is_empty() else HERE + mine)


func _hang(mesh: String, where: StringName, paint: Material) -> void:
	super(mesh, where, paint)
	var piece := body.find_child(mesh, true, false) as MeshInstance3D
	var row: Dictionary = _table[_who]
	if mesh in row["盔"]:
		var wide: float = row["盔放寬"]
		var fit := Transform3D(Basis.from_scale(Vector3(wide, row["盔放高"], wide)), Vector3.ZERO)
		var pin := Vector3(0, 0.9, 0)
		fit.origin = pin - fit.basis * pin + Vector3(0, row["盔上移"], row["盔往前"])
		piece.transform = piece.transform * fit
		helm.append(piece)
	elif String(where) in HAND or mesh in ["barrel", "sling", "cape", "cape_roll"]:
		far_gear.append(piece)


## 0＝光頭跟身體，1＝加頭盔與身上的布，2＝全部穿好。
func undress(level: int) -> void:
	for one: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if one == flesh or one.name.begins_with("hair_") or one.name.begins_with("face_"):
			continue
		one.visible = level == 2 or (level == 1 and not one in far_gear)


func _load_gear() -> void:
	super()
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_file(ProjectSettings.globalize_path(HERE + "頭部零件.glb"), state)
	assert(error == OK, "讀不到頭部零件.glb")
	var scene := document.generate_scene(state)
	for one: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		_meshes[String(one.name)] = one.mesh
	scene.free()
