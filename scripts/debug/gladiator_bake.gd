extends Node
## 從大劍客模型烘出遊戲要用的小東西（開發用，正常遊玩不會載入）：十張隊伍色頭像、兩個殘影用的定格網格。
## 模型、貼圖或 TeamPalette 的顏色改了就重跑一次，再跑 --headless --import：
## godot --path . res://scenes/debug/GladiatorBake.tscn -- --bake（要開視窗，--headless 畫不出頭像）

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FLAG := "--bake"
const AVATAR_SIZE := 160
## 殘影的姿勢：[檔案, 動作, 第幾秒]。
const POSES: Array[Array] = [
	[CombatTrail.LEAP_GHOST_PATH, &"leap_air", 0.1], [CombatTrail.HIT_GHOST_PATH, &"hit", 0.12],
]

var _failed := false


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("烘圖要加 %s" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	_run.call_deferred()


func _run() -> void:
	for pose in POSES:
		await _bake_pose(pose[0], pose[1], pose[2])
	for i in TeamPalette.COLORS.size():
		await _bake_avatar(i)
	print("[bake] %s" % ("有東西沒存成" if _failed else "完成"))
	get_tree().quit(1 if _failed else 0)


func _pose_model(parent: Node, clip: StringName, at: float) -> Node3D:
	var model := GladiatorVisual.MODEL.instantiate() as Node3D
	parent.add_child(model)
	var player := model.get_node(GladiatorVisual.ANIMATION_PLAYER_PATH) as AnimationPlayer
	player.play(clip)
	player.seek(at, true)
	player.pause()
	return model


## 骨架擺好姿勢，五個網格烘成一個、只留位置（殘影是單色剪影）。
func _bake_pose(path: String, clip: StringName, at: float) -> void:
	var model := _pose_model(self, clip, at)
	await get_tree().process_frame
	await get_tree().process_frame
	var positions := PackedVector3Array()
	var indices := PackedInt32Array()
	for node in model.find_children("*", "MeshInstance3D", true, false):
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
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, merged)
	_report(ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS), path)
	model.queue_free()


## 頭盔與肩膀的特寫，背後一塊隊伍色的圓。
func _bake_avatar(index: int) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i.ONE * AVATAR_SIZE
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var color := TeamPalette.COLORS[index]
	var model := _pose_model(viewport, &"idle", 0.0)
	model.rotation_degrees.y = 28.0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_override = GladiatorVisual.team_material(color)
	(model.find_child("Sword", true, false) as Node3D).visible = false
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.02
	viewport.add_child(camera)
	camera.look_at_from_position(Vector3(0.0, 2.15, 4.0), Vector3(0.0, 1.76, 0.0))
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
	var picture := _disc(color)
	picture.blend_rect(head, Rect2i(0, 0, AVATAR_SIZE, AVATAR_SIZE), Vector2i.ZERO)
	_clip_to_circle(picture)
	var path := TeamPalette.AVATAR_PATH % index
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
