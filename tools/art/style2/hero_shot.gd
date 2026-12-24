extends Node3D
## 人物驗收：近看三面、遊戲實際大小、十種隊伍色、六件裝備、跟八個菁英並排。只給美術看圖用，遊戲不會載入。
## godot --path . --resolution 2532x1170 res://tools/art/style2/hero_shot.tscn -- --out=<資料夾>
const DIR := "res://assets/gladiator/"
const TEAMS: Array[Color] = [
	Color("2ecc40"), Color("d7191c"), Color("1f5fe0"), Color("ff7a00"), Color("8e2fd0"),
	Color("f7f4ee"), Color("26262e"), Color("12c4cf"), Color("ff4fa8"), Color("1d5c3a"),
]
const ELITES := ["bull", "net", "spin", "wall", "triple", "crack", "spear", "champion"]
var _camera := Camera3D.new()
var _made: Array[Node3D] = []


func _ready() -> void:
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	var dirt := StandardMaterial3D.new()
	dirt.albedo_texture = load("res://assets/arena/style2/dirt.png")
	dirt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dirt.albedo_color = Color(0.72, 0.72, 0.72)
	dirt.uv1_scale = Vector3(15, 15, 1)
	plane.material = dirt
	ground.mesh = plane
	add_child(ground)
	add_child(_camera)
	_camera.fov = 30.0
	for i in 3:
		_hero(Vector3(-2.0 + 2.0 * i, 0, 0), [0.0, 90.0, 180.0][i], TEAMS[[0, 1, 2][i]], [], true)
	await _shot(out + "/1_近看_正側背.png", 7.2, 32.0)
	for i in 10:
		_hero(Vector3(-4.0 + 2.0 * (i % 5), 0, -1.3 + 2.8 * (i / 5)), 0.0, TEAMS[i], [], true, &"idle" if i < 5 else &"run")
	await _shot(out + "/2_十種隊伍色.png", 11.0, 48.0)
	var sets := [["sword_heavy", "helmet_wall", "armor_plate"], ["sword_swift", "helmet_wing", "armor_light"]]
	for i in 6:
		_hero(Vector3(-4.5 + 1.8 * i, 0, 0), [0.0, 90.0, 180.0][i % 3], TEAMS[0], sets[i / 3], false)
	await _shot(out + "/3_六件裝備.png", 12.5, 32.0)
	for i in 6:
		_hero(Vector3(-4.5 + 1.8 * i, 0, 0), 15.0, TEAMS[1], [sets[i % 2][i / 2]], i / 2 != 1)
	_hero(Vector3(5.9, 0, 0), 15.0, TEAMS[1], [], false)
	await _shot(out + "/4_裝備一件一件.png", 15.0, 38.0)
	for i in 8:
		_elite(ELITES[i], Vector3(-7.0 + 2.0 * i + (1.2 if i > 3 else -1.2), 0, 0), TEAMS[(i + 1) % 10])
	_hero(Vector3(-0.8, 0, 0), 0.0, TEAMS[0], [], true)
	_hero(Vector3(0.8, 0, 0), 0.0, TEAMS[2], sets[1], false)
	await _shot(out + "/5_跟菁英並排.png", 20.0, 36.0)
	for i in 3:
		for j in 5:
			_hero(Vector3(-2.4 + 1.2 * j * 1.6, 0, -2.6 + 2.8 * i), [0.0, 0.0, 180.0][i], TEAMS[j], [], true, [&"attack_1", &"attack_2", &"attack_3"][i], 0.05 + 0.1 * j)
	await _shot(out + "/6_揮劍的腳.png", 12.0, 24.0)
	get_tree().quit()


func _shot(path: String, wide: float, pitch: float) -> void:
	var dist := wide / (2.0 * tan(deg_to_rad(15.0)) * 2532.0 / 1170.0)
	var p := deg_to_rad(pitch)
	_camera.position = Vector3(0, 0.95 + sin(p) * dist, cos(p) * dist)
	_camera.look_at(Vector3(0, 0.95, 0))
	_camera.make_current()
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	for n in _made:
		n.queue_free()
	_made.clear()
	await get_tree().process_frame


func _paint(root: Node, team: Color, shader: String, prefix: String, glow := false) -> void:
	var m := ShaderMaterial.new()
	m.shader = load(shader)
	m.set_shader_parameter("base_tex", load(prefix + "_base.png"))
	m.set_shader_parameter("mask_tex", load(prefix + "_mask.png"))
	if glow:
		m.set_shader_parameter("glow_tex", load(prefix + "_glow.png"))
	m.set_shader_parameter("team_color", team)
	for n: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		n.material_override = m


func _play(body: Node3D, clip: StringName, at: float) -> void:
	var player := body.get_node("AnimationPlayer") as AnimationPlayer
	player.play(clip)
	player.seek(at, true)
	player.pause()


func _hero(at: Vector3, yaw: float, team: Color, gear: Array, helmet: bool, clip := &"idle", time := 0.3) -> void:
	var body := (load(DIR + "gladiator.glb") as PackedScene).instantiate() as Node3D
	add_child(body)
	_made.append(body)
	body.position = at
	body.rotation_degrees.y = yaw
	_paint(body, team, DIR + "gladiator_team.gdshader", DIR + "gladiator")
	var ids: Array[String] = []
	ids.assign(gear)
	if not (ids.is_empty() and helmet):
		for mesh in GearLook.apply(body.get_node("GladiatorRig/Skeleton3D") as Skeleton3D, ids):
			_paint(mesh.get_parent() if mesh.get_parent() is not Skeleton3D else mesh, team, DIR + "gladiator_team.gdshader", DIR + "gear/gear")
			if mesh.get_parent() is Skeleton3D:
				var m := ShaderMaterial.new()
				m.shader = load(DIR + "gladiator_team.gdshader")
				m.set_shader_parameter("base_tex", load(DIR + "gear/gear_base.png"))
				m.set_shader_parameter("mask_tex", load(DIR + "gear/gear_mask.png"))
				m.set_shader_parameter("team_color", team)
				mesh.material_override = m
	_play(body, clip, time)


func _elite(id: String, at: Vector3, team: Color) -> void:
	var body := (load(DIR + "elite/%s.glb" % id) as PackedScene).instantiate() as Node3D
	add_child(body)
	_made.append(body)
	body.position = at
	_paint(body, team, DIR + "elite/elite_team.gdshader", DIR + "elite/elite", true)
	_play(body, &"idle", 0.3)
