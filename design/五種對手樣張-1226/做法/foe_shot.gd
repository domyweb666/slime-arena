extends Node
## 對手樣張：把 foes/<名單>.json 裡的人排成一排，用真的場地拍近照、遊戲鏡頭（有像素濾鏡）、全黑剪影。
## 用法：godot --path . --resolution 1280x720 res://scenes/debug/FoeShot.tscn -- --autotest-foe-shot --list=<名單> --out=<前綴>

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const PROP_SHADER := preload("res://foes/prop.gdshader")

var _gm: GameManager
var _args: Dictionary = {}
var _foes: Array[Node3D] = []


func _ready() -> void:
	for text in OS.get_cmdline_user_args():
		var pair := text.trim_prefix("--").split("=", true, 1)
		_args[pair[0]] = pair[1] if pair.size() > 1 else ""
	assert(_args.has("autotest-foe-shot"))
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	seed(7)
	MatchRules.next = MatchRules.create(4, 6, 16)
	get_tree().change_scene_to_file("res://scenes/main/Main.tscn")
	await _wait(0.2)
	while not get_tree().current_scene is GameManager:
		await get_tree().process_frame
	_gm = get_tree().current_scene as GameManager
	await _wait(0.8)
	_gm.process_mode = Node.PROCESS_MODE_DISABLED
	for character in _gm.characters:
		character.visible = false
	_gm.hud.hide()
	for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if not layer is PixelFilter:
			(layer as CanvasLayer).visible = false
	var filter := _gm.find_children("*", "PixelFilter", true, false)[0] as PixelFilter
	var camera := _gm.camera_rig.camera
	var game_at := camera.global_transform
	var list: Array = JSON.parse_string(FileAccess.get_file_as_string("res://foes/%s.json" % _args["list"]))
	for entry: Dictionary in list:
		_foes.append(_make(entry))
	var out: String = _args["out"]
	# 遊戲鏡頭：俯角與距離照遊戲，看著場中央。
	var back := camera.global_transform.basis.z
	var distance: float = _gm.camera_rig._base_distance
	camera.global_transform = Transform3D(camera.global_transform.basis, Vector3(0, 0.9, 0) + back * distance)
	filter.visible = true
	await _shot(out + "_game")
	filter.visible = false
	await _shot(out + "_plain")
	camera.fov = float(_args.get("fov", "20"))
	var pitch := deg_to_rad(16.0)
	camera.global_transform = Transform3D(Basis(Vector3.RIGHT, -pitch), Vector3(0, 1.1, 0) + Basis(Vector3.RIGHT, -pitch) * Vector3.BACK * float(_args.get("far", "15")))
	await _shot(out + "_close")
	# 剪影：遊戲鏡頭，背景藏起來。
	camera.fov = Cfg.data.camera_fov_deg
	camera.global_transform = Transform3D(game_at.basis, Vector3(0, 0.9, 0) + back * distance)
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color.BLACK
	black.cull_mode = BaseMaterial3D.CULL_DISABLED
	_gm.hide()
	for node in _gm.find_children("*", "Node3D", true, false):
		if node is VisualInstance3D and not node is Light3D:
			(node as Node3D).visible = false
	for foe in _foes:
		for mesh in foe.find_children("*", "MeshInstance3D", true, false):
			(mesh as MeshInstance3D).material_override = black
		foe.get_node(^"DropShadow").visible = false
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("efe6d2")
	camera.environment = env
	await _shot(out + "_black")
	get_tree().quit()


func _make(entry: Dictionary) -> Node3D:
	var holder := Node3D.new()
	get_tree().root.add_child(holder)
	holder.position = Vector3(entry["x"], 0.0, entry.get("z", 0.0))
	var model := _load(entry["model"])
	var size: float = entry.get("scale", 1.0)
	model.scale = Vector3.ONE * size
	model.rotation_degrees.y = entry.get("yaw", 20.0)
	holder.add_child(model)
	var shadow := DropShadow.create(0.6 * size * float(entry.get("wide", 1.0)), 0.7 * size)
	holder.add_child(shadow)
	shadow.name = "DropShadow"
	var elite: bool = entry.get("elite", true)
	var color := Color(entry["color"] as String)
	var body := GladiatorVisual.elite_material(color) if elite else GladiatorVisual.team_material(color)
	var skeleton := model.get_node(^"GladiatorRig/Skeleton3D") as Skeleton3D
	for mesh: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = body
		mesh.layers = FighterLight.LAYER
		if mesh.name in entry.get("hide", []):
			mesh.visible = false
	var player := model.get_node(^"AnimationPlayer") as AnimationPlayer
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.play(entry.get("clip", "idle") as String)
	player.seek(entry.get("at", 0.0), true)
	player.advance(0.0)
	player.active = false
	# 姿勢微調：骨頭 → 在骨架座標裡多轉幾度。
	var turns: Dictionary = entry.get("turn", {})
	for bone: String in turns:
		var index := skeleton.find_bone(bone)
		var at := skeleton.get_bone_global_pose(index)
		var angle: Array = turns[bone]
		at.basis = Basis.from_euler(Vector3(deg_to_rad(angle[0]), deg_to_rad(angle[1]), deg_to_rad(angle[2]))) * at.basis
		var parent := skeleton.get_bone_parent(index)
		skeleton.set_bone_pose(index, skeleton.get_bone_global_pose(parent).affine_inverse() * at)
	for prop: Dictionary in entry.get("props", []):
		var hook := BoneAttachment3D.new()
		skeleton.add_child(hook)
		hook.bone_name = prop["bone"]
		var piece := _load(prop["model"])
		hook.add_child(piece)
		var p: Array = prop.get("pos", [0, 0, 0])
		var r: Array = prop.get("rot", [0, 0, 0])
		piece.position = Vector3(p[0], p[1], p[2])
		piece.rotation_degrees = Vector3(r[0], r[1], r[2])
		piece.scale = Vector3.ONE * float(prop.get("scale", 1.0))
		var paint := ShaderMaterial.new()
		paint.shader = PROP_SHADER
		paint.set_shader_parameter(&"team_color", color)
		for mesh: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
			mesh.material_override = paint
	return holder


func _load(path: String) -> Node3D:
	if path.begins_with("res://assets"):
		return (load(path) as PackedScene).instantiate() as Node3D
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_file(ProjectSettings.globalize_path("res://foes/" + path), state)
	assert(error == OK, "讀不到 " + path)
	return document.generate_scene(state) as Node3D


func _shot(shot_name: String) -> void:
	await _wait(0.4)
	await DrawnFrame.wait(get_tree())
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://foes/out/" + shot_name + ".png"))


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout
