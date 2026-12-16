extends Node
## 自動試玩（開發驗證用，正常遊玩不會載入）。
## 用法：godot --path . -- --autotest            → 操作、戰鬥、搖桿、打到 11 殺結束
##       godot --path . -- --autotest --timeup   → 跑滿 180 秒、時間到結束
## 會模擬真的鍵盤、滑鼠、觸控事件（走跟玩家一樣的輸入路徑），逐項檢查並截圖到 .autotest/。

const SHOT_DIR := "res://.autotest/"
const TIMEUP_FLAG := "--timeup"
const FAST_FORWARD := 6.0

## 「再來一局」會重新載入場景，這個腳本也會跟著重生，所以結果要用 static 帶過去。
static var _restarted := false
static var _failures: Array[String] = []
static var _passes := 0

var _gm: GameManager
var _cfg: GameConfig
var _player: SlimeCharacter
var _dummy: SlimeCharacter
var _game_clock := 0.0


func _ready() -> void:
	_gm = get_parent() as GameManager
	assert(_gm != null, "Autotest 必須掛在 GameManager 底下")
	_cfg = Cfg.data
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	_run.call_deferred()


func _process(delta: float) -> void:
	_game_clock += delta


func _run() -> void:
	_player = _gm.player
	_dummy = _gm.characters[1]
	await _frames(10)
	if _restarted:
		_test_after_restart()
	elif TIMEUP_FLAG in OS.get_cmdline_user_args():
		await _test_time_up()
		# 按「再來一局」：場景重載，新的一局由新的 Autotest 接手檢查。
		_restarted = true
		_gm.hud.restart_requested.emit()
		return
	else:
		_set_ai_enabled(false)
		await _test_keyboard_move()
		await _test_mouse_slash()
		await _test_cooldown()
		await _test_two_hits_kill()
		await _test_player_death()
		await _test_touch_sticks()
		await _test_match_to_kill_target()
	_report()


# ---------- 各項測試 ----------

func _test_keyboard_move() -> void:
	_park_enemies()
	_place(_player, Vector3(0, 0, 3))
	await _frames(3)
	var start := _player.global_position
	_key(KEY_D, true)
	await _wait(0.5)
	await _shot("01_keyboard_move")
	_key(KEY_D, false)
	await _wait(0.2)
	_check(_player.global_position.x - start.x > 2.0, "WASD 可以移動（往右走了 %.1f 公尺）" % (_player.global_position.x - start.x))
	_check(absf(_player.global_position.z - start.z) < 0.1, "只按 D 不會前後偏移")
	_key(KEY_W, true)
	await _wait(0.4)
	_key(KEY_W, false)
	_check(_player.global_position.z < start.z - 1.5, "按 W 往畫面上方（世界 -Z）走")

	# 撞牆：一直往右走不會走出場地。
	_place(_player, Vector3(_cfg.arena_half_size - 1.5, 0, 0))
	_key(KEY_D, true)
	await _wait(0.6)
	_key(KEY_D, false)
	_check(_player.global_position.x <= _cfg.arena_half_size - _cfg.body_radius + 0.01, "走到邊界會被擋住")


func _test_mouse_slash() -> void:
	_park_enemies()
	_place(_player, Vector3(-4, 0, 1))
	_player.slash.reset()
	await _frames(3)
	var target := Vector3(0, 0, -1)
	_mouse_button(true, _screen_of(target))
	await _hold_mouse(target, 4)
	_check(_player.slash.is_aiming, "按住右鍵進入瞄準")
	_check(_player.slash.aim_target.distance_to(target) < 0.25, "落點跟著滑鼠位置（誤差 %.2f）" % _player.slash.aim_target.distance_to(target))
	await _shot("02_aiming")

	# 射程限制：瞄很遠，落點被拉回最遠射程。
	await _hold_mouse(Vector3(10, 0, 1), 3)
	var reach := _player.flat_distance_to(_player.slash.aim_target)
	_check(absf(reach - _cfg.slash_max_range) < 0.05, "超過射程時落點限制在 %.1f 公尺" % reach)

	# 場地限制：站在邊邊往外瞄，落點不會出界。
	_place(_player, Vector3(-_cfg.arena_half_size + 2.0, 0, 1))
	await _hold_mouse(Vector3(-_cfg.arena_half_size - 3.0, 0, 1), 3)
	_check(_player.slash.aim_target.x >= -_cfg.arena_half_size + _cfg.body_radius - 0.01, "不能指定場地外的落點")

	_place(_player, Vector3(-4, 0, 1))
	var move_start := _player.global_position
	_key(KEY_S, true)
	var hold_until := _game_clock + 0.3
	while _game_clock < hold_until:
		await _hold_mouse(target, 1)
	_check(_player.global_position.z > move_start.z + 0.8 and _player.slash.is_aiming, "可以一邊移動一邊瞄準")
	_key(KEY_S, false)

	_mouse_button(false, _screen_of(target))
	await _frames(3)
	_check(_player.state == SlimeCharacter.State.WINDUP, "放開右鍵開始蓄勢")
	await _shot("03_windup")
	var locked := _player.slash.cast_target
	_mouse_move(_screen_of(Vector3(5, 0, 5)))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.AIRBORNE, 1.0)
	await _wait(0.22)
	_check(_player.visual_height > 1.0, "有跳起來（高度 %.1f）" % _player.visual_height)
	_check(_player.slash.cast_target == locked, "施放後落點鎖定，滑鼠再動也不會改")
	await _shot("04_airborne")
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	await _shot("05_landing")
	_check(_player.global_position.distance_to(locked) < 0.05, "落在鎖定的落點上")
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 1.0)
	_check(_player.state == SlimeCharacter.State.FREE, "落地硬直結束後恢復自由")


func _test_cooldown() -> void:
	# 接在上一項後面：剛放過一次跳斬。
	_check(_player.slash.cooldown_left > 2.5, "施放後進入冷卻（剩 %.2f 秒）" % _player.slash.cooldown_left)
	var before := _player.global_position
	_mouse_button(true, _screen_of(before + Vector3(3, 0, 0)))
	await _frames(3)
	_mouse_button(false, _screen_of(before + Vector3(3, 0, 0)))
	await _frames(5)
	_check(_player.state == SlimeCharacter.State.FREE, "冷卻中放開不會施放")
	await _shot("06_cooldown_ui")

	_player.slash.reset()
	await _frames(2)
	var target := before + Vector3(2, 0, 0)
	_mouse_button(true, _screen_of(target))
	await _frames(3)
	_mouse_button(false, _screen_of(target))
	await _frames(2)
	var cast_at := _game_clock
	await _until(func() -> bool: return _player.slash.is_ready(), 8.0)
	var elapsed := _game_clock - cast_at
	_check(absf(elapsed - _cfg.slash_cooldown) < 0.15, "冷卻時間實測 %.2f 秒（設定 %.1f）" % [elapsed, _cfg.slash_cooldown])


func _test_two_hits_kill() -> void:
	_park_enemies()
	_place(_player, Vector3(-3, 0, 0))
	_place(_dummy, Vector3(0.5, 0, 0))
	_player.slash.reset()
	_player.kills = 0
	await _frames(3)

	# 第一下：落點在假人左邊一點，預期把他往右打飛。
	await _mouse_cast(Vector3(-0.4, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	_check(_dummy.health.hp == _cfg.max_hp - _cfg.slash_damage, "第一下命中：血量剩 %d" % _dummy.health.hp)
	_check(_dummy.hit_stop.is_active() and _player.hit_stop.is_active(), "命中時攻擊者與被打的人都定格（Hit Stop）")
	_check(is_equal_approx(Engine.time_scale, 1.0), "一般命中不動到全域時間")
	await _shot("07_hit_stop")
	var hit_from := _dummy.global_position
	await _until(func() -> bool: return not _dummy.hit_stop.is_active(), 1.0)
	await _wait(0.2)
	_check(_dummy.state == SlimeCharacter.State.KNOCKBACK, "停頓結束後進入擊飛")
	await _shot("08_knockback")
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.FREE, 2.0)
	var pushed := _dummy.global_position.x - hit_from.x
	_check(pushed > _cfg.knockback_distance * 0.8, "被往外擊飛 %.1f 公尺" % pushed)
	_check(absf(_dummy.global_position.z - hit_from.z) < 0.3, "擊飛方向是從落點往外")

	# 第二下：打死。
	_player.slash.reset()
	await _frames(2)
	await _mouse_cast(_dummy.global_position - Vector3(0.8, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	_check(not _dummy.is_alive(), "第二下命中：敵人死亡")
	_check(_player.kills == 1, "擊殺數 +1")
	await _shot("09_kill_freeze")
	await _frames(2)
	_check(Engine.time_scale < 1.0, "擊殺觸發慢動作（time_scale %.2f）" % Engine.time_scale)
	await _until(func() -> bool: return not _dummy.hit_stop.is_active(), 1.0)
	await _frames(4)
	await _shot("10_kill_burst")
	await _until(func() -> bool: return is_equal_approx(Engine.time_scale, 1.0), 2.0)
	_check(is_equal_approx(Engine.time_scale, 1.0), "慢動作結束後時間恢復")

	await _until(func() -> bool: return _dummy.is_alive(), _cfg.respawn_delay + 2.0)
	_check(_dummy.is_alive() and _dummy.health.hp == _cfg.max_hp, "敵人死後復活、血量回滿")
	await _wait(0.2)
	await _shot("11_enemy_respawned")


func _test_player_death() -> void:
	_park_enemies()
	_place(_player, Vector3(0, 0, 0))
	_place(_dummy, Vector3(3, 0, 0))
	await _frames(3)
	var kills_before := _player.kills
	for i in 2:
		_player.slash.cooldown_left = 2.0
		_dummy.slash.reset()
		_dummy.slash.begin_aim()
		_dummy.slash.update_aim(_player.global_position + Vector3(0.5, 0, 0))
		_dummy.slash.release()
		await _frames(6)
		if i == 0:
			await _shot("12_enemy_incoming")
		await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.FREE, 3.0)
		await _until(func() -> bool: return _player.state in [SlimeCharacter.State.FREE, SlimeCharacter.State.DEAD], 3.0)
	_check(not _player.is_alive(), "玩家被打兩下會死")
	_check(_dummy.kills == 1, "AI 的擊殺也有計數")
	await _wait(0.5)
	await _shot("13_player_dead")
	await _until(func() -> bool: return _player.is_alive(), _cfg.respawn_delay + 2.0)
	_check(_player.is_alive() and _player.health.hp == _cfg.max_hp, "玩家死後重新加入戰鬥、血量回滿")
	_check(_player.slash.is_ready(), "復活後跳斬可用")
	_check(_player.kills == kills_before, "死亡不會清掉擊殺數（仍是 %d）" % _player.kills)


func _test_touch_sticks() -> void:
	_park_enemies()
	_place(_player, Vector3(-2, 0, 2))
	_player.slash.reset()
	await _frames(3)
	var left := _stick_center(_gm.hud.move_stick)
	var right := _stick_center(_gm.hud.aim_stick)

	# 左手：往右推。
	_touch(0, left, true)
	_drag(0, left + Vector2(90, 0))
	await _wait(0.3)
	var after_move := _player.global_position
	_check(after_move.x > -1.0, "左搖桿可以移動")

	# 右手同時：往上拉瞄準。左手不放。
	_touch(1, right, true)
	_drag(1, right + Vector2(0, -80))
	await _wait(0.25)
	_check(_player.slash.is_aiming, "右搖桿按住進入瞄準")
	_check(_player.slash.aim_target.z < _player.global_position.z - 4.0, "右搖桿往上 = 落點在角色前方（畫面上方）")
	_check(_player.global_position.x > after_move.x + 0.8, "兩支搖桿同時操作：瞄準時左搖桿照樣移動")
	_check(_gm.hud.move_stick.is_pressed and _gm.hud.aim_stick.is_pressed, "兩支搖桿各認各的手指，互不干擾")
	await _shot("14_two_sticks")

	_touch(1, right + Vector2(0, -80), false)
	await _frames(3)
	_check(_player.state == SlimeCharacter.State.WINDUP, "放開右搖桿施放跳斬")
	_check(_gm.hud.move_stick.is_pressed, "放開右手不影響左搖桿")
	var jump_from := _player.global_position
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 3.0)
	_check(jump_from.z - _player.global_position.z > 4.0, "跳到右搖桿指定的落點（往前 %.1f 公尺）" % (jump_from.z - _player.global_position.z))
	var landed_x := _player.global_position.x
	await _wait(0.3)
	_check(_player.global_position.x > landed_x + 0.8, "落地後左搖桿還按著，繼續移動")
	_touch(0, left + Vector2(90, 0), false)
	await _wait(0.3)
	_check(_player.velocity.length() < 0.1, "放開左搖桿停下")

	# 拉回中心放開 = 取消。
	_player.slash.reset()
	_touch(1, right, true)
	_drag(1, right + Vector2(0, -60))
	await _frames(4)
	_drag(1, right + Vector2(0, -8))
	await _frames(2)
	_touch(1, right + Vector2(0, -8), false)
	await _frames(4)
	_check(_player.state == SlimeCharacter.State.FREE and _player.slash.is_ready(), "右搖桿拉回中心放開會取消，不耗冷卻")


## AI 全開、時間快轉，玩家掛機，直到有人 11 殺。
func _test_match_to_kill_target() -> void:
	for character in _gm.characters:
		character.kills = 0
	_set_ai_enabled(true)
	_gm.feedback.base_time_scale = FAST_FORWARD
	var hits := [0]
	GameEvents.character_hit.connect(func(_v: SlimeCharacter, _a: SlimeCharacter, _d: int, _l: bool) -> void:
		hits[0] += 1)
	var shot_taken := false
	var deadline := Time.get_ticks_msec() + 150000
	while _gm.match_manager.is_running() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if not shot_taken and _gm.match_manager.time_left < _cfg.match_duration - 20.0:
			shot_taken = true
			_gm.feedback.base_time_scale = 1.0
			await _wait(0.3)
			await _shot("15_ai_battle")
			_gm.feedback.base_time_scale = FAST_FORWARD
	_gm.feedback.base_time_scale = 1.0
	var winner := _gm.match_manager.winner
	_check(not _gm.match_manager.is_running(), "對戰會結束")
	_check(hits[0] > 0, "AI 會主動攻擊並命中（共命中 %d 次）" % hits[0])
	var by_kills := winner != null and winner.kills == _cfg.kill_target
	var by_time := winner != null and is_zero_approx(_gm.match_manager.time_left) and winner == _gm.match_manager.get_ranking()[0]
	_check(by_kills or by_time, "勝負判定正確：%s 以 %d 殺獲勝（剩 %.0f 秒，%s）" % [
		winner.display_name, winner.kills, _gm.match_manager.time_left, "先到目標殺數" if by_kills else "時間到最高分",
	])
	_check(_player.controls_locked, "結束後鎖住操作")
	await _real_wait(2.0)
	await _shot("16_result")


## 把目標殺數調到不可能，跑滿 180 秒，確認時間到會結束（平手則進加時再分勝負）。
func _test_time_up() -> void:
	_cfg.kill_target = 999
	_gm.feedback.base_time_scale = FAST_FORWARD
	var saw_overtime := [false]
	_gm.match_manager.overtime_started.connect(func() -> void: saw_overtime[0] = true)
	var deadline := Time.get_ticks_msec() + 240000
	while _gm.match_manager.is_running() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_gm.feedback.base_time_scale = 1.0
	var ranking := _gm.match_manager.get_ranking()
	_check(not _gm.match_manager.is_running(), "180 秒時間到，對戰結束")
	_check(is_zero_approx(_gm.match_manager.time_left), "計時器歸零")
	_check(_gm.match_manager.winner == ranking[0], "擊殺數最高者獲勝（%s，%d 殺）" % [ranking[0].display_name, ranking[0].kills])
	_check(ranking.size() < 2 or ranking[0].kills > ranking[1].kills, "勝者擊殺數唯一最高（有無進加時：%s）" % saw_overtime[0])
	await _real_wait(2.0)
	await _shot("17_time_up_result")


## 「再來一局」之後：應該是一場全新的對戰。
func _test_after_restart() -> void:
	var total_kills := 0
	for character in _gm.characters:
		total_kills += character.kills
	_check(_gm.match_manager.is_running(), "再來一局：新的一場開始了")
	_check(_gm.match_manager.time_left > _cfg.match_duration - 2.0, "再來一局：計時器重設（%.0f 秒）" % _gm.match_manager.time_left)
	_check(total_kills == 0, "再來一局：擊殺數歸零")
	_check(not _player.controls_locked and _player.is_alive(), "再來一局：玩家可以操作")
	_check(is_equal_approx(Engine.time_scale, 1.0), "再來一局：時間速度正常")
	_check(_gm.hud.move_stick.visible and _gm.hud.aim_stick.visible, "再來一局：搖桿回來了")


# ---------- 工具 ----------

func _report() -> void:
	print("[autotest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures.size()])
	for failure in _failures:
		print("[autotest] FAIL: %s" % failure)
	get_tree().quit(1 if not _failures.is_empty() else 0)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passes += 1
		print("[autotest] PASS: %s" % label)
	else:
		_failures.append(label)
		print("[autotest] FAIL: %s" % label)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _real_wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


## 等到條件成立，最多等 timeout 秒（真實時間）。
func _until(condition: Callable, timeout: float) -> void:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := ProjectSettings.globalize_path(SHOT_DIR + shot_name + ".png")
	var error := image.save_png(path)
	if error != OK:
		push_error("截圖失敗：%s" % path)


func _set_ai_enabled(enabled: bool) -> void:
	for character in _gm.characters:
		for child in character.get_children():
			if child is AIController:
				child.process_mode = Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED
				character.move_input = Vector2.ZERO
				character.slash.cancel_aim()


func _place(character: SlimeCharacter, point: Vector3) -> void:
	character.global_position = point
	character.velocity = Vector3.ZERO


## 把所有 AI 移到遠處角落，不干擾單項測試。
func _park_enemies() -> void:
	var corner := _cfg.arena_half_size - 1.5
	var spots: Array[Vector3] = [Vector3(corner, 0, corner), Vector3(-corner, 0, corner), Vector3(corner, 0, -corner)]
	var index := 0
	for character in _gm.characters:
		if character.is_local_player:
			continue
		_place(character, spots[index % spots.size()])
		index += 1


## 用滑鼠右鍵對著 target 放一次跳斬。
func _mouse_cast(target: Vector3) -> void:
	_mouse_button(true, _screen_of(target))
	await _frames(3)
	_mouse_button(false, _screen_of(target))
	await _frames(2)


## 連續幾幀把滑鼠釘在 world_point 上（每幀重送，避免真實游標經過視窗時干擾測試）。
func _hold_mouse(world_point: Vector3, frame_count: int) -> void:
	for i in frame_count:
		_mouse_move(_screen_of(world_point))
		await get_tree().process_frame
	_mouse_move(_screen_of(world_point))


## 世界座標 → 視窗像素座標（輸入事件用的座標系）。
func _screen_of(world_point: Vector3) -> Vector2:
	var canvas_point := _gm.camera_rig.camera.unproject_position(world_point)
	return get_viewport().get_final_transform() * canvas_point


func _stick_center(stick: TouchStick) -> Vector2:
	return get_viewport().get_final_transform() * (stick.global_position + stick.size * 0.5)


func _key(keycode: Key, is_down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.keycode = keycode
	event.pressed = is_down
	Input.parse_input_event(event)


func _mouse_move(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	Input.parse_input_event(event)


func _mouse_button(is_down: bool, point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = is_down
	event.position = point
	event.global_position = point
	Input.parse_input_event(event)


func _touch(index: int, point: Vector2, is_down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = is_down
	Input.parse_input_event(event)


func _drag(index: int, point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	Input.parse_input_event(event)
