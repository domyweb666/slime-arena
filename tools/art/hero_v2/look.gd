extends Node3D
## 把一個角色模型的十一段動作排成一張圖：一欄一段、由上到下三個時間點。看劍有沒有握好、關節有沒有扭爛。
## sh .autotest/onelife-rules/g.sh look 120 "res://tools/art/hero_v2/Look.tscn" --resolution 1920x1080 -- --look [--model=hero|recruit_v2|…] [--clips=run,idle] [--pitch=0]
## --pitch 是鏡頭往下看幾度，沒寫就是遊戲的俯角 32，0 是平視。圖存在 .autotest/hero_v2/<模型>_<正面|背面|側面>.png

const DIR := "res://.autotest/hero_v2/"
const CLIPS := ["idle", "run", "leap_start", "leap_air", "leap_slam", "hit", "attack_1", "attack_2", "attack_3", "victory", "death"]
const TIMES := [0.12, 0.45, 0.85]
const GAP := Vector2(2.7, 3.7)
const PITCH := 32.0
const VIEWS: Array[Array] = [["正面", 0.0], ["背面", 180.0], ["側面", 90.0]]


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var id := FoeLook.HERO_V2
	var clips := CLIPS
	var pitch := PITCH
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--model="):
			id = arg.trim_prefix("--model=")
		elif arg.begins_with("--clips="):
			clips = Array(arg.trim_prefix("--clips=").split(","))
		elif arg.begins_with("--pitch="):
			pitch = float(arg.trim_prefix("--pitch="))
	add_child(FighterLight.new())
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("d9b27c")
	add_child(world)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = maxf(TIMES.size() * GAP.y, clips.size() * GAP.x * 9.0 / 16.0) + 0.2
	add_child(camera)
	camera.rotation_degrees.x = -pitch
	var who := StringName(id.trim_suffix("_v2"))
	var paint := GladiatorVisual.team_material(TeamPalette.player_color())
	if id == FoeLook.HERO_V2:
		FoeLook.paint_new_body(paint)
	elif id != FoeLook.HERO:
		paint = FoeLook.current_material(who, FoeLook.color(who) if FoeLook.is_kind(who) else TeamPalette.COLORS[1])
	var smooth := FoeLook.smooth(paint)
	var cast: Array[Node3D] = []
	for i in clips.size():
		for k in TIMES.size():
			var one := FoeLook.model(id).instantiate() as Node3D
			add_child(one)
			for mesh: MeshInstance3D in one.find_children("*", "MeshInstance3D", true, false):
				mesh.material_override = smooth if FoeLook.is_smooth(mesh) else paint
				mesh.layers = FighterLight.LAYER
			var player := one.get_node(GladiatorVisual.ANIMATION_PLAYER_PATH) as AnimationPlayer
			player.play(clips[i])
			player.seek(player.get_animation(clips[i]).length * TIMES[k], true)
			player.pause()
			one.position = camera.basis * Vector3((i - (clips.size() - 1) * 0.5) * GAP.x, ((TIMES.size() - 1) * 0.5 - k) * GAP.y - 1.0, -30.0)
			cast.append(one)
	for view: Array in VIEWS:
		for one in cast:
			one.rotation_degrees.y = view[1] + 20.0
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(DIR + "%s_%s.png" % [id, view[0]]))
	get_tree().quit()
