extends Node
## 從大劍客模型烘出遊戲要用的小東西（開發用，正常遊玩不會載入）：十張隊伍色頭像、兩個殘影用的定格網格。
## 模型、貼圖或 TeamPalette 的顏色改了就重跑一次，再跑 --headless --import：
## godot --path . res://scenes/debug/GladiatorBake.tscn -- --bake（要開視窗，--headless 畫不出頭像）
## 只重烘幾個人的頭像：加 --only=shield,bull,hero_v2（FoeLook.NEW_LOOKS、KINDS 或 BOSSES 的名字）
## 只重烘新造型的殘影：加 --ghosts

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FLAG := "--bake"
const AVATAR_SIZE := 160
## 新造型的殘影最多幾個三角形（舊的殘影大約 5500 個）：只看得到輪廓，不用那麼細。
const GHOST_TRIANGLES := 5000
## 殘影的姿勢：[檔案, 動作, 第幾秒]。
const POSES: Array[Array] = [
	[CombatTrail.LEAP_GHOST_PATH, &"leap_air", 0.1], [CombatTrail.HIT_GHOST_PATH, &"hit", 0.12],
]

## 重做過造型的頭目（FoeLook）與頭像上的顏色。頭像是透明底、512 見方。
const BOSSES := {"bull": Color("b00d3a"), "wall": Color("0a7ade"), "spear": Color("12c4cf"), "champion": Color("7a2bd0")}

## 新造型的頭像怎麼取景：[鏡頭裝幾公尺高, 對著 head 骨頭上面幾公尺, 往旁邊幾公尺, 鏡頭比臉高幾公尺, 身體轉幾度]。
## 新造型的頭往上抬（遊戲鏡頭是俯看），所以從上面一點拍，不然會看到鼻孔。
const FACE_VIEWS: Dictionary[StringName, Array] = {
	&"hero_v2": [2.25, 0.60, 0.0, 1.9, 28.0], &"recruit": [1.7, 0.36, 0.0, 1.9, 28.0], &"shield": [1.95, 0.46, 0.0, 1.9, 6.0],
	&"lancer": [2.2, 0.60, 0.0, 1.9, 28.0], &"bomber": [1.75, 0.30, 0.0, 1.9, 28.0], &"big": [1.4, 0.28, 0.0, 1.9, 28.0],
	&"monkey": [1.4, 0.24, 0.0, 1.9, 28.0], &"bull": [3.3, 0.05, -0.25, 1.9, 28.0],
}

const RECRUIT_COLOR := Color(1.0, 0.88, 0.05)

var _failed := false


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("烘圖要加 %s" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	_run.call_deferred()


func _run() -> void:
	if "--ghosts" in OS.get_cmdline_user_args():
		await _bake_new_ghosts()
		get_tree().quit(1 if _failed else 0)
		return
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			for kind in argument.trim_prefix("--only=").split(","):
				await _bake_foe(StringName(kind))
			get_tree().quit(1 if _failed else 0)
			return
	for pose in POSES:
		await _bake_pose(pose[0], pose[1], pose[2])
	await _bake_new_ghosts()
	for i in TeamPalette.COLORS.size():
		await _bake_avatar(TeamPalette.COLORS[i], TeamPalette.AVATAR_PATH % i, FoeLook.model(FoeLook.hero_id()) if i == 0 else GladiatorVisual.MODEL, i != 0, false, 0, &"hero_v2" if i == 0 and FoeLook.NEW_HERO else &"")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FoeLook.DIR + "icons"))
	for kind: StringName in FoeLook.KINDS.keys() + ([&"recruit"] if FoeLook.has_new(&"recruit") else []):
		await _bake_foe(kind)
	for id: String in BOSSES:
		await _bake_avatar(BOSSES[id], EliteData.ART_DIR + "icons/%s.png" % id, FoeLook.current_model(id), false, true, 512, StringName(id))
	print("[bake] %s" % ("有東西沒存成" if _failed else "完成"))
	get_tree().quit(1 if _failed else 0)


## 對手的頭像，照現在用的造型。新兵在場上每個人顏色不一樣，頭像用樣張定案的黃色。
func _bake_foe(kind: StringName) -> void:
	if kind == &"hero_v2":
		await _bake_avatar(TeamPalette.COLORS[0], TeamPalette.AVATAR_PATH % 0, FoeLook.model(FoeLook.HERO_V2), false, false, 0, kind)
		return
	if BOSSES.has(kind):
		await _bake_avatar(BOSSES[kind], EliteData.ART_DIR + "icons/%s.png" % kind, FoeLook.current_model(kind), false, true, 512, kind)
		return
	var color := FoeLook.color(kind) if FoeLook.is_kind(kind) else RECRUIT_COLOR
	await _bake_avatar(color, FoeLook.DIR + "icons/%s.png" % kind, FoeLook.current_model(kind), false, true, 0, kind)


func _pose_model(parent: Node, clip: StringName, at: float, scene := GladiatorVisual.MODEL) -> Node3D:
	var model := scene.instantiate() as Node3D
	parent.add_child(model)
	var player := model.get_node(GladiatorVisual.ANIMATION_PLAYER_PATH) as AnimationPlayer
	player.play(clip)
	player.seek(at, true)
	player.pause()
	return model


## 每種新造型自己的殘影，姿勢跟舊的一樣。
func _bake_new_ghosts() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FoeLook.GHOST_DIR))
	for look: StringName in FoeLook.NEW_LOOKS:
		var scene := FoeLook.model(FoeLook.HERO_V2 if look == &"hero_v2" else look + "_v2")
		for i in POSES.size():
			await _bake_pose(FoeLook.ghost_path(look, i == 1), POSES[i][1], POSES[i][2], scene)


## 骨架擺好姿勢，五個網格烘成一個、只留位置（殘影是單色剪影）。scene 是新造型的模型，面數會再減少。
func _bake_pose(path: String, clip: StringName, at: float, scene: PackedScene = null) -> void:
	var model := _pose_model(self, clip, at, scene if scene != null else GladiatorVisual.MODEL)
	await get_tree().process_frame
	await get_tree().process_frame
	var positions := PackedVector3Array()
	var indices := PackedInt32Array()
	for node in model.find_children("*", "MeshInstance3D", true, false):
		# 臉上的東西與瘋牛噴的氣不影響輪廓。
		if scene != null and (FoeLook.is_smooth(node) or node.name == &"Snort"):
			continue
		var baked := (node as MeshInstance3D).bake_mesh_from_current_skeleton_pose()
		for surface in baked.get_surface_count():
			var arrays := baked.surface_get_arrays(surface)
			var start := positions.size()
			positions.append_array(arrays[Mesh.ARRAY_VERTEX])
			for index: int in arrays[Mesh.ARRAY_INDEX]:
				indices.append(start + index)
	var merged: Array = []
	merged.resize(Mesh.ARRAY_MAX)
	merged[Mesh.ARRAY_VERTEX] = positions
	merged[Mesh.ARRAY_INDEX] = indices
	if scene != null:
		merged = _fewer_triangles(merged)
		print("[bake] %s：%d 個三角形" % [path, (merged[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, merged)
	_report(ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS), path)
	model.queue_free()


## 同一個位置的點併成一個，再用引擎的減面做到 GHOST_TRIANGLES 以下；用不到的點拿掉。
func _fewer_triangles(arrays: Array) -> Array:
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.deindex()
	tool.index()
	tool.generate_normals()
	var full := tool.commit_to_arrays()
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, full)
	importer.generate_lods(60.0, 0.0, [])
	var chosen: PackedInt32Array = full[Mesh.ARRAY_INDEX]
	for i in importer.get_surface_lod_count(0):
		if chosen.size() / 3 > GHOST_TRIANGLES:
			chosen = importer.get_surface_lod_indices(0, i)
	var kept := {}
	var positions := PackedVector3Array()
	for i in chosen.size():
		if not kept.has(chosen[i]):
			kept[chosen[i]] = positions.size()
			positions.append(full[Mesh.ARRAY_VERTEX][chosen[i]])
		chosen[i] = kept[chosen[i]]
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = positions
	out[Mesh.ARRAY_INDEX] = chosen
	return out


## 頭盔與肩膀的特寫，背後一塊隊伍色的圓；big 是頭目的大頭像（透明底，拍到腰）。
func _bake_avatar(color: Color, path: String, scene: PackedScene, plain: bool, elite := false, big := 0, foe := &"") -> void:
	# 新造型但這裡沒有取景資料的（鐵牆、陀螺、網手等）：頭像是 tools/art/leaders_v2/icons.gd 烘的，這裡不烘也不蓋掉。
	if FoeLook.has_new(foe) and not FACE_VIEWS.has(foe):
		push_warning("頭像跳過 %s：FACE_VIEWS 沒有它的取景，它的頭像由 tools/art/leaders_v2/icons.gd 烘（%s 不動）" % [foe, path])
		return
	var size := big if big > 0 else AVATAR_SIZE
	var viewport := SubViewport.new()
	viewport.size = Vector2i.ONE * size
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var model := _pose_model(viewport, &"idle", 0.0, scene)
	var new_look := foe == &"hero_v2" or FoeLook.has_new(foe)
	var view: Array = FACE_VIEWS[foe] if new_look else []
	model.rotation_degrees.y = view[4] if new_look else 28.0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var paint := GladiatorVisual.elite_material(color) if elite else GladiatorVisual.team_material(color)
		if foe == &"hero_v2":
			FoeLook.paint_new_body(paint)
		elif new_look:
			paint = FoeLook.current_material(foe, color)
		(node as MeshInstance3D).material_override = FoeLook.smooth(paint) if FoeLook.is_smooth(node) else paint
	if big == 0:
		for held: String in ["Sword"] + (["Sword_L", "Shield"] if new_look else []):
			var item := model.find_child(held, true, false) as Node3D
			if item != null:
				item.visible = false
	# 身高不一樣：鏡頭對著各自的頭。
	var skeleton := model.get_node(GladiatorVisual.SKELETON_PATH) as Skeleton3D
	var head_at := skeleton.get_bone_global_pose(skeleton.find_bone(&"head")).origin
	var look := Vector3(0.0, 1.76, 0.0) if plain else head_at + (Vector3(view[2], view[1], 0.0) if new_look else Vector3(0.0, -0.05 if big > 0 else 0.28, 0.0))
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = view[0] if new_look else (1.02 if plain else (2.5 if big > 0 else 1.35))
	viewport.add_child(camera)
	camera.look_at_from_position(look + (Vector3(0.0, view[3], 3.6) if new_look else Vector3(0.0, 0.39, 4.0)), look)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, 30.0, 0.0)
	sun.light_energy = 1.3
	viewport.add_child(sun)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_CLEAR_COLOR
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color.WHITE
	world.environment.ambient_light_energy = 0.65
	viewport.add_child(world)
	for i in 4:
		await get_tree().process_frame
	await DrawnFrame.wait(get_tree())
	var head := viewport.get_texture().get_image()
	head.convert(Image.FORMAT_RGBA8)
	if big > 0:
		_report(head.save_png(path), path)
		viewport.queue_free()
		return
	var picture := _disc(color)
	picture.blend_rect(head, Rect2i(0, 0, AVATAR_SIZE, AVATAR_SIZE), Vector2i.ZERO)
	_clip_to_circle(picture)
	_report(picture.save_png(path), path)
	viewport.queue_free()


## 圓底：隊伍色調淡一點，外面一圈深色邊。
func _disc(color: Color) -> Image:
	var image := Image.create_empty(AVATAR_SIZE, AVATAR_SIZE, false, Image.FORMAT_RGBA8)
	image.fill(color.lerp(FlatPalette.WALL, 0.55) if color.get_luminance() > 0.12 else color.lerp(FlatPalette.WALL, 0.7))
	return image


func _clip_to_circle(image: Image) -> void:
	var center := Vector2.ONE * (AVATAR_SIZE - 1) * 0.5
	var radius := AVATAR_SIZE * 0.5 - 1.0
	for y in AVATAR_SIZE:
		for x in AVATAR_SIZE:
			var distance := Vector2(x, y).distance_to(center)
			var pixel := image.get_pixel(x, y).lerp(FlatPalette.INK, clampf(distance - radius + 8.0, 0.0, 1.0))
			pixel.a = clampf(radius - distance + 0.5, 0.0, 1.0)
			image.set_pixel(x, y, pixel)


func _report(error: Error, path: String) -> void:
	if error != OK:
		_failed = true
		push_error("[bake] 存不了 %s：%s" % [path, error_string(error)])
	else:
		print("[bake] %s" % path)
