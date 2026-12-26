extends Node
## 畫風樣張：同一格戰鬥畫面凍住，換材質拍 原圖／現在的像素／A 厚塗描邊／B 漫畫／C 羅馬壁畫。不改遊戲。
## godot --path . --resolution 1280x720 res://.autotest/style-lab/lab.tscn -- --autotest-stylelab --no-pixel
const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const DIR := "res://.autotest/style-lab/"
const NAMES := ["0原圖", "A厚塗描邊", "B漫畫", "C羅馬壁畫"]
const PEOPLE := [[Vector3(0, 0, 0.6), Vector3(1, 0, -0.2)], [Vector3(-3.1, 0, -1.7), Vector3(1, 0, 0.7)], [Vector3(-2.6, 0, 2.2), Vector3(1, 0, -0.6)], [Vector3(0.9, 0, -3.2), Vector3(-0.2, 0, 1)], [Vector3(3.9, 0, 0.2), Vector3(-1, 0, 0.1)]]
var gm: GameManager
var tex := {}
var solids: Array = []
var fighters: Array = []

func _ready() -> void:
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()

func _run() -> void:
	seed(7)
	LeagueProgress.playing = false
	MatchRules.next = MatchRules.create(5, 6, 16)
	MatchRules.next.elites = ["bull", "wall"] as Array[String]
	get_tree().change_scene_to_file("res://scenes/main/Main.tscn")
	await _wait(0.3)
	while not get_tree().current_scene is GameManager:
		await get_tree().process_frame
	gm = get_tree().current_scene
	if gm.elite_intro != null:
		await gm.elite_intro.finished
	for c in gm.characters:
		for child in c.get_children():
			if child is AIController or child is PlayerController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	for node: Node in [gm.match_manager, gm.book_spawner, gm.item_spawner, gm.finisher_director]:
		node.process_mode = Node.PROCESS_MODE_DISABLED
	gm.safe_zone.lethal = false
	for crate in gm.arena.get_crates():
		crate.global_position.y = -50.0
	await _wait(0.8)
	gm.hud._notice_left = 0.0
	for i in gm.characters.size():
		var c := gm.characters[i]
		c.global_position = PEOPLE[i][0]
		c.velocity = Vector3.ZERO
		c.invuln_left = 0.0
		c.facing = (PEOPLE[i][1] as Vector3).normalized()
	await _wait(0.5)
	gm.camera_rig.snap_to_target()
	var hopper := gm.characters[4]
	hopper.slash._start_cast(Vector3(1.5, 0, 0.5))
	await _wait(hopper.slash.windup_time() + 0.14)
	gm.process_mode = Node.PROCESS_MODE_DISABLED
	_collect()
	var close := Camera3D.new()
	get_tree().root.add_child(close)
	close.global_transform = gm.camera_rig.camera.global_transform
	close.fov = gm.camera_rig.camera.fov * 0.5
	for look in 4:
		_apply(look)
		gm.camera_rig.camera.make_current()
		await _save(NAMES[look])
		gm.hud.visible = false
		close.make_current()
		await _save(NAMES[look] + "_近")
		gm.hud.visible = true
	_apply(0)
	gm.camera_rig.camera.make_current()
	gm.add_child(PixelFilter.new())
	await _save("1現在的像素")
	get_tree().quit()

func _collect() -> void:
	for node: MeshInstance3D in gm.find_children("*", "MeshInstance3D", true, false):
		var m := node.material_override
		if m is ShaderMaterial and m.shader.resource_path.ends_with("_team.gdshader"):
			fighters.append([node, m])
	var dressing := gm.find_child("ArenaDressing", true, false)
	for node: MeshInstance3D in dressing.find_children("*", "MeshInstance3D", true, false):
		if node.name.begins_with("Fire_"):
			continue
		solids.append([node, node.material_override])
	print("[lab] 角色網格 %d，場地 %d" % [fighters.size(), solids.size()])

func _apply(look: int) -> void:
	for pair: Array in fighters:
		var node: MeshInstance3D = pair[0]
		var old: ShaderMaterial = pair[1]
		node.material_override = old
		if look == 0:
			continue
		var elite := old.shader.resource_path.ends_with("elite_team.gdshader")
		var m := _mat("char", look)
		for key in [&"mask_tex", &"glow_tex", &"team_color"]:
			if old.get_shader_parameter(key) != null:
				m.set_shader_parameter(key, old.get_shader_parameter(key))
		var base: Texture2D = old.get_shader_parameter(&"base_tex")
		var suffix := "" if look == 1 else "_flat"
		if base.resource_path.ends_with("gladiator_base.png"):
			base = _tex("hero" + suffix)
		elif base.resource_path.ends_with("elite_base.png"):
			base = _tex("elite" + suffix)
		m.set_shader_parameter(&"base_tex", base)
		m.set_shader_parameter(&"dim", 0.72 if elite else 1.0)
		m.next_pass = _hull([0.0, 1.8, 3.8, 2.2][look])
		node.material_override = m
	for pair: Array in solids:
		var node: MeshInstance3D = pair[0]
		node.material_override = pair[1]
		if look == 0:
			continue
		var suffix := "" if look == 1 else "_flat"
		if node.name == &"Ground":
			var g := _mat("ground", look)
			g.set_shader_parameter(&"dirt_tex", _tex("dirt" + suffix))
			g.set_shader_parameter(&"grass_tex", _tex("grass" + suffix))
			g.set_shader_parameter(&"light_tex", (pair[1] as ShaderMaterial).get_shader_parameter(&"light_tex"))
			node.material_override = g
			continue
		var s := _mat("solid", look)
		s.set_shader_parameter(&"tex", _tex("atlas" + suffix))
		if look == 2:
			s.next_pass = _hull(2.2)
		node.material_override = s

func _hull(px: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(DIR + "hull.gdshader")
	m.set_shader_parameter(&"pixels_720", px)
	return m

func _mat(kind: String, look: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(DIR + kind + ".gdshader")
	m.set_shader_parameter(&"look", look)
	return m

func _tex(id: String) -> Texture2D:
	if not tex.has(id):
		var image := Image.load_from_file(ProjectSettings.globalize_path(DIR + "tex/%s.png" % id))
		image.generate_mipmaps()
		tex[id] = ImageTexture.create_from_image(image)
	return tex[id]

func _save(id: String) -> void:
	await _wait(0.4)
	await DrawnFrame.wait(get_tree())
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(DIR + "out/%s.png" % id))

func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout
