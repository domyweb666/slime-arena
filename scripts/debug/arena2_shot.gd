extends Node
## 四個場地的新畫風截圖與用量（開發用）：中央、靠上牆、靠右牆、靠下牆、10 人混戰、整個場地，順便印面數、貼圖、繪製次數。
## godot --path . --resolution 2532x1170 res://scenes/debug/Arena2Shot.tscn -- --autotest-arena2 --venues=16,20,24,28 --shots=center,top,right,bottom,melee,whole,props
## 存到 .autotest/arena2/。加 --v2 拍羅馬第二版（橢圓，只有直徑 28，檔名 28v2_*）；--cam=12 改鏡頭涵蓋的高度（公尺）；--nohud 不要介面；--nopeople 不要角色。

const DIR := "res://.autotest/arena2/"
## --dir=資料夾名 改存到 .autotest/ 底下別的資料夾；--shots 可以多加 stones（站在每塊石頭旁邊）、zone（縮圈中）。
const SLASH_FROM := Vector3(3.6, 0, 1.6)
const SLASH_AT := Vector3(0.9, 0, -0.4)
var gm: GameManager
var v2 := "--v2" in OS.get_cmdline_user_args()


func _ready() -> void:
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _option(key: String, fallback: String) -> PackedStringArray:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--%s=" % key):
			fallback = arg.get_slice("=", 1)
	return fallback.split(",")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dir()))
	ArenaDressing.rome_v2 = v2
	Cfg.data.camera_size = _option("cam", str(Cfg.data.camera_size))[0].to_float()
	Cfg.data.camera_size_rome = _option("cam", str(Cfg.data.camera_size_rome))[0].to_float()
	var shots := _option("shots", "center,top,right,bottom,melee,whole")
	for venue in _option("venues", "16,20,24,28"):
		var diameter := venue.to_int()
		await _open(diameter)
		var reach := ArenaBounds.reach_axes(1.0)
		if "center" in shots:
			_line_up(Vector3.ZERO)
			await _shot("%d_center" % diameter)
			await _measure(diameter)
		if "top" in shots:
			_line_up(Vector3(0.4, 0, -reach.y))
			await _shot("%d_top" % diameter)
		if "right" in shots:
			_line_up(Vector3(reach.x, 0, 0.4))
			await _shot("%d_right" % diameter)
		if "bottom" in shots:
			_line_up(Vector3(-0.6, 0, reach.y))
			await _shot("%d_bottom" % diameter)
		if "stones" in shots:
			await _stones(diameter)
		if "zone" in shots:
			await _zone_shots(diameter)
		if "props" in shots:
			await _props(diameter)
		if "melee" in shots:
			await _melee(diameter)
		if "whole" in shots:
			await _whole(diameter)
	get_tree().quit()


func _open(diameter: int) -> void:
	seed(7)
	MatchRules.next = MatchRules.create(10, 12, diameter)
	get_tree().change_scene_to_file("res://scenes/main/Main.tscn")
	await _wait(0.3)
	while not get_tree().current_scene is GameManager:
		await get_tree().process_frame
	gm = get_tree().current_scene
	for c in gm.characters:
		for child in c.get_children():
			if child is AIController or child is PlayerController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	for node: Node in [gm.match_manager, gm.book_spawner, gm.item_spawner, gm.finisher_director]:
		node.process_mode = Node.PROCESS_MODE_DISABLED
	gm.safe_zone.lethal = false
	await _wait(1.0)
	gm.hud._notice_left = 0.0


## 玩家站 at，另外三個站旁邊，其餘躲到場地另一頭。
func _line_up(at: Vector3) -> void:
	var inward := -at.normalized() if at.length() > 1.0 else Vector3.BACK
	var side := inward.cross(Vector3.UP)
	_put(0, at, Vector3.BACK)
	_put(1, at + side * 3.0 + inward * 1.6, -side)
	_put(2, at - side * 3.2 + inward * 1.9, side)
	_put(3, at + inward * 4.4 + side * 1.2, -inward)
	for i in range(4, gm.characters.size()):
		gm.characters[i].visible = false
		gm.characters[i].set_process(false)
		_put(i, Vector3(0, -30, 0), Vector3.BACK)
	gm.camera_rig.snap_to_target()


func _measure(diameter: int) -> void:
	var dressing := gm.find_child("ArenaDressing", true, false) as Node3D
	var tris := 0
	var textures := {}
	for node: MeshInstance3D in dressing.find_children("*", "MeshInstance3D", true, false):
		for s in node.mesh.get_surface_count():
			var arrays := node.mesh.surface_get_arrays(s)
			var index: Variant = arrays[Mesh.ARRAY_INDEX]
			tris += (index.size() if index != null and index.size() > 0 else arrays[Mesh.ARRAY_VERTEX].size()) / 3
			var material := node.material_override if node.material_override != null else node.mesh.surface_get_material(s)
			if material is ShaderMaterial:
				for u in material.shader.get_shader_uniform_list():
					var value: Variant = material.get_shader_parameter(u.name)
					if value is Texture2D:
						textures[value.resource_path] = value
			elif material is BaseMaterial3D and material.albedo_texture != null:
				textures[material.albedo_texture.resource_path] = material.albedo_texture
	var texels := 0
	for t: Texture2D in textures.values():
		texels += t.get_width() * t.get_height()
	var with := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var shown := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	dressing.visible = false
	await _wait(0.2)
	await RenderingServer.frame_post_draw
	var without := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var bare := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	dressing.visible = true
	print("[arena2] %d 公尺：面數 %d，貼圖 %d 張共 %.1f 百萬像素，場地繪製 %d 次（整個畫面 %d 次、%d 面，其中場地 %d 面）" % [diameter, tris, textures.size(), texels / 1048576.0, with - without, with, shown, shown - bare])
	await _wait(0.2)


## 10 個人擠在一起：一個在跳斬、兩個在揮劍，紅色警示與落點圈都在場上。
func _melee(diameter: int) -> void:
	for i in gm.characters.size():
		var a := TAU * i / 10.0 + 0.3
		var at := Vector3(cos(a), 0, sin(a) * 0.8) * (2.2 if i % 2 else 4.0)
		gm.characters[i].visible = true
		gm.characters[i].set_process(true)
		_put(i, Vector3.ZERO if i == 0 else at, -at.normalized() if i else Vector3.RIGHT)
	_put(9, SLASH_FROM, Vector3.LEFT)
	gm.camera_rig.snap_to_target()
	await _wait(0.3)
	var hopper := gm.characters[9]
	hopper.facing = (SLASH_AT - SLASH_FROM).normalized()
	hopper.slash._start_cast(SLASH_AT)
	gm.characters[2].melee.request_attack()
	gm.characters[5].melee.request_attack()
	await _wait(maxf(hopper.slash.windup_time() * 0.6, 0.05))
	await _shot("%d_melee" % diameter, 0.0)
	await _wait(1.2)


func _dir() -> String:
	return "res://.autotest/%s/" % _option("dir", DIR.get_base_dir().get_file())[0]


## 四個人貼著每塊石頭的左、右、前、後站。
func _stones(diameter: int) -> void:
	for i in ArenaObstacles.blocks.size():
		var block := ArenaObstacles.blocks[i]
		_line_up(Vector3.ZERO)
		var middle := Vector3(block.center.x, 0.0, block.center.y)
		if block.is_doorway:
			_put(0, middle, Vector3.BACK)
		else:
			var ways: Array[Vector3] = [Vector3.BACK, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD]
			for k in 4:
				_put(k, ArenaObstacles.push_out(middle + ways[k] * (0.9 if k else 1.0), Cfg.data.body_radius), -ways[k])
		await _wait(0.3)
		gm.camera_rig.snap_to_target()
		await _shot("%d_stone%d" % [diameter, i])


## 縮到一半與縮完的圈，站在圈的左、右、上、下邊。
func _zone_shots(diameter: int) -> void:
	for elapsed: float in [52.0, 100.0, 144.0]:
		gm.match_manager.time_left = Cfg.data.match_duration - elapsed
		await _wait(0.1)
		var zone := gm.safe_zone
		var axes := ArenaBounds.axes_of(zone.radius)
		for way: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			var edge := zone.center + Vector3(way.x * (axes.x - 0.6), 0.0, way.z * (axes.y - 0.6))
			_line_up(ArenaObstacles.settle(ArenaBounds.clamp_point(edge, 0.6), 0.6))
			await _shot("%d_zone%d_%s" % [diameter, int(elapsed), {Vector3.LEFT: "left", Vector3.RIGHT: "right", Vector3.FORWARD: "top", Vector3.BACK: "bottom"}[way]])


## 木箱、問號箱、技能書、地雷擺一排。
func _props(diameter: int) -> void:
	_line_up(Vector3(0, 0, 2.6))
	var made: Array[Node] = []
	for i in 3:
		var crate := Crate.new()
		crate.position = Vector3(-6.0 + i * 1.6, 0, -1.8 + 0.9 * (i % 2))
		made.append(crate)
	var box := (load("res://scenes/items/ItemBox.tscn") as PackedScene).instantiate() as ItemBox
	box.setup(Vector3(-0.6, 0, -1.9))
	made.append(box)
	for i in 5:
		var book := (load("res://scenes/skills/BookPickup.tscn") as PackedScene).instantiate() as BookPickup
		book.setup(i as SkillBook.Type, Vector3(1.4 + i * 1.5, 0, -2.2 + 1.2 * (i % 2)))
		made.append(book)
	for node in made:
		gm.add_child(node)
	await _wait(0.6)
	(made[1] as Crate).smash()
	await _shot("%d_props" % diameter)
	for node in made:
		if is_instance_valid(node):
			node.queue_free()
	await _wait(0.2)


func _whole(diameter: int) -> void:
	gm.hud.visible = false
	var eye := Camera3D.new()
	gm.add_child(eye)
	eye.fov = gm.camera_rig.camera.fov
	eye.rotation = gm.camera_rig.rotation
	eye.position = eye.basis.z * (diameter * (1.18 if v2 else 1.32)) / tan(deg_to_rad(eye.fov) * 0.5) * 0.5 + Vector3(0, 0, 0.3)
	eye.far = 400.0
	eye.current = true
	await _shot("%d_whole" % diameter)
	eye.queue_free()
	gm.camera_rig.camera.make_current()
	gm.hud.visible = true


func _put(i: int, at: Vector3, face: Vector3) -> void:
	var c := gm.characters[i]
	c.global_position = at
	c.velocity = Vector3.ZERO
	c.invuln_left = 0.0
	c.health.max_hp = 999
	c.health.hp = 999
	c.facing = face


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func _shot(n: String, settle := 0.45) -> void:
	if settle > 0.0:
		await _wait(settle)
	if "--nohud" in OS.get_cmdline_user_args():
		gm.hud.visible = false
	if "--nopeople" in OS.get_cmdline_user_args():
		for c in gm.characters:
			c.visible = false
		await _wait(0.1)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(_dir() + (n.replace("_", "v2_") if v2 else n) + _option("tag", "")[0] + ".png"))
