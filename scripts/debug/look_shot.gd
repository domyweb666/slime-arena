extends Node
## 整體風格的固定場面截圖（開發用，正常遊玩不會載入）：擺好同樣的場面拍下來，跟設計稿比、三個風格互比。
## 用法：godot --path . --resolution 1559x720 -- --lookshot --look=night --safe-area=108,0,108,38 res://scenes/main/Main.tscn
##       godot --path . --resolution 1280x720 -- --lookshot --look=wood --shots=fight,land res://scenes/main/Main.tscn
## （場景路徑要寫在最前面：godot --path . res://scenes/main/Main.tscn --resolution … -- --lookshot …）
## --shots=名字,名字 只拍那幾張；沒寫就全拍。名字見 SHOTS。--mode=classic 也能拍（那時沒有果凍與王冠）。
## 存到 .autotest/looks/<風格>/<19.5x9 或 16x9>/<名字>.png。跟設計稿並排：python tools/art/looks/compare.py night
## 掛載點在 Art._ready()（看到 --lookshot 就把這個節點掛到整棵樹最上層，換到開始畫面才不會跟著不見）。

const FLAG := "--lookshot"
const SHOTS_FLAG := "--shots="
const SHOT_DIR := "res://.autotest/looks/"
## 照這個順序拍；start 要換場景，放最後。faces 會存成 faces_00、faces_15、faces_30 三張。
const SHOTS: Array[String] = [
	"battle", "fight", "aim", "land", "crown", "zone", "corner_bl", "corner_tr", "pause", "faces", "walls", "start",
]
const BAD_ARGUMENT_EXIT_CODE := 2
const START_SCENE_PATH := "res://scenes/main/Start.tscn"
## 名字與顆數照設計稿（順序：自己、紅、藍、黃）。
const NAMES: Array[String] = ["米粉湯", "一刀999", "暴走蛋餅", "夜市之王"]
const FIGHT_JELLY: Array[int] = [18, 31, 7, 11]
## 設計稿 battle.py fight() 地上的果凍（X、Z）。
const FIGHT_BITS: Array[Vector2] = [
	Vector2(-7.1, -4.0), Vector2(-1.9, -6.3), Vector2(3.0, -5.2), Vector2(6.9, 1.0),
	Vector2(-6.6, 4.9), Vector2(1.2, 5.6), Vector2(-2.2, -2.9), Vector2(3.9, 6.9),
]
const FIGHT_TIME_LEFT := 41.0
const TAP_FINGER := 1

var _gm: GameManager
var _cfg: GameConfig
var _wanted: Array[String] = []
var _taken := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cfg = Cfg.data
	_wanted.assign(SHOTS)
	for argument in OS.get_cmdline_user_args():
		if not argument.begins_with(SHOTS_FLAG):
			continue
		_wanted.assign(Array(argument.trim_prefix(SHOTS_FLAG).split(",", false)))
		for shot in _wanted:
			if not SHOTS.has(shot):
				push_error("[lookshot] 沒有這張：%s（有 %s）" % [shot, "、".join(SHOTS)])
				get_tree().quit(BAD_ARGUMENT_EXIT_CODE)
				return
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_folder()))
	await _until(func() -> bool: return get_tree().current_scene is GameManager and get_tree().current_scene.is_node_ready(), 20.0)
	_gm = get_tree().current_scene as GameManager
	if _gm == null:
		push_error("[lookshot] 要直接開對戰場景：最前面加 res://scenes/main/Main.tscn")
		get_tree().quit(BAD_ARGUMENT_EXIT_CODE)
		return
	seed(7)
	for i in _gm.characters.size():
		_gm.characters[i].display_name = NAMES[i]
	_stop_everything()
	# 開場的特效預熱跑完、果凍彈完再拍。
	await _wait(1.2)
	for shot in SHOTS:
		if not _wanted.has(shot):
			continue
		if shot != "battle" and shot != "start":
			await _reset()
		await call("_shot_" + shot)
	print("[lookshot] 拍完 %d 張：%s" % [_taken, ProjectSettings.globalize_path(_folder())])
	get_tree().quit()


# ---------- 每一張 ----------

func _shot_battle() -> void:
	await _shot("battle")


## 照設計稿 fight()：自己剛落地砸中藍的，黃的正要砸下來，紅的戴著王冠。
func _shot_fight() -> void:
	var player := _gm.player
	var red := _gm.characters[1]
	var blue := _gm.characters[2]
	var yellow := _gm.characters[3]
	for spot in FIGHT_BITS:
		_add_bit(Vector3(spot.x, 0.0, spot.y))
	_gm.book_spawner.spawn_at(SkillBook.Type.INSTANT, Vector3(6.3, 0.0, 3.7))
	_place(player, Vector3(-5.2, 0.0, 4.6))
	_place(red, Vector3(6.75, 0.0, -3.5))
	_place(blue, Vector3(1.3, 0.0, 1.69))
	_place(yellow, Vector3(-5.75, 0.0, -1.3))
	red.facing = Vector3.BACK
	blue.facing = Vector3(-0.6, 0.0, 0.8)
	_set_jelly(FIGHT_JELLY)
	_wear_crown(red, 5.0)
	player.items.give(PowerItem.Type.SHIELD)
	_gm.match_manager.time_left = FIGHT_TIME_LEFT
	_gm.camera_rig.target = null
	_gm.camera_rig.position = Vector3(0.0, 0.0, _gm.camera_rig._rest_z)
	# 等體型長到該有的大小。
	await _wait(1.0)
	_cast(yellow, Vector3(-5.6, 0.0, -1.0))
	_cast(player, Vector3(-0.1, 0.0, 2.2))
	# 黃的停在半空、正要往下砸。
	await _until(func() -> bool: return yellow.state == SlimeCharacter.State.AIRBORNE and yellow.slash.air_progress() >= 0.74, 3.0)
	yellow.process_mode = Node.PROCESS_MODE_DISABLED
	await _until(func() -> bool: return blue.state == SlimeCharacter.State.KNOCKBACK, 3.0)
	await _until(func() -> bool: return blue.global_position.x >= 3.2 or blue.state != SlimeCharacter.State.KNOCKBACK, 2.0)
	_set_jelly(FIGHT_JELLY)
	await _frames(1)
	await _freeze_and_shot("fight")
	yellow.process_mode = Node.PROCESS_MODE_INHERIT
	_gm.camera_rig.target = player


## 自己按著跳斬鈕拉開瞄準（送真的觸控，搖桿的樣子也一起拍到）。
func _shot_aim() -> void:
	_place(_gm.player, Vector3(-2.0, 0.0, 2.0))
	_place(_gm.characters[2], Vector3(2.2, 0.0, -0.4))
	_gm.camera_rig.snap_to_target()
	await _wait(0.6)
	var stick := _gm.hud.aim_stick
	var from := stick.global_position + stick.size * 0.5
	_touch(from, true)
	await _frames(2)
	for i in 6:
		_drag(from + Vector2(80.0, -48.0) * (i + 1) / 6.0)
		await _frames(1)
	await _wait(0.3)
	await _shot("aim")
	_gm.hud.release_touches()
	_gm.player.slash.cancel_aim()
	_touch(from, false)


## 落地砸中人的那一刻。
func _shot_land() -> void:
	var player := _gm.player
	var red := _gm.characters[1]
	_place(player, Vector3(-3.4, 0.0, 1.4))
	_place(red, Vector3(1.0, 0.0, 0.2))
	_set_jelly([10, 16, 0, 0])
	_gm.camera_rig.snap_to_target()
	await _wait(0.8)
	_cast(player, Vector3(0.2, 0.0, 0.4))
	await _until(func() -> bool: return player.state == SlimeCharacter.State.RECOVERY, 3.0)
	await _until(func() -> bool: return not player.hit_stop.is_active(), 1.0)
	await _frames(3)
	await _freeze_and_shot("land")


func _shot_crown() -> void:
	_place(_gm.player, Vector3(0.0, 0.0, 1.5))
	_place(_gm.characters[1], Vector3(4.0, 0.0, -1.0))
	_place(_gm.characters[2], Vector3(-4.0, 0.0, 0.0))
	_place(_gm.characters[3], Vector3(1.5, 0.0, -4.0))
	_set_jelly([30, 12, 21, 4])
	_wear_crown(_gm.player, _cfg.jelly_crown_hold * 0.6)
	_gm.camera_rig.snap_to_target()
	await _wait(1.2)
	await _shot("crown")


## 縮圈中：搶果凍不縮圈，一樣直接把第一圈縮到一半的樣子畫出來（規則不跑，不會有人死在圈外）。
func _shot_zone() -> void:
	var zone := _gm.safe_zone
	zone._round_centers[0] = Vector3(0.8, 0.0, 0.4)
	_place(_gm.player, Vector3(0.0, 0.0, 1.5))
	_place(_gm.characters[2], Vector3(3.0, 0.0, -1.0))
	_gm.camera_rig.snap_to_target()
	zone._update_circle((_cfg.zone_round_shrink_at[0] + _cfg.zone_round_shrink_end_at[0]) * 0.5)
	await _wait(0.6)
	await _shot("zone")
	zone._update_circle(0.0)


func _shot_corner_bl() -> void:
	_crowd_center()
	var limit := _limit()
	_place(_gm.player, Vector3(-limit, 0.0, limit))
	_gm.camera_rig.snap_to_target()
	await _wait(0.6)
	await _shot("corner_bl")


func _shot_corner_tr() -> void:
	_crowd_center()
	var limit := _limit()
	_place(_gm.player, Vector3(limit, 0.0, -limit))
	_gm.camera_rig.snap_to_target()
	await _wait(0.6)
	await _shot("corner_tr")


## 拍角落時別人站到場中央，不要擠在同一個角落。
func _crowd_center() -> void:
	for i in range(1, _gm.characters.size()):
		_place(_gm.characters[i], Vector3(-4.0 + 2.0 * i, 0.0, 0.0))


func _shot_pause() -> void:
	_gm.pause_match()
	await _real_wait(0.6)
	await _shot("pause")
	_gm.resume_match()


## 四隻並排拉近，各 0、15、30 顆；不拍介面。
func _shot_faces() -> void:
	var rig := _gm.camera_rig
	var saved_fov := rig.camera.fov
	rig.target = null
	rig.position = Vector3(0.0, 0.0, 0.0)
	rig.camera.fov = 14.0
	_gm.hud.hide()
	for amount: int in [0, 15, 30]:
		for i in _gm.characters.size():
			var character := _gm.characters[i]
			_place(character, Vector3(-3.9 + 2.6 * i, 0.0, 1.0))
			character.facing = Vector3.BACK
			character.jelly = amount
		await _wait(1.2)
		await _shot("faces_%02d" % amount)
	_gm.hud.show()
	rig.camera.fov = saved_fov
	rig.target = _gm.player


func _shot_walls() -> void:
	var limit := _limit()
	var spots: Array[Vector3] = [
		Vector3(0.0, 0.0, limit), Vector3(0.0, 0.0, -limit), Vector3(-limit, 0.0, 0.0), Vector3(limit, 0.0, 0.0),
	]
	for i in _gm.characters.size():
		_place(_gm.characters[i], spots[i])
	_gm.camera_rig.snap_to_target()
	await _wait(0.8)
	await _shot("walls")


func _shot_start() -> void:
	var error := get_tree().change_scene_to_file(START_SCENE_PATH)
	assert(error == OK, "[lookshot] 換不到開始畫面")
	await _until(func() -> bool: return get_tree().current_scene is StartScreen, 20.0)
	await _real_wait(1.0)
	await _shot("start")


# ---------- 擺場面 ----------

## 電腦對手、對戰時間、自動出書出箱、果凍規則全部停住，只剩畫面會動。
func _stop_everything() -> void:
	for character in _gm.characters:
		for child in character.get_children():
			if child is AIController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
		character.move_input = Vector2.ZERO
		character.slash.cancel_aim()
	for node: Node in [_gm.match_manager, _gm.book_spawner, _gm.item_spawner, _gm.stage_events, _gm.finisher_director, _gm.safe_zone]:
		node.process_mode = Node.PROCESS_MODE_DISABLED
	_gm.safe_zone.lethal = false
	if _gm.jelly != null:
		_gm.jelly.set_process(false)


## 每一張之前清乾淨：果凍、撿取物、王冠、體型、血、位置。電腦先站到角落去。
func _reset() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	for group: StringName in [JellyBit.GROUP, BookPickup.GROUP, ItemBox.GROUP, SlimeMine.GROUP]:
		for node in get_tree().get_nodes_in_group(group):
			node.queue_free()
	if _gm.jelly != null:
		_gm.jelly._give_crown(null)
	await _until(_everyone_free, 5.0)
	var corner := _cfg.arena_half_size - 1.5
	var spots: Array[Vector3] = [
		Vector3.ZERO, Vector3(corner, 0.0, -corner), Vector3(-corner, 0.0, corner), Vector3(-corner, 0.0, -corner),
	]
	for i in _gm.characters.size():
		var character := _gm.characters[i]
		_place(character, spots[i])
		character.facing = Vector3.BACK
		character.jelly = 0
		character.health.reset()
		character.slash.reset()
		character.items.clear()
		character.inventory.clear()
		character.invuln_left = 0.0
	# 上一張的特效散掉。
	await _wait(1.0)


func _everyone_free() -> bool:
	for character in _gm.characters:
		if character.state != SlimeCharacter.State.FREE or character.hit_stop.is_active():
			return false
	return true


func _set_jelly(amounts: Array[int]) -> void:
	if not _cfg.jelly_mode:
		return
	for i in _gm.characters.size():
		_gm.characters[i].jelly = amounts[i]


func _wear_crown(character: SlimeCharacter, seconds: float) -> void:
	if _gm.jelly == null:
		return
	_gm.jelly._give_crown(character)
	_gm.jelly.crown_left = seconds


func _add_bit(at: Vector3) -> void:
	if _gm.jelly != null:
		_gm.jelly._add_bit(1, FlatPalette.JELLY, at, at, 0.0)


func _place(character: SlimeCharacter, point: Vector3) -> void:
	character.global_position = point
	character.velocity = Vector3.ZERO


func _cast(character: SlimeCharacter, target: Vector3) -> void:
	character.slash.begin_aim()
	character.slash.update_aim(target)
	character.slash.release()


func _limit() -> float:
	return _cfg.arena_half_size - _cfg.body_radius


func _touch(point: Vector2, is_down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = TAP_FINGER
	event.position = get_viewport().get_final_transform() * point
	event.pressed = is_down
	Input.parse_input_event(event)


func _drag(point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = TAP_FINGER
	event.position = get_viewport().get_final_transform() * point
	Input.parse_input_event(event)


# ---------- 拍 ----------

func _folder() -> String:
	var size := Vector2(DisplayServer.window_get_size())
	var aspect := "19.5x9" if size.x / size.y > 1.95 else "16x9"
	return "%s%s/%s/" % [SHOT_DIR, Art.skin().id, aspect]


## 把整個世界停在這一瞬間再拍（特效、飛在空中的人都不動）。
func _freeze_and_shot(shot_name: String) -> void:
	get_tree().paused = true
	await _shot(shot_name)
	get_tree().paused = false


## 強制畫一格再存（視窗被別的視窗整個蓋住時，引擎自己不會畫，等不到）。
func _shot(shot_name: String) -> void:
	await _frames(2)
	RenderingServer.force_draw()
	var path := ProjectSettings.globalize_path(_folder() + shot_name + ".png")
	var error := get_viewport().get_texture().get_image().save_png(path)
	if error != OK:
		push_error("[lookshot] 存不了：%s（%s）" % [path, error_string(error)])
		return
	_taken += 1
	print("[lookshot] %s" % path)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _real_wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _until(condition: Callable, timeout: float) -> void:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
