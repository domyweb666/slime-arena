extends Node
## 對戰畫面截圖（開發用，正常遊玩不會載入）：十人排開、擠在一起、排名板底下有人、四個場地各揮三下、十人混戰。
## 存到 .autotest/polish/<19x9 或 16x9>_<名字>.png。
## 用法：godot --path . res://scenes/debug/BattleShot.tscn --resolution 1559x720 -- --autotest-battleshot --safe-area=108,0,108,38
##       後面加 --shots=lineup,crowd 只拍那幾組（名字見 SHOTS）。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FLAG := "--autotest-battleshot"
const DIR := "res://.autotest/polish/"
const MATCH_SCENE_PATH := "res://scenes/main/Main.tscn"
const SHOTS: Array[String] = ["lineup", "crowd", "corner", "swing", "brawl"]

var _gm: GameManager
var _me: SlimeCharacter


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("對戰截圖要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var wanted := SHOTS.duplicate()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			wanted.assign(Array(argument.trim_prefix("--shots=").split(",", false)))
	for shot: String in wanted:
		await call("_take_" + shot)
	print("[battleshot] 拍完：%s" % "、".join(wanted))
	get_tree().quit()


## 十個人站成兩排，看隊伍色分不分得開。
func _take_lineup() -> void:
	for venue in LeagueData.VENUES:
		await _open(10, venue["diameter"], true)
		for i in _gm.characters.size():
			_put(i, Vector3(-4.4 + 2.2 * (i % 5), 0.0, -1.2 if i < 5 else 1.8))
		await _wait(1.4)
		await _save("lineup_%d" % venue["diameter"])


## 十個人擠在一起，好幾個人同時被打。
func _take_crowd() -> void:
	await _open(10, 28.0, true)
	for i in _gm.characters.size():
		_put(i, Vector3.ZERO if i == 0 else Vector3.BACK.rotated(Vector3.UP, i * 2.4) * (0.9 + 0.24 * i))
	await _wait(0.8)
	for i in range(1, 10):
		_gm.characters[i].facing = -_gm.characters[i].global_position.normalized()
		_gm.characters[i].melee.request_attack()
	_me.melee.request_attack()
	await _wait(0.34)
	await _save("crowd")
	await _wait(0.8)
	await _save("crowd_calm")


## 對手站在左上排名板底下。
func _take_corner() -> void:
	await _open(10, 28.0, true)
	for i in _gm.characters.size():
		_put(i, Vector3(-1.0 + i, 0.0, 3.5))
	_put(0, Vector3.ZERO)
	var board := (_gm.hud.find_child("Ranking", true, false) as Control).get_global_rect()
	await _wait(0.6)
	for i in 2:
		_put(i + 1, _floor_under(board.get_center() + Vector2(60.0 * i - 20.0, 60.0 + 50.0 * i)))
	await _wait(0.5)
	await _save("corner")


## 四個場地各揮三下，拍劍光掃到一半的樣子。
func _take_swing() -> void:
	for venue in LeagueData.VENUES:
		await _open(4, venue["diameter"], true)
		await _wait(1.2)
		for i in 3:
			_put(0, Vector3.ZERO)
			_put(1, Vector3(1.5, 0.0, 0.3))
			_put(2, Vector3(0.0, 0.0, 3.4))
			_put(3, Vector3(-1.5, 0.0, 3.7))
			_me.melee.request_attack()
			_gm.characters[2].melee.request_attack()
			await _until(func() -> bool: return _me.melee.swing_time() >= MeleeAttack.HIT_TIMES[i] + 0.02, 1.0)
			await _save("swing_%d_%d" % [venue["diameter"], i + 1], Rect2(0.3, 0.2, 0.4, 0.4))
			await _until(func() -> bool: return not _me.melee.is_attacking() and not _gm.characters[2].melee.is_attacking(), 1.5)


## 真的讓電腦打，隔幾秒拍一張。
func _take_brawl() -> void:
	await _open(10, 28.0, false)
	_me.health.max_hp = 9999
	_me.health.hp = 9999
	for i in 6:
		await _wait(2.5)
		await _save("brawl_%d" % (i + 1))


func _open(fighters: int, diameter: float, still: bool) -> void:
	seed(7)
	LeagueProgress.playing = false
	MatchRules.next = MatchRules.create(fighters, 99, diameter)
	get_tree().change_scene_to_file(MATCH_SCENE_PATH)
	await _wait(0.2)
	await _until(func() -> bool: return get_tree().current_scene is GameManager, 10.0)
	_gm = get_tree().current_scene as GameManager
	_me = _gm.player
	_gm.hud._show_notice("", Color.WHITE, 0.0)
	if not still:
		return
	for character in _gm.characters:
		for child in character.get_children():
			if child is AIController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	_gm.safe_zone.lethal = false
	for system: Node in [_gm.finisher_director, _gm.book_spawner, _gm.item_spawner, _gm.respawn_manager]:
		system.process_mode = Node.PROCESS_MODE_DISABLED
	for crate in _gm.arena.get_crates():
		crate.global_position.y = -50.0
	await _wait(0.4)


func _put(index: int, at: Vector3) -> void:
	var character := _gm.characters[index]
	character.global_position = at
	character.invuln_left = 0.0
	character.health.max_hp = 9999
	character.health.hp = 9999
	character.facing = Vector3.BACK
	character.move_input = Vector2.ZERO


func _floor_under(point: Vector2) -> Vector3:
	var camera := _gm.camera_rig.camera
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(camera.project_ray_origin(point), camera.project_ray_normal(point))
	assert(hit != null, "畫面上這一點看不到地面")
	return hit


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(done: Callable, limit: float) -> void:
	var clock := 0.0
	while not done.call() and clock < limit:
		await get_tree().process_frame
		clock += get_process_delta_time()


## crop 是只留畫面的哪一塊（0～1）。
func _save(shot: String, crop := Rect2(0.0, 0.0, 1.0, 1.0)) -> void:
	await DrawnFrame.wait(get_tree())
	var image := get_viewport().get_texture().get_image()
	var size := Vector2(image.get_size())
	image = image.get_region(Rect2i(crop.position * size, crop.size * size))
	var ratio := "19x9" if SafeArea.canvas_size.x > 1400.0 else "16x9"
	image.save_png(ProjectSettings.globalize_path("%s%s_%s.png" % [DIR, ratio, shot]))
