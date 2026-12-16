extends Node
## 自動試玩（開發驗證用，正常遊玩不會載入）。
## 用法：godot --path . -- --autotest            → 操作、戰鬥、搖桿、無敵、技能書、縮圈、草叢、打到 11 殺結束
##       godot --path . -- --autotest --timeup   → 跑滿 180 秒、時間到結束
## 會模擬真的鍵盤、滑鼠、觸控事件（走跟玩家一樣的輸入路徑），逐項檢查並截圖到 .autotest/。

const SHOT_DIR := "res://.autotest/"
const TIMEUP_FLAG := "--timeup"
const FAST_FORWARD := 6.0
## 史萊姆身體（翻滾、無敵閃爍都作用在這個節點）在 SlimeVisual 底下的路徑。
const SPIN_PATH := ^"HeightPivot/Yaw/Lean/Squash/Spin"

## 「再來一局」會重新載入場景，這個腳本也會跟著重生，所以結果要用 static 帶過去。
static var _restarted := false
static var _failures: Array[String] = []
static var _passes := 0

var _gm: GameManager
var _cfg: GameConfig
var _player: SlimeCharacter
var _dummy: SlimeCharacter
var _game_clock := 0.0
## 縮圈測試用：每一次圈外扣血的紀錄 { "victim", "damage", "at" }。
var _zone_hits: Array[Dictionary] = []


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
		# 單項測試期間對戰時間不走（不縮圈）、不自動出書，才不會互相干擾。
		_set_match_clock_enabled(false)
		await _test_keyboard_move()
		await _test_mouse_slash()
		await _test_cooldown()
		await _test_two_hits_kill()
		await _test_player_death()
		await _test_touch_sticks()
		await _test_respawn_invuln()
		await _test_book_instant()
		await _test_book_double()
		await _test_book_shock()
		await _test_book_lethal()
		await _test_book_chain()
		await _test_book_pickup()
		await _test_safe_zone()
		await _test_grass_stealth()
		await _test_aim_color_invulnerable()
		await _test_knockback_toward_edge()
		_set_match_clock_enabled(true)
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
	_check(absf(_dummy.global_position.z - hit_from.z) < 0.3, "擊飛方向往場地邊緣")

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
	# 假人上一項剛復活，還在無敵（放不出跳斬）；這一項要他馬上出手。
	_dummy.invuln_left = 0.0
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
	# 玩家上一項剛復活，還在無敵（放不出跳斬）；這一項要測搖桿施放。
	_player.invuln_left = 0.0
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


## 復活無敵：打不到、放不出跳斬、身體閃爍；時間到恢復。順便看隨機復活點。
func _test_respawn_invuln() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-3, 0, 0))
	_ready_fighter(_dummy, Vector3(1, 0, 0))
	await _frames(3)
	# 直接把假人打死，等他復活。
	_dummy.receive_hit(_player, _cfg.max_hp, Vector3.RIGHT)
	await _until(func() -> bool: return _dummy.is_alive(), _cfg.respawn_delay + 2.0)
	var respawned_at := _game_clock
	var spot := _dummy.global_position
	var edge := _cfg.arena_half_size - RespawnManager.EDGE_MARGIN + 0.01
	_check(_dummy.is_invulnerable(), "復活後進入無敵（剩 %.2f 秒）" % _dummy.invuln_left)
	_check(
		_gm.safe_zone.is_inside(spot) and absf(spot.x) <= edge and absf(spot.z) <= edge,
		"隨機復活點在安全區與場地內（%.1f, %.1f）" % [spot.x, spot.z],
	)
	_check(
		not _cast(_dummy, spot) and _dummy.state == SlimeCharacter.State.FREE,
		"無敵中自己放不出跳斬",
	)

	# 玩家趁他無敵跳過去砸他。站在他靠場地中心的那一側，才不會站到牆外。
	var side := Vector3.LEFT
	var toward_center := Vector3(-spot.x, 0.0, -spot.z)
	if toward_center.length() > 0.5:
		side = toward_center.normalized()
	_ready_fighter(_player, spot + side * 2.5)
	_gm.camera_rig.snap_to_target()
	_cast(_player, spot + side * 0.8)
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.AIRBORNE, 1.0)
	await _shot("18_invuln_slash")
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	_check(
		_dummy.is_invulnerable() and _dummy.health.hp == _cfg.max_hp and _dummy.state == SlimeCharacter.State.FREE,
		"無敵中被跳斬砸到：不扣血、不被擊飛（血量 %d）" % _dummy.health.hp,
	)

	# 等無敵結束，期間看身體有沒有在閃。
	var spin := _dummy.visual.get_node(SPIN_PATH) as Node3D
	var seen_hidden := false
	var guard := Time.get_ticks_msec() + 4000
	while _dummy.is_invulnerable() and Time.get_ticks_msec() < guard:
		seen_hidden = seen_hidden or not spin.visible
		await get_tree().process_frame
	var invuln_time := _game_clock - respawned_at
	_check(
		absf(invuln_time - _cfg.respawn_invuln_time) < 0.15,
		"無敵持續 %.2f 秒（設定 %.1f）" % [invuln_time, _cfg.respawn_invuln_time],
	)
	await _frames(2)
	_check(seen_hidden and spin.visible, "無敵時身體閃爍，結束後恢復顯示")

	await _settle()
	_ready_fighter(_player, _dummy.global_position + side * 2.5)
	var hp_before := _dummy.health.hp
	_cast(_player, _dummy.global_position + side * 0.8)
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	_check(
		_dummy.health.hp == hp_before - _cfg.slash_damage,
		"無敵結束後照常被打（血量 %d）" % _dummy.health.hp,
	)
	await _settle()
	_dummy.slash.reset()
	_check(_cast(_dummy, _dummy.global_position), "無敵結束後可以出手")
	await _settle()


## 瞬發跳斬：幾乎立刻到、不翻滾、跳得低。
func _test_book_instant() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-3, 0, 0))
	_gm.camera_rig.snap_to_target()
	_player.inventory.add(SkillBook.Type.INSTANT)
	await _frames(2)
	var target := Vector3(2, 0, 0)
	_cast(_player, target)
	var released_at := _game_clock
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	var flight := _game_clock - released_at
	_check(flight < 0.3, "瞬發跳斬：5 公尺從放開到落地 %.2f 秒（少於 0.3）" % flight)
	_check(_player.global_position.distance_to(target) < 0.05, "瞬發跳斬：照樣落在指定的落點")
	await _settle()

	# 再放一次，放慢時間看空中的樣子：不翻滾、跳得低。
	_player.slash.reset()
	_gm.feedback.base_time_scale = 0.15
	_cast(_player, Vector3(-4, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.AIRBORNE, 2.0)
	var spin := _player.visual.get_node(SPIN_PATH) as Node3D
	var was_instant := _player.slash.is_instant_cast()
	var max_spin := 0.0
	var max_height := 0.0
	var shot_taken := false
	var guard := Time.get_ticks_msec() + 5000
	while _player.state == SlimeCharacter.State.AIRBORNE and Time.get_ticks_msec() < guard:
		max_spin = maxf(max_spin, absf(spin.rotation.x))
		max_height = maxf(max_height, _player.visual_height)
		if not shot_taken and _player.slash.air_progress() > 0.4:
			shot_taken = true
			await _shot("19_instant_slash")
		await get_tree().process_frame
	_gm.feedback.base_time_scale = 1.0
	_check(
		was_instant and max_spin < 0.01 and max_height > 0.1 and max_height <= _cfg.instant_jump_height + 0.01,
		"瞬發跳斬：空中不翻滾、跳得低（最高 %.2f 公尺）" % max_height,
	)
	await _settle()
	_player.inventory.clear()


## 二段跳斬：一次冷卻內兩下，第二下不重置冷卻。
func _test_book_double() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-4, 0, 0))
	_gm.camera_rig.snap_to_target()
	_player.inventory.add(SkillBook.Type.DOUBLE)
	await _frames(2)
	_cast(_player, Vector3(-1, 0, 0))
	var first_at := _game_clock
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 3.0)
	var left_after_first := _player.slash.cooldown_left
	_check(
		_player.slash.has_followup() and _player.can_slash() and left_after_first > 2.0,
		"二段跳斬：第一下落地後還在冷卻（剩 %.2f 秒）也能立刻再放" % left_after_first,
	)
	await _frames(2)
	_check(is_zero_approx(_gm.hud.aim_stick.cooldown_ratio), "二段跳斬：瞄準搖桿顯示可用")
	await _shot("20_double_followup")
	left_after_first = _player.slash.cooldown_left
	_check(_cast(_player, Vector3(2, 0, 0)), "二段跳斬：第二下放得出來")
	await _frames(2)
	_check(_player.slash.cooldown_left < left_after_first, "二段跳斬：第二下不重置冷卻")
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 3.0)
	var expected := _cfg.slash_cooldown - (_game_clock - first_at)
	var left := _player.slash.cooldown_left
	_check(
		not _player.slash.is_ready() and absf(left - expected) < 0.1,
		"二段跳斬：第二下之後進冷卻，剩餘冷卻接續第一下（剩 %.2f，從第一下算應剩 %.2f）" % [left, expected],
	)
	_check(
		not _cast(_player, Vector3(0, 0, 2)) and _player.state == SlimeCharacter.State.FREE,
		"二段跳斬：第三下放不出來",
	)
	_player.inventory.clear()


## 震盪跳斬：被打沒死的人，擊飛落地後暈比較久。
func _test_book_shock() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-3, 0, 0))
	_ready_fighter(_dummy, Vector3(0.5, 0, 0))
	_gm.camera_rig.snap_to_target()
	_player.inventory.add(SkillBook.Type.SHOCK)
	await _frames(2)
	_cast(_player, Vector3(-0.4, 0, 0))
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.STUNNED, 3.0)
	var stunned_at := _game_clock
	var stun := _dummy.stun_left()
	_check(
		_dummy.health.hp == _cfg.max_hp - _cfg.slash_damage and absf(stun - _cfg.shock_stun_time) < 0.1,
		"震盪跳斬：被打的人落地後眩暈 %.2f 秒（設定 %.1f）" % [stun, _cfg.shock_stun_time],
	)
	await _wait(0.3)
	await _shot("21_shock_stun")
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.FREE, 3.0)
	var stunned_for := _game_clock - stunned_at
	_check(
		absf(stunned_for - _cfg.shock_stun_time) < 0.15,
		"震盪跳斬：暈完恢復自由（實際暈了 %.2f 秒）" % stunned_for,
	)
	await _settle()
	_player.inventory.clear()


## 致命跳斬：滿血一擊必殺，打中一次書就用掉。
func _test_book_lethal() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-3, 0, 0))
	_ready_fighter(_dummy, Vector3(0.5, 0, 0))
	_gm.camera_rig.snap_to_target()
	_player.inventory.add(SkillBook.Type.LETHAL)
	await _frames(2)
	var kills_before := _player.kills
	_cast(_player, Vector3(-0.4, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	_check(
		not _dummy.is_alive() and _player.kills == kills_before + 1,
		"致命跳斬：滿血的人一擊死亡",
	)
	_check(
		_cfg.lethal_book_single_use and not _player.inventory.has_book(SkillBook.Type.LETHAL),
		"致命跳斬：打中一次後這本書用掉",
	)
	await _shot("22_lethal_kill")
	await _settle()
	_player.inventory.clear()


## 連鎖跳斬：這一下有擊殺，冷卻中立刻再得到一次出手。
func _test_book_chain() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-3, 0, 0))
	_ready_fighter(_dummy, Vector3(0.5, 0, 0))
	_dummy.health.take_damage(_cfg.max_hp - 10)
	_gm.camera_rig.snap_to_target()
	_player.inventory.add(SkillBook.Type.CHAIN)
	await _frames(2)
	_cast(_player, Vector3(-0.4, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	var killed := not _dummy.is_alive()
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 4.0)
	var slash := _player.slash
	_check(
		killed and slash.is_ready() and slash.has_followup() and slash.cooldown_left > 0.0,
		"連鎖跳斬：擊殺後還在冷卻（剩 %.2f 秒）就能再出手" % slash.cooldown_left,
	)
	await _shot("23_chain_ready")
	# 接著對空地放：這一下沒有擊殺，就不會再連下去。
	_check(_cast(_player, Vector3(-3, 0, 3)), "連鎖跳斬：擊殺後的那一下放得出來")
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 4.0)
	_check(
		not slash.is_ready() and not slash.has_followup(),
		"連鎖跳斬：那一下沒有擊殺就不再連鎖，回到冷卻（剩 %.2f 秒）" % slash.cooldown_left,
	)
	await _settle()
	_player.inventory.clear()


## 撿書：走過去撿到、書消失、HUD 列出；同一本不重複撿；死亡清空。
func _test_book_pickup() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-3, 0, 2))
	_gm.camera_rig.snap_to_target()
	var shock := SkillBook.Type.SHOCK
	var book := _gm.book_spawner.spawn_at(shock, Vector3(0, 0, 2))
	await _wait(0.5)
	_check(
		book.is_in_group(BookPickup.GROUP) and not _player.inventory.has_book(shock),
		"技能書出現在地上，還沒走到不會撿到",
	)
	await _shot("24_book_on_ground")
	_key(KEY_D, true)
	await _until(func() -> bool: return _player.inventory.has_book(shock), 2.0)
	_key(KEY_D, false)
	_check(_player.inventory.has_book(shock), "走過去撿到技能書")
	await _wait(0.3)
	_check(not is_instance_valid(book), "撿到後地上的書消失")
	var names := _hud_book_names()
	_check(names.size() == 1 and names[0] == SkillBook.display_name(shock), "HUD 列出持有的書：%s" % [names])
	var banner := _hud_label("Banner")
	_check(
		banner.visible and banner.text.begins_with("取得 %s" % SkillBook.display_name(shock)),
		"撿到時跳出橫幅：%s" % banner.text,
	)
	await _shot("25_book_picked_hud")

	# 同一本再出一本：走過去不會被撿走。
	var again := _gm.book_spawner.spawn_at(shock, _player.global_position + Vector3(2.5, 0, 0))
	var closest := INF
	_key(KEY_D, true)
	var walk_until := _game_clock + 0.8
	while _game_clock < walk_until and is_instance_valid(again):
		closest = minf(closest, _player.flat_distance_to(again.global_position))
		await get_tree().process_frame
	_key(KEY_D, false)
	await _frames(3)
	_check(
		is_instance_valid(again) and closest < _cfg.book_pickup_radius * 0.5,
		"已經有的書走過去不會被撿走（最近走到 %.2f 公尺）" % closest,
	)
	if is_instance_valid(again):
		again.queue_free()

	# 五本全拿：HUD 與頭上的色點排得下。致命的說明最長，留到最後拿，順便看橫幅排不排得下。
	for type in SkillBook.all_types():
		if type != SkillBook.Type.LETHAL:
			_player.inventory.add(type)
	_player.inventory.add(SkillBook.Type.LETHAL)
	await _wait(0.4)
	_check(_hud_book_names().size() == SkillBook.all_types().size(), "可以同時持有多本，HUD 全部列出")
	await _shot("26_hud_all_books")

	# 死亡清空。
	_dummy.invuln_left = 0.0
	_player.receive_hit(_dummy, _cfg.max_hp, Vector3.LEFT)
	_check(not _player.is_alive() and _player.inventory.list().is_empty(), "死亡後技能書清空")
	await _frames(3)
	_check(_hud_book_names().is_empty(), "死亡後 HUD 的持有書清單也清空")
	await _settle()


## 縮圈：半徑照時間表、圈外扣血、死在圈外不算擊殺、復活在圈內、HUD 提示。
func _test_safe_zone() -> void:
	await _settle()
	var zone := _gm.safe_zone
	# 站位避開草叢（(1.5, -3) 會落在草叢裡，玩家看不到，截圖上就少一隻）。
	var inside_spots: Array[Vector3] = [Vector3(-1.5, 0, -3), Vector3(0.2, 0, -3.8)]
	var spot_index := 0
	for character in _gm.characters:
		if character.is_local_player or character == _dummy:
			continue
		_ready_fighter(character, inside_spots[spot_index % inside_spots.size()])
		spot_index += 1
	_ready_fighter(_player, Vector3(0, 0, 1.5))
	_ready_fighter(_dummy, Vector3(0, 0, -1.2))
	_gm.camera_rig.snap_to_target()

	var started := [0]
	zone.shrink_started.connect(func() -> void: started[0] += 1)
	var full := _cfg.arena_half_size * 1.42 + 0.5
	var mid := _cfg.zone_mid_radius
	var last := _cfg.zone_final_radius
	var first_start := _cfg.zone_start_delay
	var first_end := first_start + _cfg.zone_shrink_duration
	var second_start := first_end + _cfg.zone_hold_duration
	var second_end := second_start + _cfg.zone_shrink_duration
	var hold_middle := first_end + _cfg.zone_hold_duration * 0.5

	await _check_zone_radius(0.0, full, "開場涵蓋全場")
	var corner := _cfg.arena_half_size
	_check(zone.is_inside(Vector3(corner, 0, corner)), "開場時場地最角落也在安全區內")
	await _check_zone_radius(first_start - 1.0, full, "開始縮之前不變")
	_check(started[0] == 0, "還沒開始縮之前不會跳提示")
	await _check_zone_radius(first_start + _cfg.zone_shrink_duration * 0.5, (full + mid) * 0.5, "第一次縮到一半")
	var banner := _hud_label("Banner")
	_check(
		started[0] == 1 and banner.visible and banner.text == GameHUD.ZONE_SHRINK_TEXT,
		"開始縮圈時 HUD 跳出「%s」" % banner.text,
	)
	await _wait(0.3)
	await _shot("27_zone_shrinking")
	await _check_zone_radius(first_end, mid, "第一次縮完")
	await _check_zone_radius(hold_middle, mid, "中間停留")
	await _check_zone_radius(second_start + _cfg.zone_shrink_duration * 0.5, (mid + last) * 0.5, "第二次縮到一半")
	await _check_zone_radius(second_end, last, "第二次縮完")
	await _check_zone_radius(_cfg.match_duration, last, "之後維持最後半徑")
	await _shot("28_zone_final")

	# 最後的小圈：隨機復活點全部要在圈內。
	var farthest := 0.0
	for i in 40:
		farthest = maxf(farthest, _gm.respawn_manager._pick_spawn_point(_dummy).length())
	_check(
		farthest <= last - RespawnManager.EDGE_MARGIN + 0.01,
		"最後的小圈：隨機復活 40 次都在安全區內（最遠離中心 %.1f，半徑 %.1f）" % [farthest, last],
	)

	# 回到中間停留的階段：殘血的假人站到圈外，數扣血。
	await _set_match_elapsed(hold_middle)
	var outside := Vector3(mid + 1.4, 0, 0)
	var interval := _cfg.zone_damage_interval
	var kills_before := _total_kills()
	GameEvents.zone_damaged.connect(_record_zone_hit)
	_ready_fighter(_dummy, outside)
	_dummy.health.take_damage(_cfg.max_hp - _cfg.zone_damage * 3)
	_zone_hits.clear()
	await _until(func() -> bool: return not _zone_hits.is_empty(), interval + 1.0)
	await _shot("29_zone_outside_damage")
	await _until(func() -> bool: return not _dummy.is_alive(), interval * 3.0 + 2.0)
	var steady := _zone_hits.size() == 3
	for i in _zone_hits.size():
		var hit := _zone_hits[i]
		var hit_damage: int = hit["damage"]
		steady = steady and hit["victim"] == _dummy and hit_damage == _cfg.zone_damage
		if i > 0:
			var gap: float = hit["at"] - _zone_hits[i - 1]["at"]
			steady = steady and absf(gap - interval) < 0.15
	_check(steady, "圈外的人每 %.1f 秒扣 %d 血（共扣 %d 次）" % [interval, _cfg.zone_damage, _zone_hits.size()])
	_check(not _dummy.is_alive(), "在圈外扣到死")
	_check(_total_kills() == kills_before, "死在圈外不算任何人的擊殺")
	_check(_player.health.hp == _cfg.max_hp, "站在圈內的人不扣血")
	await _until(func() -> bool: return _dummy.is_alive(), _cfg.respawn_delay + 2.0)
	var from_center := _dummy.flat_distance_to(Vector3.ZERO)
	_check(
		from_center <= zone.radius - RespawnManager.EDGE_MARGIN + 0.01,
		"死在圈外後復活在安全區內（離中心 %.1f，半徑 %.1f）" % [from_center, zone.radius],
	)

	# 玩家站到圈外：HUD 警告、無敵不扣血、無敵結束開始扣。
	var warning := _hud_label("ZoneWarning")
	_check(not warning.visible, "玩家在圈內時沒有警告")
	_ready_fighter(_player, outside)
	_player.invuln_left = interval + 0.6
	await _wait(interval + 0.3)
	_check(
		warning.visible and _player.health.hp == _cfg.max_hp,
		"玩家在圈外時 HUD 持續顯示警告；無敵期間不吃圈外傷害",
	)
	_player.invuln_left = 0.0
	await _until(func() -> bool: return _player.health.hp < _cfg.max_hp, interval + 1.0)
	_check(
		_player.health.hp == _cfg.max_hp - _cfg.zone_damage,
		"玩家在圈外被扣血（血量 %d）" % _player.health.hp,
	)
	await _shot("30_zone_warning")
	_place(_player, Vector3(0, 0, 1.5))
	await _frames(3)
	_check(not warning.visible, "回到圈內警告消失")

	# 玩家死在圈外。
	_place(_player, outside)
	_player.health.take_damage(_player.health.hp - _cfg.zone_damage)
	await _until(func() -> bool: return not _player.is_alive(), interval + 1.0)
	await _frames(2)
	_check(
		not _player.is_alive() and banner.visible and banner.text == GameHUD.ZONE_DEATH_TEXT,
		"玩家死在圈外，HUD 跳出「%s」" % banner.text,
	)
	_check(not warning.visible, "死掉之後警告收起來")
	_check(_total_kills() == kills_before, "玩家死在圈外也不算任何人的擊殺")
	await _until(func() -> bool: return _player.is_alive(), _cfg.respawn_delay + 2.0)
	_check(zone.is_inside(_player.global_position), "玩家復活在安全區內")

	GameEvents.zone_damaged.disconnect(_record_zone_hit)
	await _check_zone_radius(0.0, full, "時間調回開場，安全區恢復全場")
	for character in _gm.characters:
		character.health.reset()
		character.invuln_left = 0.0
	await _settle()


## 草叢與隱身：躲進去看不到、同一叢看得到、出手或被打現形、被跳斬壓平、之後長回來；AI 也看不到。
func _test_grass_stealth() -> void:
	_park_enemies()
	await _settle()
	var stealth := _gm.stealth
	var patches := _gm.arena.get_grass_patches()
	_check(patches.size() == 5, "場上有五叢草（實際 %d 叢）" % patches.size())
	var patch := patches[0]
	var center := patch.global_position
	var blades := patch.get_node(^"Blades") as Node3D
	# 前面的測試可能砸過這叢草，先等它長好。
	await _until(patch.conceals, _cfg.grass_regrow_time + 2.0)
	await _wait(0.6)
	# 旁觀的 AI：站在草叢外，離假人比離玩家近。用來看 AI 選目標，也當「草叢外的人」。
	var watcher := _gm.characters[2]
	var watcher_ai := _gm._find_ai_controller(watcher)
	var inside := center + Vector3(-0.5, 0, 0.5)
	var player_outside := center + Vector3(4.0, 0, 1.5)
	_ready_fighter(_player, player_outside)
	_ready_fighter(_dummy, center + Vector3(0, 0, 2.8))
	_ready_fighter(watcher, center + Vector3(-2.5, 0, -1.5))
	_gm.camera_rig.snap_to_target()
	await _frames(3)
	_check(
		stealth.can_see(_player, _dummy) and _dummy.visual.visible and not stealth.is_concealed(_dummy),
		"站在草叢外的人看得到",
	)
	watcher_ai._update_target(10.0)
	_check(watcher_ai._target == _dummy, "AI 把草叢外最近的人當目標")
	await _shot("32_grass_overview")

	# 假人站進草叢。
	_place(_dummy, inside)
	await _frames(3)
	_check(
		patch.contains(_dummy.global_position) and stealth.is_concealed(_dummy) and not stealth.can_see(_player, _dummy),
		"假人站進草叢：隱身，玩家看不到（can_see 為 false）",
	)
	_check(not _dummy.visual.visible, "躲在草叢裡的人外觀藏起來")
	watcher_ai._update_target(0.0)
	_check(watcher_ai._target == _player, "AI 的目標躲進草叢就放掉，改追看得到的人")
	watcher_ai._update_target(10.0)
	_check(watcher_ai._target == _player, "AI 重新挑目標時跳過躲在草叢裡的人")
	await _wait(0.2)
	await _shot("33_grass_enemy_hidden")

	# 玩家用鍵盤走進同一叢。
	_place(_player, center + Vector3(2.8, 0, -0.3))
	await _frames(3)
	_key(KEY_A, true)
	await _until(func() -> bool: return stealth.can_see(_player, _dummy), 2.0)
	_key(KEY_A, false)
	await _wait(0.3)
	_check(
		patch.contains(_player.global_position) and stealth.can_see(_player, _dummy) and _dummy.visual.visible,
		"玩家走進同一叢草：看得到裡面的人",
	)
	_check(
		stealth.is_concealed(_player) and _player.visual.visible and not stealth.can_see(watcher, _player),
		"玩家自己在草裡：算隱身（草叢外的人看不到他），自己照樣看得到自己",
	)
	_check(
		stealth.is_concealed(_dummy) and not stealth.can_see(watcher, _dummy),
		"同一叢草裡互相看得到，草叢外的人還是看不到",
	)
	await _shot("34_grass_same_patch")

	# 假人在草裡出手 → 現形。落點選在遠處，不壓到任何草叢。
	_place(_player, player_outside)
	await _frames(3)
	_check(not stealth.can_see(_player, _dummy), "玩家走出草叢：又看不到裡面的人")
	var cast_at := _game_clock
	_cast(_dummy, inside + Vector3(0, 0, 6.5))
	await _frames(2)
	_check(
		_dummy.state == SlimeCharacter.State.WINDUP and patch.contains(_dummy.global_position)
		and stealth.can_see(_player, _dummy) and _dummy.visual.visible,
		"在草裡出手：一放開就現形",
	)
	await _shot("35_grass_reveal_on_cast")
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.FREE, 3.0)
	_place(_dummy, inside)
	await _frames(3)
	_check(patch.conceals() and stealth.can_see(_player, _dummy), "現形期間回到草裡也藏不住")
	await _until(func() -> bool: return not stealth.can_see(_player, _dummy), _cfg.grass_reveal_time + 1.5)
	var revealed_for := _game_clock - cast_at
	_check(
		absf(revealed_for - _cfg.grass_reveal_time) < 0.15,
		"出手後現形 %.2f 秒（設定 %.1f），時間到又隱身" % [revealed_for, _cfg.grass_reveal_time],
	)

	# 被打 → 現形。假人站在草叢靠邊的地方，玩家砸在草叢外面，落點圈掃到他但不壓到草叢。
	_ready_fighter(_dummy, center + Vector3(1.6, 0, 0))
	_ready_fighter(_player, center + Vector3(6.0, 0, -1.0))
	_gm.camera_rig.snap_to_target()
	await _frames(3)
	var hidden_before_hit := not stealth.can_see(_player, _dummy)
	_cast(_player, center + Vector3(1.6 + _cfg.slash_radius, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	await _frames(2)
	_check(
		hidden_before_hit and _dummy.health.hp == _cfg.max_hp - _cfg.slash_damage
		and patch.conceals() and patch.contains(_dummy.global_position)
		and stealth.can_see(_player, _dummy) and _dummy.visual.visible,
		"在草裡被打：現形（草叢沒被壓平，血量 %d）" % _dummy.health.hp,
	)
	await _shot("36_grass_reveal_on_hit")
	await _settle()

	# 跳斬落在草叢上 → 壓平。假人站在草叢另一側打不到的地方，確認是「草被壓平」讓他藏不住。
	var regrow_setting := _cfg.grass_regrow_time
	var quick_regrow := 2.0
	_cfg.grass_regrow_time = quick_regrow
	_ready_fighter(_dummy, center + Vector3(-1.5, 0, 0))
	_ready_fighter(_player, center + Vector3(7.0, 0, -1.0))
	_gm.camera_rig.snap_to_target()
	await _until(func() -> bool: return not stealth.can_see(_player, _dummy), _cfg.grass_reveal_time + 1.0)
	_check(
		not stealth.can_see(_player, _dummy) and is_equal_approx(blades.scale.y, 1.0),
		"壓平之前：草是立著的，裡面的人看不到",
	)
	_cast(_player, center + Vector3(2.2, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	var flattened_at := _game_clock
	await _frames(2)
	_check(
		not patch.conceals() and blades.scale.y < 0.2,
		"跳斬落在草叢上：草被壓平（高度剩 %.2f）" % blades.scale.y,
	)
	_check(
		_dummy.health.hp == _cfg.max_hp and patch.contains(_dummy.global_position)
		and not stealth.is_concealed(_dummy) and stealth.can_see(_player, _dummy) and _dummy.visual.visible,
		"草叢被壓平：裡面的人沒被打到也藏不住",
	)
	await _wait(0.25)
	await _shot("37_grass_flattened")
	await _until(patch.conceals, quick_regrow + 2.0)
	var flat_for := _game_clock - flattened_at
	_cfg.grass_regrow_time = regrow_setting
	_check(
		patch.conceals() and absf(flat_for - quick_regrow) < 0.15,
		"草叢被壓平 %.2f 秒後長回來（暫時設成 %.1f 秒）" % [flat_for, quick_regrow],
	)
	await _wait(0.6)
	_check(
		is_equal_approx(blades.scale.y, 1.0) and not stealth.can_see(_player, _dummy) and not _dummy.visual.visible,
		"草長回來之後又能藏人",
	)
	await _shot("38_grass_regrown")

	for character in _gm.characters:
		character.health.reset()
	await _settle()


## 瞄準圈的顏色：放得出來是白色；復活無敵中放不出來，要跟冷卻中一樣是灰色。
func _test_aim_color_invulnerable() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-4, 0, 1))
	_gm.camera_rig.snap_to_target()
	await _frames(3)
	var ring := _gm.get_node(^"AimIndicator/TargetRing") as GroundRing
	var target := Vector3(0, 0, -1)
	_mouse_button(true, _screen_of(target))
	await _hold_mouse(target, 4)
	var ready_color: Color = ring.material.get_shader_parameter(&"ring_color")
	_player.invuln_left = 5.0
	await _hold_mouse(target, 4)
	var blocked_color: Color = ring.material.get_shader_parameter(&"ring_color")
	_check(
		_player.slash.is_aiming and _player.slash.is_ready()
		and ready_color.is_equal_approx(Color(AimIndicator.READY_COLOR, ready_color.a))
		and blocked_color.is_equal_approx(Color(AimIndicator.COOLDOWN_COLOR, blocked_color.a)),
		"瞄準圈：放得出來是白色，復活無敵中（冷卻已好）變灰色",
	)
	await _shot("39_aim_invulnerable")
	# 無敵中放開不會跳出去，順便把瞄準收掉。
	_mouse_button(false, _screen_of(target))
	await _frames(3)
	_player.invuln_left = 0.0
	await _settle()


## 擊飛方向偏向場地邊緣：不管落點在被打的人哪一側，主要都往場地外側彈（可以把人打出安全區）。
func _test_knockback_toward_edge() -> void:
	# 預設是 0（從落點往外推）。這裡暫時開到 0.8 驗證這個選項本身還能用，結尾還原。
	var saved_edge_bias := _cfg.knockback_edge_bias
	_cfg.knockback_edge_bias = 0.8
	_park_enemies()
	await _settle()
	var stand := Vector3(4, 0, 0)

	# 落點在假人正北：舊做法會往 +Z 推，現在主要往 +X（場地邊緣）。
	_ready_fighter(_player, Vector3(0, 0, 1))
	_ready_fighter(_dummy, stand)
	_gm.camera_rig.snap_to_target()
	await _frames(3)
	_cast(_player, stand + Vector3(0, 0, -0.8))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	var hit_first := _dummy.health.hp == _cfg.max_hp - _cfg.slash_damage
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.KNOCKBACK, 1.0)
	await _wait(0.15)
	await _shot("40_knockback_toward_edge")
	await _settle()
	var side_push := _dummy.global_position - stand
	_check(
		hit_first and side_push.x > absf(side_push.z) * 2.0,
		"擊飛偏向場地邊緣：落點在正北，人主要往外側彈（位移 x %.1f、z %.1f）" % [side_push.x, side_push.z],
	)

	# 落點在假人外側：舊做法會往場地中心推，現在照樣往 +X。
	_ready_fighter(_player, Vector3(0, 0, 1))
	_ready_fighter(_dummy, stand)
	await _frames(3)
	_cast(_player, stand + Vector3(0.8, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	var hit_second := _dummy.health.hp == _cfg.max_hp - _cfg.slash_damage
	await _settle()
	var outer_push := _dummy.global_position - stand
	_check(
		hit_second and outer_push.x > 0.0,
		"擊飛偏向場地邊緣：落點在人的外側，還是往外彈不往中心（位移 x %.1f、z %.1f）" % [outer_push.x, outer_push.z],
	)
	for character in _gm.characters:
		character.health.reset()
	await _settle()
	_cfg.knockback_edge_bias = saved_edge_bias


## AI 全開、時間快轉，玩家掛機，直到有人 11 殺。
func _test_match_to_kill_target() -> void:
	for character in _gm.characters:
		character.kills = 0
	_set_ai_enabled(true)
	_gm.feedback.base_time_scale = FAST_FORWARD
	var hits := [0]
	GameEvents.character_hit.connect(func(_v: SlimeCharacter, _a: SlimeCharacter, _d: int, _l: bool) -> void:
		hits[0] += 1)
	var books_taken := [0]
	GameEvents.book_acquired.connect(func(_c: SlimeCharacter, _t: int) -> void: books_taken[0] += 1)
	var saw_shrink := [false]
	_gm.safe_zone.shrink_started.connect(func() -> void: saw_shrink[0] = true)
	var zone_shot_at := _cfg.zone_start_delay + _cfg.zone_shrink_duration + _cfg.zone_hold_duration * 0.5
	var zone_shot_taken := false
	var shot_taken := false
	var saw_concealed := false
	var saw_flattened := false
	var deadline := Time.get_ticks_msec() + 150000
	while _gm.match_manager.is_running() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		for character in _gm.characters:
			saw_concealed = saw_concealed or _gm.stealth.is_concealed(character)
		for patch in _gm.arena.get_grass_patches():
			saw_flattened = saw_flattened or not patch.conceals()
		if not shot_taken and _gm.match_manager.time_left < _cfg.match_duration - 20.0:
			shot_taken = true
			_gm.feedback.base_time_scale = 1.0
			await _wait(0.3)
			await _shot("15_ai_battle")
			_gm.feedback.base_time_scale = FAST_FORWARD
		if not zone_shot_taken and _gm.match_manager.time_left < _cfg.match_duration - zone_shot_at:
			zone_shot_taken = true
			_gm.feedback.base_time_scale = 1.0
			await _wait(0.3)
			await _shot("31_full_match_zone")
			_gm.feedback.base_time_scale = FAST_FORWARD
	_gm.feedback.base_time_scale = 1.0
	var winner := _gm.match_manager.winner
	_check(not _gm.match_manager.is_running(), "對戰會結束")
	_check(hits[0] > 0, "AI 會主動攻擊並命中（共命中 %d 次）" % hits[0])
	_check(books_taken[0] > 0, "完整對戰：會出技能書而且有人撿（共撿走 %d 本）" % books_taken[0])
	_check(saw_shrink[0], "完整對戰：安全區有開始縮小（結束時半徑 %.1f）" % _gm.safe_zone.radius)
	_check(saw_concealed, "完整對戰：有人躲進草叢隱身過")
	_check(saw_flattened, "完整對戰：有草叢被跳斬壓平過")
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
	_check(
		absf(_gm.safe_zone.radius - _cfg.zone_final_radius) < 0.01,
		"跑滿時間後安全區停在最後半徑（%.1f）" % _gm.safe_zone.radius,
	)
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


## 對戰計時與自動出書一起開關。重新打開時把時間調回開場。
func _set_match_clock_enabled(enabled: bool) -> void:
	var mode := Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED
	_gm.match_manager.process_mode = mode
	_gm.book_spawner.process_mode = mode
	if enabled:
		_gm.match_manager.time_left = _cfg.match_duration


## 把對戰調到「已經過了 elapsed 秒」，等安全區跟上。
func _set_match_elapsed(elapsed: float) -> void:
	_gm.match_manager.time_left = _cfg.match_duration - elapsed
	await _frames(2)


func _check_zone_radius(elapsed: float, expected: float, label: String) -> void:
	await _set_match_elapsed(elapsed)
	var radius := _gm.safe_zone.radius
	_check(
		absf(radius - expected) < 0.01,
		"縮圈時間表－%s：第 %d 秒半徑 %.2f（應為 %.2f）" % [label, int(elapsed), radius, expected],
	)


func _record_zone_hit(victim: SlimeCharacter, damage: int) -> void:
	_zone_hits.append({"victim": victim, "damage": damage, "at": _game_clock})


func _total_kills() -> int:
	var total := 0
	for character in _gm.characters:
		total += character.kills
	return total


## 等到所有人都活著、可以自由行動、沒有定格或慢動作。
func _settle() -> void:
	await _until(_everyone_free, 8.0)


func _everyone_free() -> bool:
	if not is_equal_approx(Engine.time_scale, 1.0):
		return false
	for character in _gm.characters:
		if character.state != SlimeCharacter.State.FREE or character.hit_stop.is_active():
			return false
	return true


## 把角色擺到定點，補滿血、清掉冷卻與復活無敵，下一步可以馬上出手或挨打。
func _ready_fighter(character: SlimeCharacter, point: Vector3) -> void:
	_place(character, point)
	character.health.reset()
	character.slash.reset()
	character.invuln_left = 0.0


## 不經過滑鼠，直接叫角色對 target 放一次跳斬（跟控制器呼叫的是同一組函式）。回傳有沒有真的跳出去。
func _cast(character: SlimeCharacter, target: Vector3) -> bool:
	character.slash.begin_aim()
	character.slash.update_aim(target)
	return character.slash.release()


func _hud_label(node_name: String) -> Label:
	var label := _gm.hud.find_child(node_name, true, false) as Label
	assert(label != null, "HUD 裡找不到 %s" % node_name)
	return label


## HUD 血條下方目前列出的技能書名稱。
func _hud_book_names() -> Array[String]:
	var names: Array[String] = []
	var book_list := _gm.hud.find_child("BookList", true, false)
	assert(book_list != null, "HUD 裡找不到 BookList")
	for child in book_list.get_children():
		var label := child as Label
		if label.visible:
			names.append(label.text)
	return names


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
