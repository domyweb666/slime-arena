extends Node
## 風格二特效截圖（開發用）：落點圈、跳斬命中與擊殺、炸彈、必殺球、道具、縮圈、決勝，一組一張。存到 .autotest/style2_fx/。
## godot --path . --resolution 1559x720 res://scenes/debug/Style2FxShot.tscn -- --autotest-style2fx
const DIR := "res://.autotest/style2_fx/"
var gm: GameManager


func _ready() -> void:
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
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
	for node: Node in [gm.match_manager, gm.book_spawner, gm.item_spawner]:
		node.process_mode = Node.PROCESS_MODE_DISABLED
	gm.safe_zone.lethal = false
	await _wait(1.0)
	gm.hud._notice_left = 0.0
	await _landing()
	await _bombs()
	await _orb()
	await _items()
	await _zone()
	print("[style2fx] 拍完")
	get_tree().quit()


## 自己的落點圈（白）跟對手的警示（紅）同時在場，再拍命中與擊殺。
func _landing() -> void:
	_line_up()
	var me := gm.characters[0]
	gm.characters[2].slash._start_cast(Vector3(2.4, 0, 1.6))
	me.slash._start_cast(Vector3(-2.6, 0, 1.2))
	await _wait(0.16)
	await _shot("1_own_vs_enemy")
	await _wait(1.6)
	_line_up()
	gm.characters[1].health.hp = 10
	GameEvents.slash_landed.connect(func(_a, _c, _v, _k) -> void: _late("2_kill", [0.05, 0.1, 0.12]), CONNECT_ONE_SHOT)
	me.slash._start_cast(gm.characters[1].global_position)
	await _wait(2.6)
	_line_up()
	await _wait(0.2)
	GameEvents.character_respawned.emit(gm.characters[1])
	GameEvents.wall_bounced.emit(gm.characters[2])
	await _wait(0.22)
	await _shot("3_respawn_wall")
	await _wait(1.0)


func _bombs() -> void:
	_line_up()
	var bomb := gm.sudden_death.drop_bomb_at(Vector3(-2.6, 0, 1.4))
	while bomb.warning_progress() < 0.45:
		await get_tree().process_frame
	gm.sudden_death.drop_bomb_at(Vector3(2.8, 0, 1.2))
	while is_instance_valid(bomb) and bomb.is_pending() and bomb.warning_progress() < 0.93:
		await get_tree().process_frame
	await _shot("4_bomb_warn")
	while is_instance_valid(bomb) and not bomb.is_queued_for_deletion():
		await get_tree().process_frame
	await _late("5_bomb_blast", [0.06, 0.12, 0.2])
	await _wait(1.5)


func _orb() -> void:
	_line_up()
	gm.finisher_director.spawn_at(Vector3(2.2, 0, 0.6))
	gm.finisher_director._announce()
	for child in gm.characters[0].get_children():
		if child is Finisher:
			(child as Finisher).grant()
	await _wait(0.7)
	await _shot("6_orb")
	for child in gm.characters[0].get_children():
		if child is Finisher:
			(child as Finisher).clear(Finisher.EndReason.values()[0])
	gm.finisher_director.current_orb().queue_free()
	await _wait(0.5)


func _items() -> void:
	_line_up()
	var spots: Array[Vector3] = [Vector3(-3.4, 0, 1.6), Vector3(-1.3, 0, 2.2)]
	for i in 2:
		var mine := SlimeMine.new()
		mine.setup(gm.characters[i], spots[i])
		gm.add_child(mine)
	var box := (load("res://scenes/items/ItemBox.tscn") as PackedScene).instantiate() as ItemBox
	box.setup(Vector3(1.0, 0, 2.4))
	gm.add_child(box)
	for i in 2:
		var book := (load("res://scenes/skills/BookPickup.tscn") as PackedScene).instantiate() as BookPickup
		book.setup(SkillBook.all_types()[3 - i], Vector3(3.0 + i * 1.8, 0, 1.6))
		gm.add_child(book)
	gm.characters[0].items.give(PowerItem.Type.SHIELD)
	gm.characters[0].items.use()
	gm.characters[2].items.give(PowerItem.Type.GROW)
	gm.characters[2].items.use()
	await _wait(1.0)
	await _shot("7_items")
	gm.characters[0].items.give(PowerItem.Type.QUAKE)
	gm.characters[0].items.use()
	await _wait(0.1)
	await _shot("8_quake")
	await _wait(1.0)


func _zone() -> void:
	_line_up()
	gm.match_manager.time_left = Cfg.data.match_duration - Cfg.data.zone_round_shrink_at[1] - 1.0
	gm.characters[2].slash._start_cast(Vector3(1.6, 0, 1.0))
	await _wait(0.2)
	await _shot("9_zone")


func _line_up() -> void:
	var places := [Vector3(-0.6, 0, 0.4), Vector3(1.7, 0, -0.4), Vector3(4.2, 0, -1.2), Vector3(-3.6, 0, -1.6)]
	for i in 4:
		var c := gm.characters[i]
		if not c.is_alive():
			c.respawn(places[i])
		c.global_position = places[i]
		c.velocity = Vector3.ZERO
		c.invuln_left = 0.0
		c.health.reset()
		c.facing = Vector3.BACK
	gm.camera_rig.snap_to_target()


func _late(label: String, waits: Array) -> void:
	for i in waits.size():
		await _wait(waits[i])
		await _shot("%s_%d" % [label, i + 1])


func _wait(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(DIR + n + ".png"))
