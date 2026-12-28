extends "res://scripts/debug/gladiator_bake.gd"
## 烘鐵牆、陀螺、網手的地圖頭像與殘影。gladiator_bake.gd 的 FACE_VIEWS 沒有這三個人，烘頭像會停，所以取景寫在這裡；其他都借它的。
## sh .autotest/onelife-rules/g.sh icons 120 "res://tools/art/leaders_v2/Icons.tscn" -- --bake [--who=crack,triple]（要開視窗；沒寫 --who 就全部重烘）
## 加一個人：WHO 加一格 [鏡頭裝幾公尺高, 對著 head 骨頭上面幾公尺, 往旁邊幾公尺, 鏡頭比臉高幾公尺, 身體轉幾度, 底色, 存到哪, 邊長（0＝160 的圓）]。

const WHO: Dictionary[StringName, Array] = {
	&"wall": [2.1, 0.0, 0.0, 1.9, 20.0, Color("0a7ade"), "res://assets/gladiator/elite/icons/wall.png", 512],
	&"spear": [2.1, 0.12, 0.0, 1.9, -16.0, Color("12c4cf"), "res://assets/gladiator/elite/icons/spear.png", 512],
	&"champion": [2.1, 0.12, 0.0, 1.9, 20.0, Color("7a2bd0"), "res://assets/gladiator/elite/icons/champion.png", 512],
	&"spin": [1.75, 0.34, 0.0, 1.9, 20.0, Color("ff4fb4"), "res://assets/foes/icons/spin.png", 0],
	&"net": [1.75, 0.30, 0.0, 1.9, 20.0, Color("12c4cf"), "res://assets/foes/icons/net.png", 0],
	&"crack": [2.5, 0.15, 0.0, 1.9, 20.0, Color("ff7a1a"), "res://assets/gladiator/elite/icons/crack.png", 512],
	&"triple": [2.5, 0.45, 0.0, 1.9, 20.0, Color("ff9a1f"), "res://assets/gladiator/elite/icons/triple.png", 512],
}


func _run() -> void:
	var who: Array = WHO.keys()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--who="):
			who = Array(arg.trim_prefix("--who=").split(",")).map(func(id: String) -> StringName: return StringName(id))
	for look: StringName in who:
		for i in POSES.size():
			await _bake_pose(FoeLook.ghost_path(look, i == 1), POSES[i][1], POSES[i][2], FoeLook.model(look + "_v2"))
		await _face(look)
	get_tree().quit(1 if _failed else 0)


func _face(look: StringName) -> void:
	var view: Array = WHO[look]
	var viewport := SubViewport.new()
	viewport.size = Vector2i.ONE * (view[7] if view[7] > 0 else AVATAR_SIZE)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var model := _pose_model(viewport, &"idle", 0.0, FoeLook.model(look + "_v2"))
	model.rotation_degrees.y = view[4]
	var paint := FoeLook.current_material(look, view[5])
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = FoeLook.smooth(paint) if FoeLook.is_smooth(mesh) else paint
		mesh.visible = view[7] > 0 or not mesh.name in [&"Sword", &"Sword_L", &"Net"]
	var skeleton := model.get_node(GladiatorVisual.SKELETON_PATH) as Skeleton3D
	var at := skeleton.get_bone_global_pose(skeleton.find_bone(&"head")).origin + Vector3(view[2], view[1], 0.0)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = view[0]
	viewport.add_child(camera)
	camera.look_at_from_position(at + Vector3(0.0, view[3], 3.6), at)
	for i in 4:
		await get_tree().process_frame
	await DrawnFrame.wait(get_tree())
	var picture := viewport.get_texture().get_image()
	picture.convert(Image.FORMAT_RGBA8)
	if view[7] == 0:
		var head := picture
		picture = _disc(view[5])
		picture.blend_rect(head, Rect2i(0, 0, AVATAR_SIZE, AVATAR_SIZE), Vector2i.ZERO)
		_clip_to_circle(picture)
	_report(picture.save_png(view[6]), view[6])
	viewport.queue_free()
