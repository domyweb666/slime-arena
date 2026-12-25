extends Node
## 跳斬試跳場（開發用，正常遊玩不會載入）：一塊沙地、自己加幾個電腦對手，當場切四種跳斬樣式比手感（SlashStyle）。
## 大家倒下會自己再站起來、時間不走、不縮圈、不出書與道具，可以一直試。
## 玩：godot --path . res://scenes/debug/SlashLab.tscn -- --slash-lab        （加 --fighters=4～10 改人數，預設 6）
##   鍵盤 0／1／2／3 切樣式，C 切「冷卻照常／不用等」（只有自己），M 開關聲音（預設關）。其他操作跟平常一樣。
## 拍連續格：godot --path . --fixed-fps 60 res://scenes/debug/SlashLab.tscn -- --slash-lab-shots
##   每一格存到 .autotest/slashlab/<組名>/，再用 tools/slash_strip.py 拼成橫條圖。加 --only=組名,組名 只拍那幾組。
## 量格數：godot --path . res://scenes/debug/SlashLab.tscn -- --slash-lab-fps      （十個人一起砸，四種樣式各量一段）

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const PLAY_FLAG := "--slash-lab"
const SHOTS_FLAG := "--slash-lab-shots"
const FPS_FLAG := "--slash-lab-fps"
const MATCH_SCENE_PATH := "res://scenes/main/Main.tscn"
const SHOT_DIR := "res://.autotest/slashlab/"
const DEFAULT_FIGHTERS := 6
const ARENA_DIAMETER := 20.0
## 試跳場裡每個人幾條命（倒下就再站起來，等於不會出局）。
const LAB_LIVES := 9999
## 連續格：放開後拍到落地收招完再多拍幾秒；每幾格拍一張；蓄力那段每幾格拍一張。
const SHOT_TAIL := 0.5
const SHOT_EVERY := 3
const SHOT_CHARGE_EVERY := 12
## 量格數：每種樣式先暖幾秒、量幾秒；十個人每隔幾秒一起砸一次。
const FPS_WARM := 2.0
const FPS_MEASURE := 12.0
const FPS_SLAM_EVERY := 1.4

var _gm: GameManager
var _me: SlimeCharacter
var _still := false
var _free_cooldown := false
var _label: Label
var _help: Label


func _ready() -> void:
	var arguments := OS.get_cmdline_user_args()
	if not (PLAY_FLAG in arguments or SHOTS_FLAG in arguments or FPS_FLAG in arguments):
		push_error("跳斬試跳場要加 %s（玩）、%s（拍連續格）或 %s（量格數）" % [PLAY_FLAG, SHOTS_FLAG, FPS_FLAG])
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	if SHOTS_FLAG in arguments:
		_run_shots.call_deferred()
	elif FPS_FLAG in arguments:
		_run_fps.call_deferred()
	else:
		_run_play.call_deferred()


func _exit_tree() -> void:
	SlashStyle.set_current(SlashStyle.DEFAULT)


# ---------- 玩 ----------

func _run_play() -> void:
	var fighters := DEFAULT_FIGHTERS
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(Cfg.FIGHTERS_FLAG + "="):
			fighters = Cfg.data.fighter_count
	await _open(fighters, ARENA_DIAMETER, false)
	_build_overlay()
	_refresh_overlay()


func _process(_delta: float) -> void:
	if _gm == null:
		return
	# 按了「再來一局」之類換過場景：重新接上。
	if not is_instance_valid(_gm) or get_tree().current_scene != _gm:
		if get_tree().current_scene is GameManager:
			_adopt(get_tree().current_scene as GameManager)
		return
	# 時間不走：不會縮圈、不會時間到、倒下的人一直可以再站起來。
	_gm.match_manager.time_left = Cfg.data.match_duration
	if _free_cooldown and is_instance_valid(_me):
		_me.slash.cooldown_left = 0.0


func _unhandled_key_input(event: InputEvent) -> void:
	if _label == null or not event.is_pressed() or event.is_echo():
		return
	var key := (event as InputEventKey).physical_keycode
	match key:
		KEY_0, KEY_KP_0:
			SlashStyle.set_current(SlashStyle.Kind.CURRENT)
		KEY_1, KEY_KP_1:
			SlashStyle.set_current(SlashStyle.Kind.HEAVY)
		KEY_2, KEY_KP_2:
			SlashStyle.set_current(SlashStyle.Kind.CRACK)
		KEY_3, KEY_KP_3:
			SlashStyle.set_current(SlashStyle.Kind.CHARGE)
		KEY_C:
			_free_cooldown = not _free_cooldown
		KEY_M:
			var bus := AudioServer.get_bus_index(&"Master")
			AudioServer.set_bus_mute(bus, not AudioServer.is_bus_mute(bus))
		_:
			return
	_refresh_overlay()


## 角落的大字：現在是哪一種、按鍵說明。用系統的中文字型（專案的字型只收遊戲裡用到的字）。
func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.name = "SlashLabOverlay"
	layer.layer = 90
	add_child(layer)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft JhengHei", "PingFang TC", "Noto Sans CJK TC", "Noto Sans TC"])
	font.font_weight = 700
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.position.y = 84.0
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	layer.add_child(box)
	_label = _make_label(font, 46, Color("fef3c0"))
	box.add_child(_label)
	_help = _make_label(font, 20, Color.WHITE)
	box.add_child(_help)


func _make_label(font: Font, size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_override(&"font", font)
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_color_override(&"font_outline_color", Color("221c1a"))
	label.add_theme_constant_override(&"outline_size", maxi(size / 4, 6))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _refresh_overlay() -> void:
	if _label == null:
		return
	_label.text = "跳斬樣式：%s" % SlashStyle.NAMES[SlashStyle.current]
	var muted := AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Master"))
	var lines := "按 0／1／2／3 切樣式　　C 冷卻：%s　　M 聲音：%s" % ["不用等" if _free_cooldown else "照常", "關" if muted else "開"]
	lines += "\n滑鼠右鍵按住瞄準、放開跳斬；左鍵普攻；WASD 移動"
	if SlashStyle.charging():
		lines += "\n蓄力：右鍵按住不放，腳下的圈填滿再放開"
	_help.text = lines


# ---------- 開場 ----------

## 開一場。still = 電腦不動、不復活（拍照與量格數用）。
func _open(fighters: int, diameter: float, still: bool) -> void:
	_still = still
	_gm = null
	LeagueProgress.playing = false
	MatchRules.next = MatchRules.create(fighters, 0, diameter, LAB_LIVES)
	get_tree().change_scene_to_file(MATCH_SCENE_PATH)
	await _wait(0.2)
	await _until(func() -> bool: return get_tree().current_scene is GameManager, 10.0)
	assert(get_tree().current_scene is GameManager, "跳斬試跳場：對戰場景開不起來")
	_adopt(get_tree().current_scene as GameManager)
	if still:
		_gm.hud._show_notice("", Color.WHITE, 0.0)
		await _wait(0.4)


func _adopt(gm: GameManager) -> void:
	_gm = gm
	_me = gm.player
	gm.safe_zone.lethal = false
	var off: Array[Node] = [gm.finisher_director, gm.book_spawner, gm.item_spawner]
	if _still:
		off.append(gm.respawn_manager)
		for character in gm.characters:
			for child in character.get_children():
				if child is AIController:
					off.append(child)
		for crate in gm.arena.get_crates():
			crate.global_position.y = -50.0
	for system in off:
		system.process_mode = Node.PROCESS_MODE_DISABLED


func _put(index: int, at: Vector3, hp := 100) -> void:
	var character := _gm.characters[index]
	character.global_position = at
	character.velocity = Vector3.ZERO
	character.invuln_left = 0.0
	character.health.max_hp = maxi(hp, 100)
	character.health.hp = hp
	character.facing = Vector3.BACK
	character.move_input = Vector2.ZERO
	character.slash.cooldown_left = 0.0


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _until(done: Callable, limit: float) -> void:
	var clock := 0.0
	while not done.call() and clock < limit:
		await get_tree().process_frame
		clock += get_process_delta_time() / maxf(Engine.time_scale, 0.001)


# ---------- 拍連續格 ----------

## 一組：名字、樣式、對手站哪（相對於落點）與血量、要不要先蓄滿。
func _shot_sets() -> Array[Dictionary]:
	var sets: Array[Dictionary] = []
	var two: Array = [[Vector3(0.9, 0.0, 0.3), 100], [Vector3(-0.8, 0.0, -1.0), 100]]
	var dying: Array = [[Vector3(0.9, 0.0, 0.3), 50], [Vector3(-0.8, 0.0, -1.0), 100]]
	for style in SlashStyle.NAMES.size():
		sets.append({"name": "s%d_miss" % style, "style": style, "victims": [], "charge": false})
		sets.append({"name": "s%d_hit" % style, "style": style, "victims": two, "charge": false})
		sets.append({"name": "s%d_kill" % style, "style": style, "victims": dying, "charge": false})
	sets.append({"name": "s3_full_hit", "style": 3, "victims": two, "charge": true})
	sets.append({"name": "s3_full_miss", "style": 3, "victims": [], "charge": true})
	return sets


func _run_shots() -> void:
	var only: Array[String] = []
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			only.assign(Array(argument.trim_prefix("--only=").split(",", false)))
	for shot_set in _shot_sets():
		if only.is_empty() or shot_set["name"] in only:
			await _take_set(shot_set)
	await _take_crowd()
	print("[slashlab] 連續格拍完")
	get_tree().quit()


func _take_set(shot_set: Dictionary) -> void:
	seed(11)
	SlashStyle.set_current(shot_set["style"])
	await _open(4, ARENA_DIAMETER, true)
	var from := Vector3(-2.0, 0.0, 0.5)
	var jump := Vector3(4.0, 0.0, 0.0)
	if shot_set["charge"]:
		# 蓄滿跳得比較遠：起點往左挪，落點才還在場內。
		from = Vector3(-5.0, 0.0, 0.5)
		jump = Vector3(Cfg.data.slash_max_range * (1.0 + SlashStyle.CHARGE_RANGE), 0.0, 0.0)
	for i in range(1, _gm.characters.size()):
		_put(i, Vector3(-7.0 + i, 0.0, -8.5))
	_put(0, from)
	_me.facing = Vector3.RIGHT
	var victims: Array = shot_set["victims"]
	for i in victims.size():
		_put(i + 1, from + jump + victims[i][0], victims[i][1])
	_gm.camera_rig.snap_to_target()
	await _wait(0.7)
	var dir := ProjectSettings.globalize_path(SHOT_DIR + shot_set["name"] + "/")
	DirAccess.make_dir_recursive_absolute(dir)
	for old in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + old)
	var log_lines: Array[String] = []
	var frame := 0
	if shot_set["charge"]:
		# 模擬按住：瞄準按著不放，蓄滿之後多按一下再放開。
		var hold := SlashStyle.CHARGE_DELAY + SlashStyle.CHARGE_FULL + 0.15
		var held := 0.0
		_me.slash.begin_aim()
		while held < hold:
			_me.slash.update_aim(_me.global_position + jump * 3.0)
			if frame % SHOT_CHARGE_EVERY == 0:
				await _save_frame(dir, frame, log_lines, "蓄力")
			await get_tree().process_frame
			held += get_process_delta_time()
			frame += 1
		_me.slash.update_aim(_me.global_position + jump * 3.0)
		_me.slash.release()
	else:
		_me.slash.release_toward(jump)
	assert(_me.state == SlimeCharacter.State.WINDUP, "跳斬試跳場：沒有跳出去")
	var start := frame
	var tail := -1
	var names := {SlimeCharacter.State.WINDUP: "蓄勢", SlimeCharacter.State.RECOVERY: "收招", SlimeCharacter.State.FREE: "結束"}
	var air_names: Array[String] = ["上升", "停頓", "下墜"]
	while true:
		var phase: String = names.get(_me.state, "")
		if _me.state == SlimeCharacter.State.AIRBORNE:
			phase = air_names[_me.slash.air_phase()]
		if (frame - start) % SHOT_EVERY == 0:
			await _save_frame(dir, frame - start, log_lines, phase, start > 0)
		await get_tree().process_frame
		frame += 1
		if tail < 0 and _me.state == SlimeCharacter.State.FREE:
			tail = frame
		if tail >= 0 and frame - tail >= roundi(SHOT_TAIL * 60.0):
			break
	var log_file := FileAccess.open(dir + "frames.txt", FileAccess.WRITE)
	log_file.store_string("\n".join(log_lines))
	log_file.close()
	print("[slashlab] %s：%d 張，蓄勢 %.3f 滯空 %.3f 收招 %.3f 半徑 %.2f" % [
		shot_set["name"], log_lines.size(), _me.slash.windup_time(), _me.slash._air_time, _me.slash.recovery_time(), _me.slash.cast_radius(),
	])
	Engine.time_scale = 1.0
	await _wait(0.3)


## 存一格，記下這一格是放開後第幾格、哪一段、離地多高。after_charge = 前面有蓄力那段（檔名排在後面）。
func _save_frame(dir: String, frame: int, log_lines: Array[String], phase: String, after_charge := false) -> void:
	await DrawnFrame.wait(get_tree())
	var image := get_viewport().get_texture().get_image()
	var file := "%s%03d.png" % ["b" if after_charge or phase != "蓄力" else "a", frame]
	image.save_png(dir + file)
	log_lines.append("%s\t%d\t%s\t%.2f\t%.3f" % [file, frame, phase, _me.visual_height, Engine.time_scale])


## 十個人同時往中間砸（樣式 2），拍塵土最多的那幾格，看人還看不看得到。
func _take_crowd() -> void:
	for style in [0, 2]:
		SlashStyle.set_current(style)
		await _open(10, 28.0, true)
		_ring_up(5.0)
		_gm.camera_rig.snap_to_target()
		await _wait(0.6)
		_slam_all(3.2)
		# 大家同一刻落地會互相打飛，等不到「收招」：等到離地、再等到不在空中。
		await _until(func() -> bool: return _me.state == SlimeCharacter.State.AIRBORNE, 2.0)
		await _until(func() -> bool: return _me.state != SlimeCharacter.State.AIRBORNE, 2.0)
		var dir := ProjectSettings.globalize_path(SHOT_DIR + "crowd/")
		DirAccess.make_dir_recursive_absolute(dir)
		for i in 4:
			await _wait(0.08)
			await DrawnFrame.wait(get_tree())
			get_viewport().get_texture().get_image().save_png("%ss%d_%d.png" % [dir, style, i])
		Engine.time_scale = 1.0


## 大家圍成一圈、面向中間。
func _ring_up(radius: float) -> void:
	for i in _gm.characters.size():
		var at := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / _gm.characters.size()) * radius
		_put(i, at, 9999)
		_gm.characters[i].state = SlimeCharacter.State.FREE
		_gm.characters[i].visual_height = 0.0


## 每個人都往中間跳 distance 公尺。
func _slam_all(distance: float) -> void:
	var jumped := 0
	if get_tree().paused:
		push_error("跳斬試跳場：對戰被暫停了，先繼續")
		_gm.resume_match()
	for character in _gm.characters:
		character.slash.cooldown_left = 0.0
		jumped += int(character.slash.release_toward(-character.global_position.normalized() * distance))
	if jumped < _gm.characters.size():
		push_error("跳斬試跳場：%d 個人裡只有 %d 個跳出去（玩家 state %d、鎖住 %s、無敵 %.2f）" % [
			_gm.characters.size(), jumped, _me.state, _me.controls_locked, _me.invuln_left,
		])


# ---------- 量格數 ----------

func _run_fps() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var results: Array[String] = []
	# 0 量兩次（頭尾各一次），看量測本身會飄多少。
	for style: int in [0, 1, 2, 3, 0]:
		SlashStyle.set_current(style)
		await _open(10, 28.0, true)
		_ring_up(5.0)
		_gm.camera_rig.snap_to_target()
		var frames := 0
		var slams := 0
		var worst := 0.0
		var clock := 0.0
		var next_slam := 0.3
		var last := Time.get_ticks_usec()
		var measured := 0.0
		while clock < FPS_WARM + FPS_MEASURE:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			var real := (now - last) / 1000000.0
			last = now
			clock += real
			if clock >= next_slam:
				next_slam += FPS_SLAM_EVERY
				_ring_up(5.0)
				_slam_all(3.2)
				slams += 1
			if clock >= FPS_WARM:
				frames += 1
				measured += real
				worst = maxf(worst, real)
		var line := "樣式 %d：平均每秒 %.1f 格，最慢一格 %.1f 毫秒（%d 格、十個人一起砸 %d 次）" % [style, frames / measured, worst * 1000.0, frames, slams]
		results.append(line)
		print("[slashlab-fps] " + line)
		Engine.time_scale = 1.0
	var file := FileAccess.open(ProjectSettings.globalize_path("res://.autotest/slashlab_fps.txt"), FileAccess.WRITE)
	file.store_string("\n".join(results) + "\n")
	file.close()
	get_tree().quit()
