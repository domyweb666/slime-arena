extends Node3D
## 裝備驗收：在 Godot 裡把六件裝備、新手外觀、十種隊伍色擺出來，檢查掛點、蒙皮、動作長度，再各拍一張圖。
## 只給美術驗收用，遊戲不會載入。
## godot --path . --resolution 2532x1170 res://tools/art/gladiator/gear_test.tscn -- --out=<資料夾>

const DIR := "res://assets/gladiator/"
const LENGTHS := {
	&"idle": 2.0, &"run": 0.6667, &"attack_1": 0.5, &"attack_2": 0.5, &"attack_3": 0.6667, &"leap_start": 0.2,
	&"leap_air": 0.4, &"leap_slam": 0.6, &"hit": 0.3333, &"death": 1.2, &"victory": 2.0,
}
const TEAMS: Array[Color] = [ # 跟 scripts/art/team_palette.gd 同一組
	Color("2ecc40"), Color("d7191c"), Color("1f5fe0"), Color("ff7a00"), Color("8e2fd0"),
	Color("f7f4ee"), Color("26262e"), Color("12c4cf"), Color("ff4fa8"), Color("1d5c3a"),
]
const ROOKIE := {"sword": "", "helmet": "none", "armor": "pauldron_rookie"}

var _failed := 0
var _camera := Camera3D.new()


func _ready() -> void:
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	_stage()
	var made: Array[Node3D] = []

	# 一、每個部位換一件，站著、砍、跳
	var sets: Array[Dictionary] = [
		ROOKIE, {}, {"sword": "sword_heavy"}, {"sword": "sword_swift"}, {"helmet": "helmet_wall"}, {"helmet": "helmet_wing"},
		{"armor": "armor_plate"}, {"armor": "armor_light"},
		{"sword": "sword_heavy", "helmet": "helmet_wall", "armor": "armor_plate"},
		{"sword": "sword_swift", "helmet": "helmet_wing", "armor": "armor_light"},
	]
	var poses := [[&"idle", 0.0, 20.0], [&"attack_1", 0.21, 150.0], [&"leap_air", 0.1, -40.0]]
	for row in poses.size():
		for i in sets.size():
			var body := make(TEAMS[0], sets[i])
			body.position = Vector3((i - 4.5) * 3.0, 0.0, (row - 1) * 4.2)
			body.rotation_degrees.y = poses[row][2]
			pose(body, poses[row][0], poses[row][1])
			made.append(body)
	await _shot(out, "godot_換裝備", 15.0)
	_check(made[0], made[1], made[8], made[9])
	for body in made:
		body.queue_free()
	made.clear()

	# 二、十個人十種隊伍色混戰
	var clips := [&"idle", &"run", &"attack_1", &"attack_2", &"attack_3", &"leap_air", &"leap_slam", &"hit", &"run", &"death"]
	for i in 10:
		var body := make(TEAMS[i], sets[[1, 8, 9, 6, 7, 2, 3, 4, 5, 0][i]])
		var angle := TAU * i / 10.0
		body.position = Vector3(cos(angle) * (4.6 if i % 2 == 0 else 2.6), 0.0, sin(angle) * (3.6 if i % 2 == 0 else 2.0))
		body.rotation.y = -angle - PI / 2.0
		pose(body, clips[i], 0.2 if clips[i] != &"death" else 1.2)
	await _shot(out, "godot_十人混戰隊伍色", 15.0)
	print("GEAR_TEST ", "OK" if _failed == 0 else "FAILED %d" % _failed)
	get_tree().quit(_failed)


## 做一個人。gear 的鍵：sword、helmet、armor；沒給就穿原本的，helmet 給 "none" 就是光頭。
func make(team: Color, gear: Dictionary) -> Node3D:
	var body := (load(DIR + "gladiator.glb") as PackedScene).instantiate() as Node3D
	add_child(body)
	var skeleton := body.get_node("GladiatorRig/Skeleton3D") as Skeleton3D
	paint(body, DIR + "gladiator", team)
	var sword: String = gear.get("sword", "")
	if sword != "":
		skeleton.get_node("Sword").visible = false
		_hang(skeleton, sword, "handslot.r", team)
	var helmet: String = gear.get("helmet", "")
	if helmet != "":
		skeleton.get_node("Helmet").visible = false
		if helmet != "none":
			_hang(skeleton, helmet, "head", team)
	var armor: String = gear.get("armor", "")
	if armor != "":
		skeleton.get_node("Pauldron_L").visible = false
		skeleton.get_node("Pauldron_R").visible = false
		_wear(skeleton, armor, team)
	return body


## 大劍、頭盔：整件掛在一根骨頭上。
func _hang(skeleton: Skeleton3D, gear: String, bone: String, team: Color) -> void:
	var hook := BoneAttachment3D.new()
	hook.name = gear
	skeleton.add_child(hook)
	hook.bone_name = _bone(skeleton, bone)
	var item := (load(DIR + "gear/%s.glb" % gear) as PackedScene).instantiate() as Node3D
	hook.add_child(item)
	paint(item, DIR + "gear/gear", team)


## 護甲：把蒙皮網格搬到身體的骨架底下，骨頭照名字對。
func _wear(skeleton: Skeleton3D, gear: String, team: Color) -> void:
	var item := (load(DIR + "gear/%s.glb" % gear) as PackedScene).instantiate() as Node3D
	paint(item, DIR + "gear/gear", team)
	var mesh := item.find_child(gear, true, false) as MeshInstance3D
	mesh.owner = null
	mesh.get_parent().remove_child(mesh)
	skeleton.add_child(mesh)
	mesh.skeleton = mesh.get_path_to(skeleton)
	item.free()


func paint(node: Node, texture: String, team: Color) -> void:
	var material := ShaderMaterial.new()
	material.shader = load(DIR + "gladiator_team.gdshader")
	material.set_shader_parameter(&"base_tex", load(texture + "_base.png"))
	material.set_shader_parameter(&"mask_tex", load(texture + "_mask.png"))
	material.set_shader_parameter(&"team_color", team)
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = material


func pose(body: Node3D, clip: StringName, time: float) -> void:
	var player := body.get_node("AnimationPlayer") as AnimationPlayer
	player.play(clip)
	player.seek(time, true)
	player.pause()


func _bone(skeleton: Skeleton3D, bone: String) -> String:
	return bone if skeleton.find_bone(bone) >= 0 else bone.replace(".", "_")


func _expect(ok: bool, what: String) -> void:
	print("  ", "ok   " if ok else "FAIL ", what)
	if not ok:
		_failed += 1


func _check(rookie: Node3D, plain: Node3D, heavy: Node3D, light: Node3D) -> void:
	var player := plain.get_node("AnimationPlayer") as AnimationPlayer
	for clip: StringName in LENGTHS:
		_expect(player.has_animation(clip) and absf(player.get_animation(clip).length - LENGTHS[clip]) < 0.002, "動作 %s" % clip)
	var skeleton := plain.get_node("GladiatorRig/Skeleton3D") as Skeleton3D
	_expect(skeleton.get_bone_count() == 29, "骨頭 29 根（%d）" % skeleton.get_bone_count())
	for body: Node3D in [rookie, heavy, light]:
		var bones := body.get_node("GladiatorRig/Skeleton3D") as Skeleton3D
		for mesh: MeshInstance3D in bones.find_children("*", "MeshInstance3D", true, false):
			if mesh.skin == null:
				continue
			var lost := 0
			for i in mesh.skin.get_bind_count():
				var bind := mesh.skin.get_bind_name(i)
				if (bones.find_bone(bind) if bind != &"" else mesh.skin.get_bind_bone(i)) < 0:
					lost += 1
			_expect(lost == 0, "%s 的骨頭都對得上" % mesh.name)
	# 三角形：身體加上看得見的每一件
	for pair: Array in [["新手", rookie], ["原本", plain], ["重裝", heavy], ["輕裝", light]]:
		var total := 0
		for mesh: MeshInstance3D in (pair[1] as Node3D).find_children("*", "MeshInstance3D", true, false):
			if mesh.is_visible_in_tree():
				for s in mesh.mesh.get_surface_count():
					total += mesh.mesh.surface_get_array_index_len(s) / 3
		_expect(total <= 8000, "%s %d 個三角形" % [pair[0], total])
	# 換上去的劍尖要跟原本那把差不多遠
	var hook := heavy.find_child("sword_heavy", true, false) as BoneAttachment3D
	var box := (hook.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).get_aabb()
	_expect(box.end.y > 1.4 and box.end.y < 1.55 and box.position.y < -0.4, "重劍沿 +Y 長 %.2f" % box.end.y)


func _stage() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 40, 0)
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.shadow_enabled = true
	add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color(0.86, 0.68, 0.42)
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.80, 0.86, 1.0)
	world.environment.ambient_light_energy = 0.6
	add_child(world)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	(ground.mesh as PlaneMesh).size = Vector2(120, 120)
	var sand := StandardMaterial3D.new()
	sand.albedo_color = Color(0.86, 0.68, 0.42)
	ground.material_override = sand
	add_child(ground)
	add_child(_camera)


## 跟 scripts/effects/camera_rig.gd 一樣：俯角 55 度、視角 30 度，焦點處畫面高 size 公尺。
func _shot(out: String, title: String, size: float) -> void:
	_camera.fov = 30.0
	_camera.rotation_degrees = Vector3(-55, 0, 0)
	_camera.position = _camera.basis.z * (size * 0.5 / tan(deg_to_rad(15.0))) + Vector3(0, 0, 0.0)
	_camera.make_current()
	for i in 12:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if out != "":
		get_viewport().get_texture().get_image().save_png(out.path_join(title + ".png"))
