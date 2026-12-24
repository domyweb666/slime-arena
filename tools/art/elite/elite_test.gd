extends Node3D
## 菁英驗收：匯入、動作名與長度、骨頭、掛點、隊伍色、發光。只給美術驗收用，遊戲不會載入。
## godot --path . --resolution 1600x900 res://tools/art/elite/elite_test.tscn -- --out=<資料夾>

const DIR := "res://assets/gladiator/elite/"
const BASE := {&"idle": 2.0, &"run": 0.6667, &"attack_1": 0.5, &"attack_2": 0.5, &"attack_3": 0.6667, &"leap_start": 0.2, &"leap_air": 0.4, &"leap_slam": 0.6, &"hit": 0.3333, &"death": 1.2, &"victory": 2.0}
const OWN := {
	"bull": {&"bull_ready": 0.8, &"bull_charge": 0.4667, &"bull_crash": 1.5}, "net": {&"net_throw": 0.6, &"net_pull": 1.0},
	"spin": {&"spin_ready": 0.7, &"spin_loop": 0.5, &"spin_dizzy": 1.5}, "wall": {&"wall_up": 0.3, &"wall_hold": 1.0, &"wall_bash": 0.5},
	"triple": {&"triple_tired": 1.2}, "crack": {&"crack_ready": 0.8, &"crack_slam": 0.4, &"crack_stuck": 1.2},
	"spear": {&"spear_ready": 0.6, &"spear_throw": 0.3, &"spear_pull": 0.5, &"spear_empty": 0.6667, &"spear_empty_idle": 2.0},
	"champion": {&"champion_roar": 1.0, &"champion_wave": 0.6, &"champion_rest": 1.5},
}
const TEAMS := ["d7191c", "1f5fe0", "8e2fd0", "2ecc40", "ff7a00", "12c4cf", "1d5c3a", "ff4fa8"]

var _failed := 0


func _ready() -> void:
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	var i := 0
	for id: String in OWN:
		var body := (load(DIR + id + ".glb") as PackedScene).instantiate() as Node3D
		add_child(body)
		body.position = Vector3((i % 4 - 1.5) * 4.2, 0, -2.4 if i < 4 else 2.4)
		_paint(body, Color(TEAMS[i]), "elite_team")
		_check(id, body)
		var player := body.get_node("AnimationPlayer") as AnimationPlayer
		player.play((OWN[id] as Dictionary).keys()[0])
		player.seek(0.3, true)
		player.pause()
		i += 1
	for item: String in ["net_flying", "net_on_body", "spear_flying"]:
		var node := (load(DIR + item + ".glb") as PackedScene).instantiate() as Node3D
		add_child(node)
		node.position = Vector3(-8.6 + 1.0 * i - 8.0 if item != "spear_flying" else 8.0, 0.4, -2.0 if item != "net_on_body" else 2.2)
		_paint(node, Color.RED, "elite_net" if item.begins_with("net") else "elite_team")
		_expect(node.find_children("*", "MeshInstance3D", true, false).size() == 1, item)
	_expect(get_child(get_child_count() - 1).find_child("rope", true, false) != null, "spear_flying 有繩索接點 rope")
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_color = Color("ffe2b0")
	sun.shadow_enabled = true
	add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("6a4028")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("a0aede")
	world.environment.ambient_light_energy = 0.7
	add_child(world)
	var camera := Camera3D.new()
	add_child(camera)
	camera.fov = 30.0
	camera.rotation_degrees = Vector3(-55, 0, 0)
	camera.position = camera.basis.z * (11.0 * 0.5 / tan(deg_to_rad(15.0))) + Vector3(0, 0.6, 0)
	camera.make_current()
	for f in 12:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if out != "":
		get_viewport().get_texture().get_image().save_png(out.path_join("godot_菁英.png"))
	print("ELITE_TEST ", "OK" if _failed == 0 else "FAILED %d" % _failed)
	get_tree().quit(_failed)


func _paint(node: Node, team: Color, shader: String) -> void:
	var material := ShaderMaterial.new()
	material.shader = load(DIR + shader + ".gdshader")
	for key: String in ["base", "mask", "glow"]:
		material.set_shader_parameter(key + "_tex", load(DIR + "elite_%s.png" % key))
	material.set_shader_parameter(&"team_color", team)
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = material


func _check(id: String, body: Node3D) -> void:
	var player := body.get_node("AnimationPlayer") as AnimationPlayer
	var want := BASE.duplicate()
	want.merge(OWN[id])
	want[StringName("intro_" + id)] = 1.0
	for clip: StringName in want:
		_expect(player.has_animation(clip) and absf(player.get_animation(clip).length - want[clip]) < 0.002, "%s 動作 %s" % [id, clip])
	var skeleton := body.get_node("GladiatorRig/Skeleton3D") as Skeleton3D
	_expect(skeleton.get_bone_count() == (35 if id == "spin" else 29), "%s 骨頭 %d" % [id, skeleton.get_bone_count()])
	var total := 0
	var hooks := []
	for mesh: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", true, false):
		for s in mesh.mesh.get_surface_count():
			total += mesh.mesh.surface_get_array_index_len(s) / 3
		if mesh.has_meta("extras"):
			hooks.append("%s:%s" % [mesh.name, (mesh.get_meta("extras") as Dictionary).get("bone", "?")])
	_expect(total <= 8000, "%s %d 個三角形" % [id, total])
	print("  ", id, " ", hooks)


func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
		print("  FAIL ", what)
