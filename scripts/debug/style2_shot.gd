extends Node
## 風格二樣張截圖（開發用）：混戰跳斬落地、上緣、正面特寫、背面特寫。存到 .autotest/style2/。
## godot --path . --resolution 2532x1170 res://scenes/debug/Style2Shot.tscn -- --autotest-style2
const PLACES := [Vector3(-0.6, 0, 0.6), Vector3(1.5, 0, 0.1), Vector3(-1.9, 0, -1.4), Vector3(2.9, 0, 2.2)]
var gm: GameManager


func _ready() -> void:
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.autotest/style2/"))
	seed(7)
	MatchRules.next = MatchRules.create(4, 6, 16.0)
	get_tree().change_scene_to_file("res://scenes/main/Main.tscn")
	await _wait(0.3)
	while not get_tree().current_scene is GameManager:
		await get_tree().process_frame
	gm = get_tree().current_scene
	for c in gm.characters:
		for child in c.get_children():
			if child is AIController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	for node: Node in [gm.match_manager, gm.book_spawner, gm.item_spawner, gm.finisher_director]:
		node.process_mode = Node.PROCESS_MODE_DISABLED
	gm.safe_zone.lethal = false
	await _wait(1.0)
	gm.hud._notice_left = 0.0
	await _fight()
	_put(0, Vector3(0.4, 0, -7.0), Vector3.BACK)
	_put(1, Vector3(-3.4, 0, -5.4), Vector3(0.6, 0, 0.6))
	_put(2, Vector3(3.6, 0, -5.0), Vector3(-1, 0, 0.3))
	gm.camera_rig.snap_to_target()
	await _shot("b_top")
	for side in 2:
		for i in 4:
			_put(i, Vector3(-2.4 + 1.6 * i, 0, 0.2 * (i % 2)), Vector3.BACK if side == 0 else Vector3.FORWARD)
		await _wait(0.5)
		var eye := Camera3D.new()
		gm.add_child(eye)
		eye.fov = 30.0
		eye.position = Vector3(0, 6.2, 7.4)
		eye.look_at(Vector3(0, 0.95, 0))
		eye.current = true
		gm.hud.visible = false
		await _shot("c_front" if side == 0 else "c_back")
		gm.hud.visible = true
		eye.queue_free()
	get_tree().quit()


func _fight() -> void:
	for i in 4:
		_put(i, PLACES[i], (PLACES[1] - PLACES[i]).normalized() if i != 1 else Vector3.LEFT)
	gm.camera_rig.snap_to_target()
	await _wait(0.3)
	var hopper := gm.characters[3]
	GameEvents.slash_landed.connect(func(_a, _c, _v, _k) -> void: _late_shot(), CONNECT_ONE_SHOT)
	hopper.facing = (PLACES[1] - PLACES[3]).normalized()
	hopper.slash._start_cast(PLACES[1] + Vector3(0.5, 0, 0.4))
	await _wait(maxf(hopper.slash.windup_time() + 0.28, 0.1))
	gm.characters[0].melee.request_attack()
	gm.characters[2].melee.request_attack()
	await _wait(1.6)


func _late_shot() -> void:
	for wait: float in [0.05, 0.07, 0.08]:
		await get_tree().create_timer(wait, true, false, true).timeout
		await _shot("a_fight_%d" % roundi(wait * 100.0), 0.0)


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


func _shot(n: String, settle := 0.35) -> void:
	if settle > 0.0:
		await _wait(settle)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://.autotest/style2/%s.png" % n))
