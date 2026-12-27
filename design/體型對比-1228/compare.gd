extends "res://design/裝備系統樣張-1228/look.gd"
## Tripo 生的身體（左）跟我們捏的（右）放在同一個競技場比，存到 .autotest/tricmp/。
## sh .autotest/onelife-rules/g.sh tricmp 90 "res://design/體型對比-1228/Compare.tscn" --audio-driver Dummy --resolution 1920x1080 -- --autotest-compare

const Shape := preload("res://design/體型樣張-1228/shape_puppet.gd")
const HERE := "res://design/體型對比-1228/"
const DIR := "res://.autotest/tricmp/"
const WHO := {"大塊頭": "big", "瘦猴": "monkey", "瘋牛": "bull"}
const SPOT := Vector3(3.0, 0, 5.6)
var meshes := {}


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	await _open()
	var theirs := {}
	var mine := {}
	var notes := {}
	for who: String in WHO:
		var one := Shape.new()
		gm.add_child(one)
		one._meshes = meshes
		one.wear(who)
		one.visible = false
		mine[who] = one
		var tall := _tall(one._flesh().mesh) * one.scale.x * float(Shape.SIZE)
		theirs[who] = _tripo(WHO[who], tall)
		notes[who] = tall
	for who: String in WHO:
		var a: Node3D = theirs[who]
		var b: Node3D = mine[who]
		var tall: float = notes[who]
		_rest_pose(b)
		for part in 2:
			for pair: Array in [["t", a], ["m", b]]:
				var one: Node3D = pair[1]
				one.visible = true
				one.position = SPOT
				one.rotation_degrees.y = 180.0 * part
				_look(SPOT + Vector3(0, tall * 0.42, 0), tall * 1.55)
				await _shot("%s_%s_%d" % [WHO[who], pair[0], part])
				if part == 0:
					_look(SPOT + Vector3(0, tall * 0.80, 0), tall * 0.74)
					eye.rotation_degrees.x = -14.0
					eye.position = SPOT + Vector3(0, tall * 0.80, 0) + eye.basis.z * (tall * 0.37 / tan(deg_to_rad(4.5)))
					await _shot("%s_%s_face" % [WHO[who], pair[0]])
				one.visible = false
	var x := {"大塊頭": -4.0, "瘋牛": 0.0, "瘦猴": 3.7}
	for who: String in WHO:
		for pair: Array in [[theirs[who], 0.6], [mine[who], 4.8]]:
			var one: Node3D = pair[0]
			one.visible = true
			one.position = Vector3(x[who], 0, pair[1])
			one.rotation_degrees.y = 0.0
	eye.current = false
	gm.camera_rig.snap_to_target()
	for camera: Camera3D in gm.camera_rig.find_children("*", "Camera3D", true, false):
		camera.current = true
	await _shot("game")
	get_tree().quit()


func _tall(mesh: Mesh) -> float:
	var box := mesh.get_aabb()
	return box.size.y


## 沒有綁骨架的 Tripo 模型：腳底貼地、縮放到同高，用同一套厚塗材質。
func _tripo(file: String, tall: float) -> Node3D:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_file(ProjectSettings.globalize_path(HERE + "tripo/img_" + file + ".glb"), state)
	assert(error == OK, "讀不到 " + file)
	var model := document.generate_scene(state) as Node3D
	var root := Node3D.new()
	gm.add_child(root)
	root.add_child(model)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var box := mesh.mesh.get_aabb()
		var paint := GladiatorVisual.team_material(Color.WHITE)
		paint.set_shader_parameter(&"base_tex", (mesh.get_active_material(0) as BaseMaterial3D).albedo_texture)
		paint.set_shader_parameter(&"mask_tex", ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_RGB8)))
		mesh.material_override = paint
		mesh.layers = FighterLight.LAYER
		var k := tall / box.size.y
		model.transform = Transform3D(Shape.TURN.scaled(Vector3.ONE * k), Vector3(0, -box.position.y * k, 0))
		print("[cmp] %s 高 %.2f" % [file, tall])
	root.add_child(DropShadow.create(0.6, 0.66))
	root.visible = false
	return root


## 跟 Tripo 一樣手張開站著，不拿武器。
func _rest_pose(one: Node3D) -> void:
	one.body.reset_bone_poses()
	var model := one.body.get_parent() as Node3D
	while model.get_parent() != one:
		model = model.get_parent() as Node3D
	model.position.y = 0.0
	for piece: Node3D in one._weapon.values():
		piece.visible = false
	if one._snort != null:
		one._snort.visible = false


func _shot(n: String) -> void:
	await DrawnFrame.wait(get_tree())
	await DrawnFrame.wait(get_tree())
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(DIR + n + ".png"))
