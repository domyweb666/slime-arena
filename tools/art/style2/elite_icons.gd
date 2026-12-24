extends Node3D
## 八個菁英的頭像，512×512 透明底。隊伍色一律用中性金色：場上每場配到的顏色不同，頭像不跟著變也不會對不起來。
## 用遊戲裡同一支材質拍，不必重跑 Blender。
## godot --path . --resolution 640x360 res://tools/art/style2/elite_icons.tscn -- --out=<assets/gladiator/elite/icons 的絕對路徑>
const DIR := "res://assets/gladiator/elite/"
const NEUTRAL := Color("c79a45")
## id → 鏡頭看的高度、畫面高（公尺）。頭飾越大的框越大。
const FRAMES := {
	"bull": [2.28, 1.30], "net": [2.02, 1.10], "spin": [2.08, 1.15], "wall": [2.10, 1.20],
	"triple": [2.16, 1.25], "crack": [2.15, 1.25], "spear": [2.16, 1.25], "champion": [2.50, 1.45],
}
const SIZE := 1024


func _ready() -> void:
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	for id: String in FRAMES:
		var view := SubViewport.new()
		view.size = Vector2i(SIZE, SIZE)
		view.transparent_bg = true
		view.own_world_3d = true
		view.msaa_3d = Viewport.MSAA_4X
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(view)
		var body := (load(DIR + id + ".glb") as PackedScene).instantiate() as Node3D
		view.add_child(body)
		body.rotation_degrees.y = 24.0
		var m := ShaderMaterial.new()
		m.shader = load(DIR + "elite_team.gdshader")
		for part: String in ["base", "mask", "glow"]:
			m.set_shader_parameter(part + "_tex", load(DIR + "elite_%s.png" % part))
		m.set_shader_parameter("team_color", NEUTRAL)
		for n: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
			n.material_override = m
			# 頭像只要頭和肩膀，擋住臉的武器與盾牌收起來
			n.visible = not (n.name in [&"Sword", &"Sword_L", &"Shield"])
		var player := body.get_node("AnimationPlayer") as AnimationPlayer
		player.play(&"idle")
		player.seek(0.3, true)
		player.pause()
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = FRAMES[id][1]
		view.add_child(camera)
		var skeleton := body.get_node("GladiatorRig/Skeleton3D") as Skeleton3D
		var head := body.transform * skeleton.get_bone_global_pose(skeleton.find_bone("head")).origin
		var look := Vector3(head.x, head.y + FRAMES[id][1] * 0.10, head.z)
		camera.position = look + Vector3(0, 0.9, 4.0)
		camera.look_at(look)
		camera.make_current()
		await get_tree().create_timer(0.3).timeout
		await RenderingServer.frame_post_draw
		view.get_texture().get_image().save_png(out + "/" + id + ".png")
		view.queue_free()
	get_tree().quit()
