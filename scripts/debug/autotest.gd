extends Node
## 自動試玩（開發驗證用，正常遊玩不會載入）。
## 用法：godot --path . -- --autotest            → 操作、戰鬥、搖桿、無敵、技能書、縮圈、草叢、
##                                                 撿取模式、問號箱與五個道具、打到 11 殺結束（這場用「書和道具都有」）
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
## 空中互撞測試用：發生了幾次空中互撞。
var _air_clashes := 0
## 道具測試用：每一次用道具的紀錄 { "character", "type" }。
var _item_uses: Array[Dictionary] = []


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
		# 單項測試會讓假人死很多次、玩家殺很多次，先把命數與目標殺數調到用不完；
		# 命數與出局有自己的測試，目標殺數在「再來一局」之後測。
		var saved_lives := _cfg.lives
		var saved_kill_target := _cfg.kill_target
		_cfg.lives = 999
		_cfg.kill_target = 999
		await _test_keyboard_move()
		await _test_mouse_slash()
		await _test_cooldown()
		await _test_two_hits_kill()
		await _test_crowded_landing()
		await _test_air_clash()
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
		await _test_foot_rings()
		await _test_aim_arc()
		await _test_knockback_toward_edge()
		await _test_pickup_modes()
		await _test_item_roll_weights()
		# 道具的單項測試都在「書和道具都有」模式下跑（道具鈕才會出現），跑完還原。
		var saved_mode := _cfg.pickup_mode
		_cfg.pickup_mode = GameConfig.PickupMode.BOTH
		await _test_item_box_pickup()
		await _test_item_shield()
		await _test_item_spring()
		await _test_item_mine()
		await _test_item_quake()
		await _test_item_grow()
		await _test_item_button()
		await _test_ai_items()
		await _test_item_death_clear()
		await _test_crates()
		_cfg.pickup_mode = saved_mode
		await _test_lives_and_elimination()
		_cfg.lives = saved_lives
		_cfg.kill_target = saved_kill_target
		_set_match_clock_enabled(true)
		await _test_full_match()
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
	_check(_player.slash.cooldown_left > _cfg.slash_cooldown - 1.5, "施放後進入冷卻（剩 %.2f 秒）" % _player.slash.cooldown_left)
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
	await _frames(1)
	var shaken := _gm.camera_rig.camera
	_check(
		_gm.camera_rig._trauma > 0.3
		and Vector2(shaken.h_offset, shaken.v_offset).length() + absf(shaken.rotation.z) > 0.001,
		"命中時畫面震動（震動量 %.2f）" % _gm.camera_rig._trauma,
	)
	await _shot("07_hit_stop")
	var hit_from := _dummy.global_position
	_check(
		_dummy.visual.wobble_tilt().length() < 0.001,
		"果凍晃：停頓期間還沒開始晃（晚一拍）",
	)
	await _until(func() -> bool: return not _dummy.hit_stop.is_active(), 1.0)
	var trail_before := _count_vfx(_gm.feedback)
	await _wait(0.06)
	var tilt := _dummy.visual.wobble_tilt()
	_check(tilt.x > 0.05, "果凍晃：停頓結束後往擊飛方向（右邊）歪（%.2f, %.2f）" % [tilt.x, tilt.y])
	await _wait(0.14)
	_check(_dummy.state == SlimeCharacter.State.KNOCKBACK, "停頓結束後進入擊飛")
	_check(
		_count_vfx(_gm.feedback) - trail_before >= 2,
		"擊飛煙尾：飛的路上冒煙（%d 團）" % (_count_vfx(_gm.feedback) - trail_before),
	)
	var tint := _dummy.visual.hurt_tint()
	_check(
		tint > 0.1 and _player.visual.hurt_tint() == 0.0,
		"殘血變紅：剩一半血的人變紅（%.2f），滿血的人不紅" % tint,
	)
	await _shot("08_knockback")
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.FREE, 2.0)
	var pushed := _dummy.global_position.x - hit_from.x
	_check(pushed > _cfg.knockback_distance * 0.8, "被往外擊飛 %.1f 公尺" % pushed)
	_check(absf(_dummy.global_position.z - hit_from.z) < 0.3, "擊飛方向往場地邊緣")
	await _wait(0.4)
	_check(
		_dummy.visual.wobble_tilt().length() < 0.03,
		"果凍晃：晃完回正（剩 %.3f）" % _dummy.visual.wobble_tilt().length(),
	)

	# 命中火花：主火花往擊飛方向偏，後面補一團小的；擊殺另外在反方向補一團大的。
	var sparks_before := _count_vfx(_gm.feedback)
	_gm.feedback._on_character_hit(_dummy, _player, 0, false)
	var hit_sparks := _new_vfx(_gm.feedback, sparks_before)
	_gm.feedback._on_character_hit(_dummy, _player, 0, true)
	var kill_sparks := _new_vfx(_gm.feedback, sparks_before + hit_sparks.size())
	var sparks_ok := hit_sparks.size() == 2 and kill_sparks.size() == 3
	if sparks_ok:
		# 玩家在假人左邊，擊飛往右：補的那團比主火花更右；擊殺的反方向那團在假人左邊。
		sparks_ok = (
			hit_sparks[0].global_position.x > hit_sparks[1].global_position.x
			and kill_sparks[2].global_position.x < _dummy.global_position.x
		)
	_check(
		sparks_ok,
		"命中火花沿擊飛方向排（命中 %d 團、擊殺 %d 團）" % [hit_sparks.size(), kill_sparks.size()],
	)
	_gm.feedback.kill_streak = 0

	# 第二下：打死。
	_player.slash.reset()
	await _frames(2)
	await _mouse_cast(_dummy.global_position - Vector3(0.8, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	_check(not _dummy.is_alive(), "第二下命中：敵人死亡")
	_check(_player.kills == 1, "擊殺數 +1")
	var zoom := _gm.camera_rig.zoom_factor()
	_check(zoom > 1.05, "玩家擊殺：鏡頭拉近（%.2f 倍）" % zoom)
	await _shot("09_kill_freeze")
	await _frames(2)
	_check(Engine.time_scale < 1.0, "擊殺觸發慢動作（time_scale %.2f）" % Engine.time_scale)
	_check(_gm.feedback.kill_streak == 1, "玩家擊殺：連殺數 1")
	var next_pitch := _gm.feedback._kill_pitch(_player, 1)
	_check(
		absf(next_pitch - pow(2.0, 1.0 / 12.0)) < 0.001 and _gm.feedback.kill_streak == 2,
		"連殺第二隻：擊殺音效升一個半音（音高 %.3f）" % next_pitch,
	)
	_gm.feedback.kill_streak = 0
	await _until(func() -> bool: return not _dummy.hit_stop.is_active(), 1.0)
	await _frames(4)
	_check(not _dummy.visual.foot_ring().is_visible_in_tree(), "敵人死掉（身體爆開）：腳下的紅圈跟影子一起藏起來")
	await _shot("10_kill_burst")
	await _until(func() -> bool: return is_equal_approx(Engine.time_scale, 1.0), 2.0)
	_check(is_equal_approx(Engine.time_scale, 1.0), "慢動作結束後時間恢復")
	await _wait(0.3)
	_check(
		absf(_gm.camera_rig.zoom_factor() - 1.0) < 0.001,
		"鏡頭拉近之後退回（%.3f 倍）" % _gm.camera_rig.zoom_factor(),
	)

	await _until(func() -> bool: return _dummy.is_alive(), _cfg.respawn_delay + 2.0)
	_check(_dummy.is_alive() and _dummy.health.hp == _cfg.max_hp, "敵人死後復活、血量回滿")
	_check(
		_dummy.is_invulnerable() and _dummy.visual.foot_ring().is_visible_in_tree(),
		"敵人復活（無敵中）：腳下的紅圈又出現",
	)
	await _wait(0.2)
	await _shot("11_enemy_respawned")


## 好幾隻跳同一點：先落地的人把還在空中的人一起打下來（原地跳躲不掉）；同一刻落地的互相都打到。
func _test_crowded_landing() -> void:
	_park_enemies()
	await _settle()
	var first := _gm.characters[2]
	var second := _gm.characters[3]
	var spot := Vector3(0, 0, -3)
	_ready_fighter(_player, Vector3(0, 0, 4))

	# first 跳到 spot；second 站在 spot 看到要被砸，晚一拍原地起跳：first 落地那一刻 second 還在空中。
	_ready_fighter(first, spot + Vector3(-3, 0, 0))
	_ready_fighter(second, spot)
	_gm.camera_rig.snap_to_target()
	_cast(first, spot)
	await _until(func() -> bool:
		return first.state == SlimeCharacter.State.AIRBORNE and first.slash._air_time * (1.0 - first.slash.air_progress()) < 0.25, 2.0)
	_cast(second, spot)
	await _until(func() -> bool: return second.state == SlimeCharacter.State.AIRBORNE, 1.0)
	var second_jumped := second.state == SlimeCharacter.State.AIRBORNE
	await _until(func() -> bool: return second.health.hp < _cfg.max_hp, 2.0)
	_check(
		second_jumped and second.health.hp == _cfg.max_hp - _cfg.slash_damage
		and second.state != SlimeCharacter.State.AIRBORNE and second.state != SlimeCharacter.State.RECOVERY,
		"原地跳躲不掉：空中被先落地的人打下來，那一跳作廢（血量 %d）" % second.health.hp,
	)
	await _settle()
	_check(first.health.hp == _cfg.max_hp, "原地跳的人沒有反打到攻擊者（血量 %d）" % first.health.hp)

	# 兩隻從兩邊等距跳到同一點，同一刻落地：互相都打到。
	_ready_fighter(first, spot + Vector3(-3, 0, 0))
	_ready_fighter(second, spot + Vector3(3, 0, 0))
	_cast(first, spot)
	_cast(second, spot)
	await _until(func() -> bool: return first.health.hp < _cfg.max_hp or second.health.hp < _cfg.max_hp, 2.0)
	await _frames(2)
	_check(
		first.health.hp == _cfg.max_hp - _cfg.slash_damage and second.health.hp == _cfg.max_hp - _cfg.slash_damage,
		"同一刻落地的兩隻互相都打到（%d、%d）" % [first.health.hp, second.health.hp],
	)
	await _settle()
	_ready_fighter(first, spot + Vector3(-3, 0, 0))
	_ready_fighter(second, spot + Vector3(3, 0, 0))
	_park_enemies()
	await _settle()


## 空中互撞：兩隻都還在上升或頂端停頓時撞到。一樣大 → 都不扣血、都彈回起跳點、冷卻照扣；
## 一大一小（變大道具）→ 大的照飛照砸，小的被彈飛、不扣血。
## （往下砸的那段不算互撞：原地晚一拍跳、同一刻落地互相打到，上一項已經測過。）
func _test_air_clash() -> void:
	_park_enemies()
	await _settle()
	var first := _gm.characters[2]
	var second := _gm.characters[3]
	# 玩家站近一點，鏡頭才拍得到互撞；離大的落點 4.3 公尺，砸不到。
	_ready_fighter(_player, Vector3(0, 0, 2.5))
	GameEvents.air_clashed.connect(_count_air_clash)

	# 一樣大：兩隻對跳（互換位置），在半空中相遇。
	var first_start := Vector3(-3.5, 0, -2)
	var second_start := Vector3(3.5, 0, -2)
	_ready_fighter(first, first_start)
	_ready_fighter(second, second_start)
	_gm.camera_rig.snap_to_target()
	await _frames(2)
	_air_clashes = 0
	_cast(first, second_start)
	_cast(second, first_start)
	await _until(func() -> bool: return _air_clashes > 0, 2.0)
	var clash_frame_ok := first.state == SlimeCharacter.State.KNOCKBACK and second.state == SlimeCharacter.State.KNOCKBACK
	await _wait(0.1)
	await _shot("03b_air_clash")
	await _settle()
	_check(_air_clashes == 1 and clash_frame_ok, "空中互撞：對跳的兩隻在半空撞到，兩隻都被彈開（互撞 %d 次）" % _air_clashes)
	_check(
		first.health.hp == _cfg.max_hp and second.health.hp == _cfg.max_hp,
		"空中互撞：一樣大，兩隻都不扣血（%d、%d）" % [first.health.hp, second.health.hp],
	)
	var first_off := first.flat_distance_to(first_start)
	var second_off := second.flat_distance_to(second_start)
	_check(
		first_off < 0.3 and second_off < 0.3,
		"空中互撞：兩隻都彈回自己的起跳點（差 %.2f、%.2f 公尺）" % [first_off, second_off],
	)
	_check(
		first.slash.cooldown_left > 0.0 and second.slash.cooldown_left > 0.0
		and not first.slash.is_ready() and not second.slash.is_ready(),
		"空中互撞：這一下算用掉，冷卻照扣",
	)

	# 一大一小：十字交叉對跳，在路口上空撞到。大的照飛照砸到自己的落點，小的被彈飛、不扣血。
	var big_start := Vector3(-3.5, 0, 0)
	var big_target := Vector3(3.5, 0, 0)
	var small_start := Vector3(0, 0, -3.5)
	_ready_fighter(first, big_start)
	_ready_fighter(second, small_start)
	first.items.give(PowerItem.Type.GROW)
	first.items.use()
	await _wait(0.4)
	_air_clashes = 0
	_cast(first, big_target)
	_cast(second, Vector3(0, 0, 3.5))
	await _until(func() -> bool: return _air_clashes > 0, 2.0)
	var big_still_flying := first.state == SlimeCharacter.State.AIRBORNE
	var small_flung := second.state == SlimeCharacter.State.KNOCKBACK
	var small_at_clash := second.global_position
	await _until(func() -> bool: return first.state == SlimeCharacter.State.RECOVERY, 2.0)
	await _shot("03c_air_clash_big")
	_check(
		_air_clashes == 1 and big_still_flying and first.flat_distance_to(big_target) < 0.05,
		"空中互撞：大的不受影響，照飛到落點（離落點 %.2f 公尺）" % first.flat_distance_to(big_target),
	)
	await _settle()
	var flung := second.flat_distance_to(small_at_clash)
	_check(
		small_flung and flung > _cfg.air_clash_fling_distance * 0.8,
		"空中互撞：小的被大的彈飛 %.1f 公尺" % flung,
	)
	_check(
		first.health.hp == _cfg.max_hp and second.health.hp == _cfg.max_hp,
		"空中互撞：大撞小，兩隻都不扣血（%d、%d）" % [first.health.hp, second.health.hp],
	)
	GameEvents.air_clashed.disconnect(_count_air_clash)
	first.items.grow_left = 0.0
	await _wait(0.5)
	_park_enemies()
	await _settle()


func _count_air_clash(_first: SlimeCharacter, _second: SlimeCharacter, _at: Vector3) -> void:
	_air_clashes += 1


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


## 縮圈（像 Apex）：每圈圓心隨機但整圈落在上一圈裡與地板上、先預告再縮、半徑與圓心照時間表移動、
## 越後期越痛、圈外扣血、死在圈外不算擊殺、復活在圈內、HUD 提示。
func _test_safe_zone() -> void:
	await _settle()
	var zone := _gm.safe_zone
	var rounds := zone.round_count()
	var full := _cfg.arena_half_size * 1.42 + 0.5
	var half := _cfg.arena_half_size

	# 多抽幾次圓心，每次都要合規矩。最後一次抽的就是這個測試用的。
	var nested := true
	var on_floor := true
	for plan in 50:
		zone.plan_rounds()
		var previous_center := Vector3.ZERO
		var previous_radius := full
		for k in rounds:
			var c := zone.round_center(k)
			var r := _cfg.zone_round_radius[k]
			nested = nested and c.distance_to(previous_center) + r <= previous_radius + 0.001
			on_floor = on_floor and absf(c.x) + r <= half + 0.001 and absf(c.z) + r <= half + 0.001
			previous_center = c
			previous_radius = r
	_check(nested, "抽 50 次圓心：每一圈都整圈落在上一圈裡")
	_check(on_floor, "抽 50 次圓心：每一圈都整圈落在場地地板上")
	var centers: Array[Vector3] = []
	for k in rounds:
		centers.append(zone.round_center(k))
	var final_center: Vector3 = centers[rounds - 1]
	var last: float = _cfg.zone_round_radius[rounds - 1]
	var moved := false
	for k in rounds:
		moved = moved or centers[k].distance_to(Vector3.ZERO) > 0.5
	_check(moved, "圈不是一直以場地中心往內縮（最後一圈圓心在 %.1f, %.1f）" % [final_center.x, final_center.z])

	# 大家站在最後一圈的圓心附近：最後一圈在每一刻的圈裡面，整個測試都不會被圈外扣血。
	var home := final_center + Vector3(0, 0, 1.5)
	var inside_spots: Array[Vector3] = [final_center + Vector3(-1.5, 0, -1.2), final_center + Vector3(1.3, 0, -1.6)]
	var spot_index := 0
	for character in _gm.characters:
		if character.is_local_player or character == _dummy:
			continue
		_ready_fighter(character, inside_spots[spot_index % inside_spots.size()])
		spot_index += 1
	_ready_fighter(_player, home)
	_ready_fighter(_dummy, final_center + Vector3(0, 0, -1.2))
	_gm.camera_rig.snap_to_target()

	var started := [0]
	zone.shrink_started.connect(func() -> void: started[0] += 1)
	var announced := [0]
	zone.next_zone_announced.connect(func(_seconds: float) -> void: announced[0] += 1)
	var plane := zone.get_node(^"ZonePlane") as MeshInstance3D
	var banner := _hud_label("Banner")
	var announce_prefix := GameHUD.ZONE_ANNOUNCE_TEXT.get_slice("（", 0)
	var first_announce: float = _cfg.zone_round_announce_at[0]
	var first_shrink: float = _cfg.zone_round_shrink_at[0]

	await _check_zone(0.0, full, Vector3.ZERO, "開場涵蓋全場、圓心在場地中心")
	var corner := half
	_check(zone.is_inside(Vector3(corner, 0, corner)), "開場時場地最角落也在安全區內")
	await _check_zone(first_announce - 1.0, full, Vector3.ZERO, "第一次預告之前不變")
	_check(not plane.visible and not zone.has_next, "第一次預告之前不畫圈、沒有下一圈")
	_check(announced[0] == 0 and started[0] == 0, "第一次預告之前不會跳提示")
	var corner_box := _gm.item_spawner.spawn_at(Vector3(corner - 1.0, 0, -(corner - 1.0)))

	await _set_match_elapsed(first_announce + 0.2)
	_check(
		plane.visible and zone.has_next and absf(zone.next_radius - _cfg.zone_round_radius[0]) < 0.01
		and zone.next_center.distance_to(centers[0]) < 0.01,
		"預告：地上畫出下一圈（半徑 %.1f）" % zone.next_radius,
	)
	_check(
		announced[0] == 1 and banner.visible and banner.text.begins_with(announce_prefix),
		"預告時 HUD 跳出「%s」" % banner.text,
	)
	_check(started[0] == 0 and absf(zone.radius - full) < 0.01, "預告期間圈還沒開始縮")
	_check(
		is_instance_valid(corner_box) and not corner_box.is_queued_for_deletion(),
		"開始縮之前，角落的問號箱不會被收掉",
	)
	await _wait(0.3)
	await _shot("27_zone_announce")

	var previous_radius := full
	var previous_center := Vector3.ZERO
	for k in rounds:
		var shrink_at: float = _cfg.zone_round_shrink_at[k]
		var shrink_end: float = _cfg.zone_round_shrink_end_at[k]
		var r: float = _cfg.zone_round_radius[k]
		var label := "第 %d 圈" % (k + 1)
		if k > 0:
			await _check_zone(_cfg.zone_round_announce_at[k] - 0.5, previous_radius, previous_center, label + "預告前停在上一圈")
		await _check_zone(
			(shrink_at + shrink_end) * 0.5, (previous_radius + r) * 0.5, previous_center.lerp(centers[k], 0.5),
			label + "縮到一半（邊移動邊縮）",
		)
		_check(started[0] == k + 1, label + "開始縮時發出提示（共 %d 次）" % started[0])
		if k == 0:
			_check(banner.visible and banner.text == GameHUD.ZONE_SHRINK_TEXT, "開始縮圈時 HUD 跳出「%s」" % banner.text)
			await _wait(0.3)
			await _shot("28_zone_shrinking")
		await _check_zone(shrink_end, r, centers[k], label + "縮完")
		previous_radius = r
		previous_center = centers[k]
	_check(announced[0] == rounds, "每一圈都有預告（共 %d 次）" % announced[0])
	await _check_zone(_cfg.match_duration, last, final_center, "之後停在最後一圈")
	_check(not zone.has_next, "最後一圈縮完之後沒有下一圈")
	await _shot("29_zone_final")
	_check(not is_instance_valid(corner_box), "縮圈後，留在圈外的問號箱被收掉")

	# 越後期越痛：每一圈開始縮之後扣得比上一圈多。
	var damages: Array[int] = [zone.damage_at(0.0)]
	var rising := zone.damage_at(0.0) == _cfg.zone_round_damage[0]
	for k in rounds:
		var damage := zone.damage_at(_cfg.zone_round_shrink_at[k] + 0.1)
		rising = rising and damage == _cfg.zone_round_damage[k] and (k == 0 or damage > damages[damages.size() - 1])
		damages.append(damage)
	_check(rising, "毒圈越後期越痛：開場與各圈 %s" % [damages])

	# 最後一圈：圈外的書和箱子要收掉，圈內的留著。
	var outside_points := _floor_points_outside(final_center, last + 2.0)
	_check(outside_points.size() >= 2, "最後一圈外面的地板上找得到兩個點放東西")
	var outside_book := _gm.book_spawner.spawn_at(SkillBook.Type.SHOCK, outside_points[0])
	var outside_box := _gm.item_spawner.spawn_at(outside_points[1])
	var inside_box := _gm.item_spawner.spawn_at(_point_away_from_slimes(last - 1.5, final_center))
	await _frames(3)
	_check(
		not is_instance_valid(outside_book) and not is_instance_valid(outside_box),
		"最後一圈：圈外的技能書與問號箱會被收掉",
	)
	_check(
		is_instance_valid(inside_box) and not inside_box.is_queued_for_deletion(),
		"最後一圈：圈內的問號箱留著",
	)
	if is_instance_valid(inside_box):
		inside_box.queue_free()

	# 最後一圈：隨機復活點全部要在圈內。
	var farthest := 0.0
	for i in 40:
		var point := _gm.respawn_manager._pick_spawn_point(_dummy)
		farthest = maxf(farthest, Vector2(point.x - final_center.x, point.z - final_center.z).length())
	_check(
		farthest <= last - RespawnManager.EDGE_MARGIN + 0.01,
		"最後一圈：隨機復活 40 次都在安全區內（最遠離圓心 %.1f，半徑 %.1f）" % [farthest, last],
	)

	# 回到第一圈縮完、第二圈預告之前：殘血的假人站到圈外，數扣血。
	var hold_middle: float = (
		(_cfg.zone_round_shrink_end_at[0] + _cfg.zone_round_announce_at[1]) * 0.5 if rounds > 1
		else _cfg.zone_round_shrink_end_at[0] + 1.0
	)
	await _set_match_elapsed(hold_middle)
	var outside: Vector3 = _floor_points_outside(zone.center, zone.radius + 1.4)[0]
	var interval := _cfg.zone_damage_interval
	var hold_damage := zone.damage_at(hold_middle)
	var kills_before := _total_kills()
	GameEvents.zone_damaged.connect(_record_zone_hit)
	_ready_fighter(_dummy, outside)
	_dummy.health.take_damage(_cfg.max_hp - hold_damage * 3)
	_zone_hits.clear()
	await _until(func() -> bool: return not _zone_hits.is_empty(), interval + 1.0)
	await _shot("30_zone_outside_damage")
	await _until(func() -> bool: return not _dummy.is_alive(), interval * 3.0 + 2.0)
	var steady := _zone_hits.size() == 3
	for i in _zone_hits.size():
		var hit := _zone_hits[i]
		var hit_damage: int = hit["damage"]
		steady = steady and hit["victim"] == _dummy and hit_damage == hold_damage
		if i > 0:
			var gap: float = hit["at"] - _zone_hits[i - 1]["at"]
			steady = steady and absf(gap - interval) < 0.15
	_check(steady, "圈外的人每 %.1f 秒扣 %d 血（共扣 %d 次）" % [interval, hold_damage, _zone_hits.size()])
	_check(not _dummy.is_alive(), "在圈外扣到死")
	_check(_total_kills() == kills_before, "死在圈外不算任何人的擊殺")
	_check(_player.health.hp == _cfg.max_hp, "站在圈內的人不扣血")
	await _until(func() -> bool: return _dummy.is_alive(), _cfg.respawn_delay + 2.0)
	var from_center := _dummy.flat_distance_to(zone.center)
	_check(
		from_center <= zone.radius - RespawnManager.EDGE_MARGIN + 0.01,
		"死在圈外後復活在安全區內（離圓心 %.1f，半徑 %.1f）" % [from_center, zone.radius],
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
		_player.health.hp == _cfg.max_hp - hold_damage,
		"玩家在圈外被扣血（血量 %d）" % _player.health.hp,
	)
	await _shot("30b_zone_warning")

	# 人在空中飛過圈外不扣血：被擊飛、跳斬滯空時碰到扣血那一刻就跳過，落地還在圈外才扣。
	var hp_before_air := _player.health.hp
	_player.state = SlimeCharacter.State.KNOCKBACK
	zone._damage_outsiders()
	_player.state = SlimeCharacter.State.AIRBORNE
	zone._damage_outsiders()
	_player.state = SlimeCharacter.State.FREE
	var air_safe := _player.health.hp == hp_before_air
	zone._damage_outsiders()
	_check(
		air_safe and _player.health.hp == hp_before_air - hold_damage,
		"人在空中（被擊飛、跳斬滯空）飛過圈外不扣血，落地還在圈外照扣（血量 %d）" % _player.health.hp,
	)
	_place(_player, home)
	await _frames(3)
	_check(not warning.visible, "回到圈內警告消失")

	# 玩家死在圈外。
	_place(_player, outside)
	_player.health.take_damage(_player.health.hp - hold_damage)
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
	await _check_zone(0.0, full, Vector3.ZERO, "時間調回開場，安全區恢復全場")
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

	# 第四版草方塊：一叢是一格一格拼成的不規則形狀，站在任何一格裡才算在草裡（不是以中心畫圓）。
	var cells := patch.cell_centers()
	var half_cell := patch.cell_size() * 0.5
	var far_cell := cells[0]
	for cell in cells:
		if cell.distance_to(center) > far_cell.distance_to(center):
			far_cell = cell
	_check(
		patch.contains(far_cell) and patch.contains(far_cell + Vector3(half_cell * 0.9, 0, -half_cell * 0.9)),
		"草方塊：最遠那一格（離中心 %.1f 公尺）裡面也算在草裡" % far_cell.distance_to(center),
	)
	var notch := Vector3.INF
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			var probe := center + Vector3(dx, 0, dz) * patch.cell_size()
			if (
				not patch.contains(probe) and probe.distance_to(center) < patch.cell_size() * 1.6
				and not Crate.blocks(get_tree(), probe, _cfg.body_radius + 0.1)
			):
				notch = probe
	_check(notch != Vector3.INF, "草方塊：中心附近有沒長草的缺口格（形狀不是圓）")
	_place(_dummy, notch)
	await _frames(3)
	_check(not stealth.is_concealed(_dummy), "站在草叢缺口格（沒長草的那格）不算隱身")
	_place(_dummy, far_cell)
	await _frames(3)
	_check(stealth.is_concealed(_dummy) and not stealth.can_see(_player, _dummy), "站在草叢最遠那一格：隱身")
	_ready_fighter(_dummy, center + Vector3(0, 0, 2.8))
	await _frames(3)

	# 假人站進草叢。
	_place(_dummy, inside)
	await _frames(3)
	_check(
		patch.contains(_dummy.global_position) and stealth.is_concealed(_dummy) and not stealth.can_see(_player, _dummy),
		"假人站進草叢：隱身，玩家看不到（can_see 為 false）",
	)
	_check(not _dummy.visual.visible, "躲在草叢裡的人外觀藏起來")
	_check(
		not _dummy.visual.foot_ring().is_visible_in_tree() and watcher.visual.foot_ring().is_visible_in_tree(),
		"躲在草裡看不到的敵人：腳下的紅圈跟著藏起來（草叢外的敵人照樣有圈）",
	)
	watcher_ai._update_target(0.0)
	_check(watcher_ai._target == _player, "AI 的目標躲進草叢就放掉，改追看得到的人")
	watcher_ai._update_target(10.0)
	_check(watcher_ai._target == _player, "AI 重新挑目標時跳過躲在草叢裡的人")
	await _wait(0.2)
	await _shot("33_grass_enemy_hidden")

	# 躲在草裡的人：圈外扣血不跳「-N」、撿書不爆星星，才不會洩漏位置。看得到的人照常。
	var overlay: WorldOverlay = _gm.hud._overlay
	var texts_before := overlay._damage_texts.size()
	_dummy.take_zone_damage(1)
	var hidden_texts := overlay._damage_texts.size() - texts_before
	watcher.take_zone_damage(1)
	var shown_texts := overlay._damage_texts.size() - texts_before - hidden_texts
	_check(
		hidden_texts == 0 and shown_texts == 1,
		"圈外扣血：躲在草裡的人不跳字，看得到的人照跳（%d／%d）" % [hidden_texts, shown_texts],
	)
	# 先等前面留下的特效（例如圈外扣血）播完，不然它中途消失會被算成少一個。
	await _until(func() -> bool: return _count_vfx(_gm.feedback) == 0, 3.0)
	var stars_before := _count_vfx(_gm.feedback)
	_gm.book_spawner.spawn_at(SkillBook.Type.SHOCK, _dummy.global_position)
	await _until(func() -> bool: return _dummy.inventory.has_book(SkillBook.Type.SHOCK), 2.0)
	var hidden_stars := _count_vfx(_gm.feedback) - stars_before
	_gm.book_spawner.spawn_at(SkillBook.Type.SHOCK, watcher.global_position)
	await _until(func() -> bool: return watcher.inventory.has_book(SkillBook.Type.SHOCK), 2.0)
	var shown_stars := _count_vfx(_gm.feedback) - stars_before - hidden_stars
	_check(
		_dummy.inventory.has_book(SkillBook.Type.SHOCK) and hidden_stars == 0 and shown_stars == 1,
		"撿書：躲在草裡的人撿到不爆星星，看得到的人照爆（%d／%d）" % [hidden_stars, shown_stars],
	)
	_dummy.inventory.clear()
	watcher.inventory.clear()
	_dummy.health.reset()
	watcher.health.reset()

	# 玩家用鍵盤從下面走進同一叢（從最前面那一格的正下方往上走；右邊有木箱擋著）。
	var front_cell := cells[0]
	for cell in cells:
		if cell.z > front_cell.z:
			front_cell = cell
	_place(_player, front_cell + Vector3(0, 0, 1.8))
	await _frames(3)
	_key(KEY_W, true)
	await _until(func() -> bool: return stealth.can_see(_player, _dummy), 2.0)
	_key(KEY_W, false)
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
		_player.visual.foot_ring().is_visible_in_tree() and _dummy.visual.foot_ring().is_visible_in_tree(),
		"自己躲草：自己的綠圈照樣看得到，同一叢草裡的敵人紅圈也看得到",
	)
	_check(
		stealth.is_concealed(_dummy) and not stealth.can_see(watcher, _dummy),
		"同一叢草裡互相看得到，草叢外的人還是看不到",
	)
	_check(
		is_equal_approx(_player.visual.ghost_amount(), 1.0) and is_equal_approx(_dummy.visual.ghost_amount(), 1.0)
		and is_zero_approx(watcher.visual.ghost_amount()),
		"躲在草裡：自己與同一叢草裡的人身體變半透明，草叢外的人照舊實心",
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

	# 被打 → 現形。假人站在草叢左上角那一格的外角，玩家往左上斜外砸，落點圈掃到他但不壓到草叢
	# （草叢右邊有木箱，假人站那邊會被箱子擠開）。
	var corner_cell := _gm.arena.cell_center(Vector2i(4, 4))
	var outward := Vector3(-1, 0, -1).normalized()
	var hit_spot := corner_cell + outward * 0.45
	_ready_fighter(_dummy, hit_spot)
	_ready_fighter(_player, hit_spot + outward * _cfg.slash_radius + Vector3(-0.8, 0, 2.4))
	_gm.camera_rig.snap_to_target()
	await _frames(3)
	var hidden_before_hit := not stealth.can_see(_player, _dummy)
	_cast(_player, hit_spot + outward * _cfg.slash_radius)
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
	_ready_fighter(_player, center + Vector3(6.5, 0, 1.0))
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


## 可破壞木箱（第四版）：擋路、跳斬落點圈打到就碎、碎了原地浮出問號箱、過一陣子長回來、AI 會繞。
## 在「書和道具都有」模式下跑（木箱碎了才會出問號箱）。
func _test_crates() -> void:
	_park_enemies()
	await _settle()
	var crates := _gm.arena.get_crates()
	_check(crates.size() >= 6 and crates.size() <= 10, "場上有 6～10 個木箱（實際 %d 個）" % crates.size())
	var spawn_clear := true
	for point in _gm.arena.get_spawn_points():
		if Crate.blocks(get_tree(), point, _cfg.body_radius + 0.3):
			spawn_clear = false
	_check(spawn_clear, "木箱不擋出生點")
	# 左上草叢右邊那個單獨的木箱：右邊是空地。
	var crate := crates[0]
	var at := crate.global_position
	for box in get_tree().get_nodes_in_group(ItemBox.GROUP):
		box.queue_free()
	_player.items.clear()

	# 擋路：玩家從右邊往左走，撞到箱子就停住。
	_ready_fighter(_player, at + Vector3(2.2, 0, 0))
	_gm.camera_rig.snap_to_target()
	await _frames(3)
	_key(KEY_A, true)
	await _wait(1.0)
	_key(KEY_A, false)
	var stop_x := _player.global_position.x - at.x
	_check(
		stop_x >= crate.half_extent() + _cfg.body_radius - 0.08,
		"木箱擋路：玩家往木箱走被擋在外面（離箱子中心 %.2f 公尺）" % stop_x,
	)
	await _shot("63_crate_blocks")

	# AI 繞路：往木箱正中間走的方向會被改成往側邊繞。
	var ai := _gm._find_ai_controller(_gm.characters[1])
	_place(_gm.characters[1], at + Vector3(-2.0, 0, 0.05))
	var steered: Vector3 = ai._steer_around_crates(Vector3.RIGHT)
	_check(
		steered.length() > 0.9 and steered.dot(Vector3.RIGHT) < 0.6,
		"AI 繞木箱：正對著木箱走會往側邊繞（方向 %s）" % steered,
	)
	_park_enemies()

	# 跳斬：落點在箱子旁邊（圈碰到箱子），箱子碎掉、原地浮出問號箱。
	var respawn_setting := _cfg.crate_respawn_time
	_cfg.crate_respawn_time = 1.5
	# 右邊兩格外還有一個木箱，從右前方的空地出手。
	var side_spot := at + Vector3(2.4, 0, 1.6)
	_ready_fighter(_player, side_spot)
	_gm.camera_rig.snap_to_target()
	await _frames(3)
	_cast(_player, at + Vector3(1.8, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	await _frames(2)
	var dropped: ItemBox = null
	for box in get_tree().get_nodes_in_group(ItemBox.GROUP):
		if (box as ItemBox).global_position.distance_to(at) < 0.3:
			dropped = box
	_check(not crate.is_standing(), "跳斬落點圈打到木箱：木箱碎掉")
	_check(dropped != null, "木箱碎掉後原地浮出問號箱")
	await _wait(0.3)
	await _shot("64_crate_smashed")

	# 碎掉後走得過去（碰撞關掉）。身上先塞一個道具，走過問號箱才不會把它撿走（後面要測長回來）。
	_player.items.give(PowerItem.Type.SHIELD)
	_place(_player, at + Vector3(1.8, 0, 0))
	await _frames(2)
	_key(KEY_A, true)
	await _until(func() -> bool: return _player.global_position.x < at.x - 0.5, 1.5)
	_key(KEY_A, false)
	_check(_player.global_position.x < at.x - 0.5, "木箱碎掉後原地走得過去")
	_player.items.clear()

	# 長回來：原地有問號箱就先不長，問號箱拿走才長。
	_place(_player, side_spot)
	await _wait(_cfg.crate_respawn_time + 0.3)
	_check(not crate.is_standing(), "原地還有問號箱：木箱先不長回來")
	if dropped != null and is_instance_valid(dropped):
		dropped.queue_free()
	await _until(crate.is_standing, 2.0)
	_check(crate.is_standing(), "問號箱拿走後木箱長回來")
	_cfg.crate_respawn_time = respawn_setting
	await _wait(0.4)
	await _shot("65_crate_respawned")
	for box in get_tree().get_nodes_in_group(ItemBox.GROUP):
		box.queue_free()
	_player.items.clear()
	await _settle()


## 瞄準圈的顏色：放得出來是奶油白；復活無敵中放不出來，要跟冷卻中一樣換冷卻色（卡通灰、平塗牆的亮面米灰）。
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
		and ready_color.is_equal_approx(Color(AimIndicator.ready_color(), ready_color.a))
		and blocked_color.is_equal_approx(Color(AimIndicator.cooldown_color(), blocked_color.a)),
		"瞄準圈：放得出來是奶油白，復活無敵中（冷卻已好）換冷卻色",
	)
	await _shot("39_aim_invulnerable")
	# 無敵中放開不會跳出去，順便把瞄準收掉。
	_mouse_button(false, _screen_of(target))
	await _frames(3)
	_player.invuln_left = 0.0
	await _settle()


## 瞄準的弧線（荒野亂鬥式）：形狀照真的跳斬軌跡算，最高點跟真的跳起來一樣高（吃了瞬發就是低弧線）；
## 落點圈半徑等於攻擊圈；射程圈平常很淡，落點拉到最遠才變明顯。
func _test_aim_arc() -> void:
	_park_enemies()
	await _settle()
	# 等上一項的落地震波散掉，截圖才乾淨。
	await _wait(0.6)
	_ready_fighter(_player, Vector3(-4, 0, 2))
	_gm.camera_rig.snap_to_target()
	await _frames(3)
	var indicator := _gm.get_node(^"AimIndicator") as AimIndicator
	var arc := indicator.get_node(^"AimArc") as MeshInstance3D
	var ring := indicator.get_node(^"TargetRing") as GroundRing
	var target := Vector3(1, 0, -1)
	_mouse_button(true, _screen_of(target))
	await _hold_mouse(target, 4)
	var distance := _player.flat_distance_to(_player.slash.aim_target)
	var expected_peak := _cfg.slash_jump_height_base + distance * _cfg.slash_jump_height_per_unit
	var arc_peak := indicator.arc_peak_height()
	_check(
		_player.slash.is_aiming and arc.is_visible_in_tree() and absf(arc_peak - expected_peak) < 0.05,
		"瞄準弧線：有畫出來，最高點 %.2f 公尺（跳斬跳 %.1f 公尺遠的高度 %.2f）" % [arc_peak, distance, expected_peak],
	)
	_check(
		is_equal_approx(ring.scale.x, _player.slash_radius()),
		"落點圈半徑 %.2f 等於攻擊圈 %.2f" % [ring.scale.x, _player.slash_radius()],
	)
	_check(
		is_equal_approx(indicator.range_ring_alpha(), AimIndicator.RANGE_FAINT_ALPHA),
		"射程圈：還沒拉到最遠時很淡（透明度 %.2f）" % indicator.range_ring_alpha(),
	)
	await _shot("60_aim_arc")

	var far := _player.global_position + Vector3(12, 0, -2)
	await _hold_mouse(far, 3)
	_check(
		is_equal_approx(indicator.range_ring_alpha(), AimIndicator.RANGE_AT_LIMIT_ALPHA),
		"射程圈：落點拉到最遠時變明顯（透明度 %.2f）" % indicator.range_ring_alpha(),
	)
	await _shot("61_aim_arc_max_range")

	# 原地瞄（落點就在腳下）：不畫弧線，只留落點圈。
	await _hold_mouse(_player.global_position, 3)
	_check(not arc.visible and ring.is_visible_in_tree(), "原地瞄準：不畫弧線，只有落點圈")

	# 瞬發：弧線變成貼地的低弧線。
	_player.inventory.add(SkillBook.Type.INSTANT)
	await _hold_mouse(target, 3)
	var instant_peak := indicator.arc_peak_height()
	_check(
		absf(instant_peak - _cfg.instant_jump_height) < 0.05,
		"有瞬發書：弧線變低（最高 %.2f，瞬發跳斬高度 %.2f）" % [instant_peak, _cfg.instant_jump_height],
	)
	_player.inventory.clear()

	# 放開：真的飛的最高點跟弧線畫的一樣。
	await _hold_mouse(target, 3)
	var locked_peak := indicator.arc_peak_height()
	_mouse_button(false, _screen_of(target))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.AIRBORNE, 1.0)
	var flown_peak := 0.0
	while _player.state == SlimeCharacter.State.AIRBORNE:
		flown_peak = maxf(flown_peak, _player.visual_height)
		await get_tree().process_frame
	_check(
		flown_peak > 1.0 and absf(flown_peak - locked_peak) < 0.1,
		"放開後真的飛的最高點 %.2f 公尺，跟弧線畫的 %.2f 一樣" % [flown_peak, locked_peak],
	)
	_check(not indicator.visible, "放開後瞄準提示收掉")
	await _settle()


## 腳下的圈（荒野亂鬥式）：自己綠圈、每個敵人紅圈，貼在地上、比身體大一圈；跳起來時圈留在地上跟著走。
func _test_foot_rings() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-2, 0, 1))
	_ready_fighter(_dummy, Vector3(1.5, 0, 0.5))
	_gm.camera_rig.snap_to_target()
	await _frames(3)
	var own := _player.visual.foot_ring()
	var own_color: Color = own.material.get_shader_parameter(&"ring_color")
	var own_ok := own.is_visible_in_tree() and own_color.g > own_color.r and own_color.g > own_color.b
	var enemies_ok := true
	for character in _gm.characters:
		if character == _player:
			continue
		var ring := character.visual.foot_ring()
		var color: Color = ring.material.get_shader_parameter(&"ring_color")
		enemies_ok = enemies_ok and ring.is_visible_in_tree() and color.r > color.g and color.r > color.b
	_check(own_ok and enemies_ok, "腳下的圈：自己是綠圈，每個敵人（不管身體什麼顏色）都是紅圈")
	_check(
		own.global_position.y < 0.1 and own.scale.x > _cfg.body_radius,
		"腳下的圈貼在地上（離地 %.2f）、比身體大一圈（半徑 %.2f）" % [own.global_position.y, own.scale.x],
	)
	await _shot("62_foot_rings")

	# 跳起來：圈留在地上，跟著人水平移動。
	_cast(_player, Vector3(-2, 0, -3))
	await _until(func() -> bool: return _player.visual_height > 1.5, 1.5)
	var flat_offset := Vector2(own.global_position.x - _player.global_position.x, own.global_position.z - _player.global_position.z)
	_check(
		own.is_visible_in_tree() and own.global_position.y < 0.1 and flat_offset.length() < 0.01,
		"跳起來時腳下的圈留在地上、跟著人走",
	)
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


## 撿取模式：三種模式各自出不出技能書、問號箱，道具鈕顯不顯示。
func _test_pickup_modes() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(0, 0, 0))
	_gm.camera_rig.snap_to_target()
	var saved_mode := _cfg.pickup_mode
	var saved_book_interval := _cfg.book_spawn_interval
	var saved_item_interval := _cfg.item_spawn_interval
	# 出書、出箱的間隔暫時調很短，等一下下就看得出來會不會出。
	_cfg.book_spawn_interval = 0.15
	_cfg.item_spawn_interval = 0.15
	_gm.book_spawner.process_mode = Node.PROCESS_MODE_INHERIT
	_gm.item_spawner.process_mode = Node.PROCESS_MODE_INHERIT
	var modes := {
		GameConfig.PickupMode.BOOKS_ONLY: "只有技能書",
		GameConfig.PickupMode.BOTH: "書和道具都有",
		GameConfig.PickupMode.ITEMS_ONLY: "只有道具",
	}
	var shot_index := 41
	for mode: GameConfig.PickupMode in modes:
		await _clear_pickups()
		_cfg.pickup_mode = mode
		# 出書機、出箱機的倒數直接歸零（測試才不用等開場的第一次延遲）。
		_gm.book_spawner._spawn_left = 0.0
		_gm.item_spawner._spawn_left = 0.0
		await _wait(0.8)
		var books := get_tree().get_nodes_in_group(BookPickup.GROUP).size()
		var boxes := get_tree().get_nodes_in_group(ItemBox.GROUP).size()
		var label: String = modes[mode]
		_check(
			(books > 0) == _cfg.books_enabled() and (boxes > 0) == _cfg.items_enabled(),
			"撿取模式「%s」：技能書 %d 本、問號箱 %d 個" % [label, books, boxes],
		)
		_check(
			_gm.hud.item_button.visible == _cfg.items_enabled(),
			"撿取模式「%s」：道具鈕%s" % [label, "顯示" if _cfg.items_enabled() else "不顯示"],
		)
		await _shot("%d_pickup_mode_%d" % [shot_index, mode])
		shot_index += 1
	_set_match_clock_enabled(false)
	_cfg.book_spawn_interval = saved_book_interval
	_cfg.item_spawn_interval = saved_item_interval
	_cfg.pickup_mode = saved_mode
	await _clear_pickups()


## 抽道具：排名分檔正確，落後的人比較容易抽到強的（變大、彈簧）。
func _test_item_roll_weights() -> void:
	var saved_kills: Array[int] = []
	for character in _gm.characters:
		saved_kills.append(character.kills)
		character.kills = 1
	_check(PowerItem.band_for(_player) == PowerItem.Band.MIDDLE, "抽道具：大家同分時都算中段")
	_player.kills = 3
	_dummy.kills = 0
	_check(
		PowerItem.band_for(_player) == PowerItem.Band.LEADING
		and PowerItem.band_for(_dummy) == PowerItem.Band.TRAILING
		and PowerItem.band_for(_gm.characters[2]) == PowerItem.Band.MIDDLE,
		"抽道具：擊殺最多＝領先、最少＝落後、其他＝中段",
	)
	var rolls := 3000
	var strong := {PowerItem.Band.LEADING: 0, PowerItem.Band.TRAILING: 0}
	for band: PowerItem.Band in strong:
		for i in rolls:
			var type := PowerItem.roll(band)
			if type == PowerItem.Type.GROW or type == PowerItem.Type.SPRING:
				strong[band] += 1
	_check(
		strong[PowerItem.Band.TRAILING] > strong[PowerItem.Band.LEADING] * 2,
		"抽道具：落後的人抽到變大或彈簧 %d 次，領先的人 %d 次（各抽 %d 次）" % [
			strong[PowerItem.Band.TRAILING], strong[PowerItem.Band.LEADING], rolls,
		],
	)
	for i in _gm.characters.size():
		_gm.characters[i].kills = saved_kills[i]


## 撿問號箱：走過去撿到、箱子消失、道具鈕與橫幅顯示；身上有道具時走過去不撿，箱子留著。
func _test_item_box_pickup() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-3, 0, 2))
	_player.items.clear()
	_gm.camera_rig.snap_to_target()
	var box := _gm.item_spawner.spawn_at(Vector3(0, 0, 2))
	await _wait(0.5)
	_check(
		box.is_in_group(ItemBox.GROUP) and not _player.items.has_item(),
		"問號箱出現在地上，還沒走到不會撿到",
	)
	await _shot("44_item_box_on_ground")
	_key(KEY_D, true)
	await _until(func() -> bool: return _player.items.has_item(), 2.0)
	_key(KEY_D, false)
	_check(_player.items.has_item(), "走過去撿到問號箱，抽到道具")
	await _wait(0.3)
	_check(not is_instance_valid(box), "撿到後地上的問號箱消失")
	var held := _player.items.held as PowerItem.Type
	var banner := _hud_label("Banner")
	_check(
		_gm.hud.item_button.item_type == held
		and banner.visible and banner.text.begins_with("取得 %s" % PowerItem.display_name(held)),
		"撿到時道具鈕顯示道具、跳出橫幅：%s" % banner.text,
	)
	await _shot("45_item_picked_hud")

	# 身上有道具：再走過一個箱子，不會撿、箱子留著、道具沒變。
	var again := _gm.item_spawner.spawn_at(_player.global_position + Vector3(2.5, 0, 0))
	var closest := INF
	_key(KEY_D, true)
	var walk_until := _game_clock + 0.8
	while _game_clock < walk_until and is_instance_valid(again):
		closest = minf(closest, _player.flat_distance_to(again.global_position))
		await get_tree().process_frame
	_key(KEY_D, false)
	await _frames(3)
	_check(
		is_instance_valid(again) and closest < _cfg.item_pickup_radius * 0.5 and _player.items.held == held,
		"身上有道具時走過問號箱不會撿，箱子留著（最近走到 %.2f 公尺）" % closest,
	)
	_player.items.clear()
	await _clear_pickups()


## 果凍護盾：擋下一次跳斬（不扣血、不被擊飛），攻擊者被彈開；下一下照常被打；圈外扣血不擋；時間到消失。
func _test_item_shield() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(0, 0, 0))
	_ready_fighter(_dummy, Vector3(-3, 0, 0))
	_gm.camera_rig.snap_to_target()
	_player.items.give(PowerItem.Type.SHIELD)
	_check(_player.items.use() and _player.items.has_shield() and not _player.items.has_item(), "果凍護盾：用掉後開護盾、道具欄空了")
	await _frames(3)
	await _shot("46_shield_on")
	var land_at := _player.global_position + Vector3(-0.4, 0, 0)
	_cast(_dummy, land_at)
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.KNOCKBACK, 2.0)
	_check(
		_player.health.hp == _cfg.max_hp and not _player.items.has_shield()
		and _player.state == SlimeCharacter.State.FREE,
		"果凍護盾：擋下跳斬，不扣血、不被擊飛，護盾破掉（血量 %d）" % _player.health.hp,
	)
	await _wait(0.15)
	await _shot("47_shield_blocked")
	await _settle()
	var bounced := land_at.x - _dummy.global_position.x
	_check(
		bounced > _cfg.shield_bounce_distance * 0.8 and _dummy.health.hp == _cfg.max_hp,
		"果凍護盾：攻擊者被彈開 %.1f 公尺、自己不扣血" % bounced,
	)

	_ready_fighter(_dummy, Vector3(-3, 0, 0))
	_cast(_dummy, _player.global_position + Vector3(-0.4, 0, 0))
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.RECOVERY, 2.0)
	_check(_player.health.hp == _cfg.max_hp - _cfg.slash_damage, "果凍護盾：破掉之後下一下照常被打（血量 %d）" % _player.health.hp)
	await _settle()

	_ready_fighter(_player, Vector3(0, 0, 0))
	_player.items.give(PowerItem.Type.SHIELD)
	_player.items.use()
	var zone_hit: int = _cfg.zone_round_damage[0]
	_player.take_zone_damage(zone_hit)
	_check(
		_player.health.hp == _cfg.max_hp - zone_hit and _player.items.has_shield(),
		"果凍護盾：圈外扣血不擋，護盾也不會破（血量 %d）" % _player.health.hp,
	)
	_player.items.shield_left = 0.3
	await _wait(0.5)
	_check(not _player.items.has_shield(), "果凍護盾：時間到自己消失")
	_player.health.reset()
	await _settle()


## 彈簧：跳斬冷卻立刻歸零。
func _test_item_spring() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-3, 0, 0))
	_gm.camera_rig.snap_to_target()
	_cast(_player, Vector3(-1, 0, 0))
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.FREE, 3.0)
	var before := _player.slash.cooldown_left
	_player.items.give(PowerItem.Type.SPRING)
	_check(
		before > 2.0 and _player.items.use() and is_zero_approx(_player.slash.cooldown_left) and _player.can_slash(),
		"彈簧：冷卻剩 %.2f 秒時用掉，冷卻立刻歸零" % before,
	)
	_check(_cast(_player, Vector3(-3, 0, 0)), "彈簧：用完馬上放得出跳斬")
	await _settle()


## 黏液地雷：放在腳下，自己踩不會觸發；敵人踩到被黏住（定身）；沒人踩時間到消失。
func _test_item_mine() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-2, 0, 2))
	_ready_fighter(_dummy, Vector3(3, 0, 2))
	_gm.camera_rig.snap_to_target()
	_player.items.give(PowerItem.Type.MINE)
	_player.items.use()
	await _frames(2)
	var mines := get_tree().get_nodes_in_group(SlimeMine.GROUP)
	_check(mines.size() == 1 and (mines[0] as SlimeMine).placer == _player, "黏液地雷：放在腳下")
	await _wait(0.5)
	_check(
		_player.state == SlimeCharacter.State.FREE and is_instance_valid(mines[0]),
		"黏液地雷：放的人自己站在上面不會觸發",
	)
	await _shot("48_mine_placed")
	_place(_player, Vector3(-2, 0, -1.5))
	_dummy.move_input = Vector2(-1, 0)
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.STUNNED, 2.5)
	_dummy.move_input = Vector2.ZERO
	var stuck_at := _game_clock
	var stun := _dummy.stun_left()
	_check(
		_dummy.state == SlimeCharacter.State.STUNNED and absf(stun - _cfg.mine_root_time) < 0.1,
		"黏液地雷：敵人踩到被黏住 %.2f 秒（設定 %.1f）" % [stun, _cfg.mine_root_time],
	)
	await _frames(2)
	_check(get_tree().get_nodes_in_group(SlimeMine.GROUP).is_empty(), "黏液地雷：被踩到之後消失")
	await _wait(0.3)
	await _shot("49_mine_rooted")
	_dummy.move_input = Vector2(-1, 0)
	await _wait(0.3)
	var stuck_spot := _dummy.global_position
	await _until(func() -> bool: return _dummy.state == SlimeCharacter.State.FREE, 3.0)
	var stuck_for := _game_clock - stuck_at
	_dummy.move_input = Vector2.ZERO
	_check(
		absf(stuck_for - _cfg.mine_root_time) < 0.15 and stuck_spot.distance_to(_dummy.global_position) < 0.3,
		"黏液地雷：黏住期間一直推也走不動，%.2f 秒後恢復" % stuck_for,
	)

	var saved_lifetime := _cfg.mine_lifetime
	_cfg.mine_lifetime = 0.5
	_player.items.give(PowerItem.Type.MINE)
	_player.items.use()
	await _frames(2)
	var placed := get_tree().get_nodes_in_group(SlimeMine.GROUP).size()
	await _wait(0.8)
	_check(
		placed == 1 and get_tree().get_nodes_in_group(SlimeMine.GROUP).is_empty(),
		"黏液地雷：沒人踩，時間到自己消失",
	)
	_cfg.mine_lifetime = saved_lifetime
	await _settle()


## 震地：半徑內站在地上的人被往外推開、不扣血；半徑外的人不受影響；自己不動。
func _test_item_quake() -> void:
	_park_enemies()
	await _settle()
	var far := _gm.characters[2]
	_ready_fighter(_player, Vector3(0, 0, 0))
	_ready_fighter(_dummy, Vector3(2.5, 0, 0))
	_ready_fighter(far, Vector3(0, 0, -(_cfg.quake_radius + 1.5)))
	_gm.camera_rig.snap_to_target()
	await _frames(2)
	var far_start := far.global_position
	_player.items.give(PowerItem.Type.QUAKE)
	_player.items.use()
	await _frames(2)
	_check(
		_dummy.state == SlimeCharacter.State.KNOCKBACK and far.state == SlimeCharacter.State.FREE,
		"震地：半徑內的人被推、半徑外的人不受影響",
	)
	await _wait(0.15)
	await _shot("50_quake")
	await _settle()
	var pushed := _dummy.global_position.x - 2.5
	_check(
		pushed > _cfg.quake_push_distance * 0.8 and _dummy.health.hp == _cfg.max_hp,
		"震地：往外推了 %.1f 公尺、不扣血" % pushed,
	)
	_check(
		_player.global_position.length() < 0.05 and far.global_position.distance_to(far_start) < 0.05,
		"震地：自己原地不動、半徑外的人沒被推",
	)


## 變大：身體變大、跳斬攻擊圈變大（原本打不到的距離打得到）；時間到恢復。
func _test_item_grow() -> void:
	_park_enemies()
	await _settle()
	var center := Vector3(0, 0, 0)
	var normal_reach := _cfg.slash_radius + _cfg.slash_hit_leniency
	var dummy_spot := center + Vector3(normal_reach + 0.5, 0, 0)
	_ready_fighter(_player, Vector3(-4, 0, 0))
	_ready_fighter(_dummy, dummy_spot)
	_gm.camera_rig.snap_to_target()
	await _frames(2)
	_cast(_player, center)
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	_check(_dummy.health.hp == _cfg.max_hp, "變大前：落點圈外 %.2f 公尺的人打不到" % (normal_reach + 0.5))
	await _settle()

	_ready_fighter(_player, Vector3(-4, 0, 0))
	_ready_fighter(_dummy, dummy_spot)
	_player.items.give(PowerItem.Type.GROW)
	_player.items.use()
	await _wait(0.4)
	var grown_radius := _cfg.slash_radius * _cfg.grow_slash_radius_scale
	_check(
		_player.visual.grow_scale() > _cfg.grow_body_scale - 0.05 and absf(_player.slash_radius() - grown_radius) < 0.01,
		"變大：身體放大 %.2f 倍、攻擊圈半徑 %.2f" % [_player.visual.grow_scale(), _player.slash_radius()],
	)
	_cast(_player, center)
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.AIRBORNE, 1.0)
	await _wait(0.2)
	await _shot("51_grow_slash")
	await _until(func() -> bool: return _player.state == SlimeCharacter.State.RECOVERY, 2.0)
	_check(_dummy.health.hp == _cfg.max_hp - _cfg.slash_damage, "變大：同一個距離現在打得到（血量 %d）" % _dummy.health.hp)
	await _settle()
	_player.items.grow_left = 0.2
	await _wait(0.8)
	_check(
		is_equal_approx(_player.slash_radius(), _cfg.slash_radius) and _player.visual.grow_scale() < 1.01,
		"變大：時間到恢復原本大小與攻擊圈",
	)
	for character in _gm.characters:
		character.health.reset()


## 道具鈕：沒道具灰掉、有道具顯示是哪個；點一下就用；可以跟移動搖桿同時按；鍵盤 Q 也能用。
func _test_item_button() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(-3, 0, 2))
	_player.items.clear()
	_gm.camera_rig.snap_to_target()
	await _frames(2)
	var button := _gm.hud.item_button
	_check(button.visible and button.item_type == ItemSlot.NONE, "道具鈕：沒道具時灰掉")
	await _shot("52_item_button_empty")
	_player.items.give(PowerItem.Type.SPRING)
	_player.slash.cooldown_left = 3.0
	await _frames(2)
	_check(button.item_type == PowerItem.Type.SPRING, "道具鈕：有道具時顯示道具")
	await _shot("53_item_button_ready")

	var left := _stick_center(_gm.hud.move_stick)
	var center := _control_center(button)
	_touch(0, left, true)
	_drag(0, left + Vector2(90, 0))
	await _wait(0.2)
	_touch(1, center, true)
	await _frames(2)
	_check(
		not _player.items.has_item() and is_zero_approx(_player.slash.cooldown_left),
		"道具鈕：點一下就用掉道具（彈簧讓冷卻歸零）",
	)
	_check(
		_gm.hud.move_stick.is_pressed and button.is_pressed and _player.velocity.x > 1.0,
		"道具鈕：可以一邊推移動搖桿一邊按，互不干擾",
	)
	_touch(1, center, false)
	await _frames(2)
	_check(_gm.hud.move_stick.is_pressed and not button.is_pressed, "放開道具鈕不影響移動搖桿")
	_touch(0, left + Vector2(90, 0), false)
	await _wait(0.2)

	_player.items.give(PowerItem.Type.SHIELD)
	_key(KEY_Q, true)
	await _frames(2)
	_key(KEY_Q, false)
	_check(not _player.items.has_item() and _player.items.has_shield(), "鍵盤 Q 用掉道具（開了護盾）")
	_player.items.clear()
	await _settle()


## AI 會走去撿問號箱，有道具會照規則用（震地、被瞄準開護盾、出手前變大）。
func _test_ai_items() -> void:
	_park_enemies()
	await _settle()
	var ai := _dummy
	# 其他人都先開長時間無敵，AI 沒有目標，只會去撿東西。
	for character in _gm.characters:
		character.items.clear()
		if character != ai:
			character.invuln_left = 30.0
	_ready_fighter(ai, Vector3(-4, 0, 3))
	_place(_player, Vector3(5, 0, -5))
	_gm.camera_rig.snap_to_target()
	var box := _gm.item_spawner.spawn_at(ai.global_position + Vector3(3.5, 0, 0))
	_set_ai_enabled_for(ai, true)
	await _until(func() -> bool: return ai.items.has_item(), 6.0)
	_check(ai.items.has_item() and not is_instance_valid(box), "AI 會走去撿問號箱")
	_set_ai_enabled_for(ai, false)
	await _settle()

	_item_uses.clear()
	GameEvents.item_used.connect(_record_item_use)

	# 震地：玩家站在旁邊。
	ai.items.clear()
	ai.items.give(PowerItem.Type.QUAKE)
	_ready_fighter(ai, Vector3(-3, 0, 2))
	_ready_fighter(_player, Vector3(-1, 0, 2))
	_gm.camera_rig.snap_to_target()
	_set_ai_enabled_for(ai, true)
	await _until(func() -> bool: return not ai.items.has_item(), 2.0)
	_set_ai_enabled_for(ai, false)
	_check(_ai_used(ai, PowerItem.Type.QUAKE), "AI 身邊有敵人會用震地")
	await _shot("54_ai_quake")
	await _settle()

	# 果凍護盾：玩家正在瞄準他。
	ai.items.give(PowerItem.Type.SHIELD)
	_ready_fighter(ai, Vector3(-3, 0, 2))
	_ready_fighter(_player, Vector3(-3, 0, -3))
	ai.slash.cooldown_left = _cfg.slash_cooldown
	_player.slash.begin_aim()
	_player.slash.update_aim(ai.global_position)
	_set_ai_enabled_for(ai, true)
	await _until(func() -> bool: return not ai.items.has_item(), 2.0)
	_set_ai_enabled_for(ai, false)
	_player.slash.cancel_aim()
	_check(_ai_used(ai, PowerItem.Type.SHIELD) and ai.items.has_shield(), "AI 被瞄準時開果凍護盾")
	ai.items.clear()
	await _settle()

	# 變大：要出手前。
	ai.items.give(PowerItem.Type.GROW)
	_ready_fighter(ai, Vector3(-3, 0, 2))
	_ready_fighter(_player, Vector3(1, 0, 2))
	_set_ai_enabled_for(ai, true)
	await _until(func() -> bool: return not ai.items.has_item(), 2.0)
	_set_ai_enabled_for(ai, false)
	_check(_ai_used(ai, PowerItem.Type.GROW), "AI 要出手前會變大")
	GameEvents.item_used.disconnect(_record_item_use)
	for character in _gm.characters:
		character.items.clear()
		character.invuln_left = 0.0
		character.health.reset()
	await _settle()
	await _clear_pickups()


## 死亡清空：身上的道具、還在生效的護盾與變大都沒了，道具鈕變回灰的。
func _test_item_death_clear() -> void:
	_park_enemies()
	await _settle()
	_ready_fighter(_player, Vector3(0, 0, 0))
	_player.items.give(PowerItem.Type.MINE)
	_player.items.shield_left = 5.0
	_player.items.grow_left = 5.0
	_dummy.invuln_left = 0.0
	_player.receive_hit(_dummy, _cfg.max_hp, Vector3.LEFT)
	_check(
		not _player.is_alive() and not _player.items.has_item()
		and not _player.items.has_shield() and not _player.items.is_grown(),
		"死亡後道具、護盾、變大都清空",
	)
	await _frames(3)
	_check(_gm.hud.item_button.item_type == ItemSlot.NONE, "死亡後道具鈕變回灰的")
	await _settle()


## 命數與出局：命用完出局不再復活、排名與 HUD 標出局、最後一圈開始縮之後死了直接出局、玩家出局進觀戰。
func _test_lives_and_elimination() -> void:
	await _settle()
	var mm := _gm.match_manager
	var saved_lives := _cfg.lives
	var banner := _hud_label("Banner")
	var kills_label := _hud_label("KillsLabel")
	var respawn_label := _hud_label("RespawnLabel")
	var home := Vector3(0, 0, 1.5)
	_ready_fighter(_player, home)

	# 兩條命：死第一次會復活，死第二次出局。
	_cfg.lives = 2
	_dummy.deaths = 0
	_ready_fighter(_dummy, Vector3(-3, 0, -2))
	_kill_by_zone(_dummy)
	_check(mm.lives_left(_dummy) == 1 and not mm.is_eliminated(_dummy), "兩條命：死一次還剩 1 條、沒出局")
	await _until(func() -> bool: return _dummy.is_alive(), _cfg.respawn_delay + 2.0)
	_check(_dummy.is_alive(), "還有命就會復活")
	var dummy_rank := _rank_label_of(_dummy)
	_check(dummy_rank != null and dummy_rank.text.ends_with("♥1"), "排名欄顯示剩幾條命（%s）" % (dummy_rank.text if dummy_rank else "找不到"))
	_ready_fighter(_dummy, Vector3(-3, 0, -2))
	_kill_by_zone(_dummy)
	_check(mm.is_eliminated(_dummy), "命用完就出局")
	var others := _gm.characters.size() - 1
	_check(
		banner.visible and banner.text == "%s 出局，剩 %d 人" % [_dummy.display_name, others],
		"別人出局時 HUD 跳出「%s」" % banner.text,
	)
	await _wait(_cfg.respawn_delay + 1.0)
	_check(not _dummy.is_alive(), "出局的人不會復活")
	var ranking := mm.get_ranking()
	_check(ranking[ranking.size() - 1] == _dummy, "出局的人排名掉到最後")
	dummy_rank = _rank_label_of(_dummy)
	_check(dummy_rank != null and dummy_rank.text.ends_with("出局"), "排名欄標出局（%s）" % (dummy_rank.text if dummy_rank else "找不到"))
	_check(mm.is_running(), "還有好幾個人沒出局，比賽繼續")
	_revive(_dummy, Vector3(-3, 0, -2))

	# 玩家只剩一條命：被圈扣死就出局，畫面中間寫觀戰中。
	_cfg.lives = 1
	_player.deaths = 0
	_ready_fighter(_player, home)
	_kill_by_zone(_player)
	await _frames(2)
	_check(
		mm.is_eliminated(_player) and banner.text == GameHUD.ZONE_DEATH_TEXT + "，出局",
		"玩家出局，HUD 跳出「%s」" % banner.text,
	)
	await _wait(_cfg.respawn_delay + 0.5)
	_check(
		not _player.is_alive() and respawn_label.visible and respawn_label.text == GameHUD.SPECTATE_TEXT,
		"玩家出局後不復活，畫面寫「%s」" % respawn_label.text,
	)
	_check(kills_label.text.ends_with("出局"), "左上角寫出局（%s）" % kills_label.text)
	_revive(_player, home)

	# 最後一圈開始縮的那一刻起，命再多死了也直接出局。
	_cfg.lives = 999
	var cutoff: float = _cfg.zone_round_shrink_at[_cfg.no_respawn_from_round - 1]
	var closed := [0]
	var on_closed := func() -> void: closed[0] += 1
	mm.respawn_closed.connect(on_closed)
	# 單項測試期間對戰時鐘是關的，這段要開著，跨過那一刻才會發訊號。
	mm.process_mode = Node.PROCESS_MODE_INHERIT
	# 跳到後期圈很小，其他人可能站在圈外；先讓大家無敵，免得被圈扣死。
	for character in _gm.characters:
		character.invuln_left = 100.0
	await _set_match_elapsed(cutoff - 1.0)
	_check(mm.respawn_open() and closed[0] == 0, "第 %d 圈開始縮之前還能復活" % _cfg.no_respawn_from_round)
	_check(kills_label.text.ends_with("條命"), "左上角寫剩幾條命（%s）" % kills_label.text)
	await _set_match_elapsed(cutoff + 0.5)
	_check(not mm.respawn_open() and closed[0] == 1, "第 %d 圈開始縮之後不能復活" % _cfg.no_respawn_from_round)
	_check(
		banner.visible and banner.text == GameHUD.RESPAWN_CLOSED_TEXT,
		"不再復活時 HUD 跳出「%s」" % banner.text,
	)
	_check(kills_label.text.ends_with("不能再復活"), "左上角改寫不能再復活（%s）" % kills_label.text)
	var late := _gm.characters[2]
	late.deaths = 0
	_ready_fighter(late, _gm.safe_zone.center + Vector3(2, 0, 0))
	_kill_by_zone(late)
	_check(mm.is_eliminated(late), "不再復活之後，命再多死了也直接出局")
	await _wait(_cfg.respawn_delay + 1.0)
	_check(not late.is_alive(), "不再復活之後死掉的人沒有復活")
	mm.respawn_closed.disconnect(on_closed)
	mm.process_mode = Node.PROCESS_MODE_DISABLED
	await _set_match_elapsed(0.0)
	_revive(late, Vector3(3, 0, -2))

	_cfg.lives = saved_lives
	for character in _gm.characters:
		character.deaths = 0
		character.invuln_left = 0.0
	_ready_fighter(_player, home)
	await _settle()


## 用圈外傷害把角色一次扣死（沒有擊殺者）。
func _kill_by_zone(character: SlimeCharacter) -> void:
	character.invuln_left = 0.0
	character.take_zone_damage(_cfg.max_hp)


## 測試用：把出局的人放回場上（正式遊戲裡出局不能撤銷）。
func _revive(character: SlimeCharacter, point: Vector3) -> void:
	_gm.match_manager._eliminated.erase(character)
	character.deaths = 0
	if not character.is_alive():
		character.respawn(point)
	_ready_fighter(character, point)


## HUD 右上角排名欄裡寫著這個角色的那一行。
func _rank_label_of(character: SlimeCharacter) -> Label:
	for i in _gm.characters.size():
		var label := _hud_label("Rank%d" % (i + 1))
		if label.visible and label.text.contains(character.display_name):
			return label
	return null


## AI 全開、時間快轉，玩家掛機，打到分出勝負（最後活著的人，或時間到活著的人裡擊殺最多）。
## 這場用「書和道具都有」模式，順便看 AI 撿箱子、用道具。每次死亡都檢查出局規則。
func _test_full_match() -> void:
	var saved_mode := _cfg.pickup_mode
	_cfg.pickup_mode = GameConfig.PickupMode.BOTH
	for character in _gm.characters:
		character.kills = 0
		character.deaths = 0
	var mm := _gm.match_manager
	var cutoff: float = _cfg.zone_round_shrink_at[_cfg.no_respawn_from_round - 1]
	var rule_broken: Array[String] = []
	var eliminations := [0]
	var on_death := func(victim: SlimeCharacter, _killer: SlimeCharacter, eliminated: bool) -> void:
		var should := victim.deaths >= _cfg.lives or mm.elapsed() >= cutoff
		if eliminated != should:
			rule_broken.append("%s 第 %d 次死（第 %.0f 秒）出局=%s" % [victim.display_name, victim.deaths, mm.elapsed(), eliminated])
		if eliminated:
			eliminations[0] += 1
	mm.death_resolved.connect(on_death)
	_set_ai_enabled(true)
	_gm.feedback.base_time_scale = FAST_FORWARD
	var hits := [0]
	GameEvents.character_hit.connect(func(_v: SlimeCharacter, _a: SlimeCharacter, _d: int, _l: bool) -> void:
		hits[0] += 1)
	var books_taken := [0]
	GameEvents.book_acquired.connect(func(_c: SlimeCharacter, _t: int) -> void: books_taken[0] += 1)
	var items_taken := [0]
	GameEvents.item_acquired.connect(func(_c: SlimeCharacter, _t: int) -> void: items_taken[0] += 1)
	_item_uses.clear()
	GameEvents.item_used.connect(_record_item_use)
	var saw_shrink := [false]
	_gm.safe_zone.shrink_started.connect(func() -> void: saw_shrink[0] = true)
	var zone_shot_at: float = _cfg.zone_round_shrink_end_at[0] + 2.0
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
	mm.death_resolved.disconnect(on_death)
	var winner := _gm.match_manager.winner
	_check(not _gm.match_manager.is_running(), "對戰會結束")
	_check(rule_broken.is_empty(), "完整對戰：每次死亡都照規則出局（命用完或第 %d 圈之後）%s" % [
		_cfg.no_respawn_from_round, "" if rule_broken.is_empty() else "：" + "；".join(rule_broken),
	])
	_check(eliminations[0] > 0, "完整對戰：有人出局（共 %d 人）" % eliminations[0])
	var eliminated_alive := false
	for character in _gm.characters:
		eliminated_alive = eliminated_alive or (mm.is_eliminated(character) and character.is_alive())
	_check(not eliminated_alive, "完整對戰：出局的人到最後都沒有復活")
	_check(hits[0] > 0, "AI 會主動攻擊並命中（共命中 %d 次）" % hits[0])
	_check(books_taken[0] > 0, "完整對戰：會出技能書而且有人撿（共撿走 %d 本）" % books_taken[0])
	_check(items_taken[0] > 0, "完整對戰（書和道具都有）：會出問號箱而且有人撿（共撿 %d 個）" % items_taken[0])
	var used_names: Array[String] = []
	for use in _item_uses:
		var type: int = use["type"]
		var item_name := PowerItem.display_name(type as PowerItem.Type)
		if not (use["character"] as SlimeCharacter).is_local_player and not used_names.has(item_name):
			used_names.append(item_name)
	_check(not used_names.is_empty(), "完整對戰：AI 會用道具（用過：%s）" % "、".join(used_names))
	_check(saw_shrink[0], "完整對戰：安全區有開始縮小（結束時半徑 %.1f）" % _gm.safe_zone.radius)
	_check(saw_concealed, "完整對戰：有人躲進草叢隱身過")
	_check(saw_flattened, "完整對戰：有草叢被跳斬壓平過")
	var survivors := mm.survivors()
	var by_kills := winner != null and winner.kills >= _cfg.kill_target
	var last_one := winner != null and survivors.size() == 1 and survivors[0] == winner
	var by_time := (
		winner != null and is_zero_approx(mm.time_left) and not mm.is_eliminated(winner)
		and winner == mm.get_ranking()[0]
	)
	var how := "先拿到 %d 殺" % _cfg.kill_target if by_kills else ("最後活著的人" if last_one else "時間到，活著的人裡擊殺最多")
	_check(by_kills or last_one or by_time, "勝負判定正確：%s 獲勝（%d 殺，剩 %.0f 秒，%s）" % [
		winner.display_name if winner else "沒有人", winner.kills if winner else 0, mm.time_left, how,
	])
	_check(mm.get_ranking()[0] == winner, "結算排名第一是贏家")
	_check(_player.controls_locked, "結束後鎖住操作")
	_cfg.pickup_mode = saved_mode
	await _real_wait(2.0)
	await _shot("16_result")


## 跑滿 180 秒，確認時間到會結束：命數調到用不完，到了不再復活的那一圈之前讓大家休戰（全員無敵），
## 撐到時間到。活著的人擊殺數一樣就進加時，加時解除休戰，死了直接出局，先分出唯一領先者或剩一人就結束。
func _test_time_up() -> void:
	var saved_lives := _cfg.lives
	var saved_kill_target := _cfg.kill_target
	_cfg.lives = 999
	_cfg.kill_target = 999
	var mm := _gm.match_manager
	var cutoff: float = _cfg.zone_round_shrink_at[_cfg.no_respawn_from_round - 1]
	_gm.feedback.base_time_scale = FAST_FORWARD
	var saw_overtime := [false]
	mm.overtime_started.connect(func() -> void: saw_overtime[0] = true)
	var overtime_deaths: Array[bool] = []
	mm.death_resolved.connect(func(_v: SlimeCharacter, _k: SlimeCharacter, eliminated: bool) -> void:
		if mm.state == MatchManager.State.OVERTIME:
			overtime_deaths.append(eliminated))
	var boxes_seen := false
	var button_seen := false
	var truce := false
	var deadline := Time.get_ticks_msec() + 240000
	while mm.is_running() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		boxes_seen = boxes_seen or not get_tree().get_nodes_in_group(ItemBox.GROUP).is_empty()
		button_seen = button_seen or _gm.hud.item_button.visible
		var in_overtime := mm.state == MatchManager.State.OVERTIME
		var want_truce := mm.elapsed() >= cutoff - 2.0 and not in_overtime
		if want_truce or (truce and in_overtime):
			truce = want_truce
			for character in _gm.characters:
				character.invuln_left = 1000.0 if truce else 0.0
	_gm.feedback.base_time_scale = 1.0
	var survivors := mm.survivors()
	survivors.sort_custom(mm._ranks_higher)
	var ranking := _gm.match_manager.get_ranking()
	_check(not _gm.match_manager.is_running(), "180 秒時間到，對戰結束")
	_check(is_zero_approx(_gm.match_manager.time_left), "計時器歸零")
	_check(mm.winner == ranking[0] and not mm.is_eliminated(mm.winner), "活著的人裡擊殺最多的獲勝（%s，%d 殺）" % [ranking[0].display_name, ranking[0].kills])
	_check(
		survivors.size() < 2 or survivors[0].kills > survivors[1].kills,
		"勝者是活著的人裡擊殺數唯一最高（剩 %d 人，有無進加時：%s）" % [survivors.size(), saw_overtime[0]],
	)
	_check(not overtime_deaths.has(false), "加時賽死掉的人直接出局（加時死了 %d 次）" % overtime_deaths.size())
	_check(
		absf(_gm.safe_zone.radius - _cfg.zone_round_radius.back()) < 0.01,
		"跑滿時間後安全區停在最後一圈的半徑（%.1f）" % _gm.safe_zone.radius,
	)
	_check(
		boxes_seen == _cfg.items_enabled() and button_seen == _cfg.items_enabled(),
		"整場撿取模式 %s：問號箱%s出現、道具鈕%s出現" % [
			GameConfig.PickupMode.keys()[_cfg.pickup_mode],
			"有" if boxes_seen else "沒有", "有" if button_seen else "沒有",
		],
	)
	_cfg.lives = saved_lives
	_cfg.kill_target = saved_kill_target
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
	var total_deaths := 0
	for character in _gm.characters:
		total_deaths += character.deaths
	_check(
		total_deaths == 0 and _gm.match_manager.survivors().size() == _gm.characters.size(),
		"再來一局：命數回滿、沒有人出局",
	)
	_check(not _player.controls_locked and _player.is_alive(), "再來一局：玩家可以操作")
	_check(is_equal_approx(Engine.time_scale, 1.0), "再來一局：時間速度正常")
	_check(_gm.hud.move_stick.visible and _gm.hud.aim_stick.visible, "再來一局：搖桿回來了")

	# 另一種贏法：還有好幾個人活著，誰先拿到目標殺數就直接贏。
	var mm := _gm.match_manager
	_player.kills = _cfg.kill_target - 1
	_dummy.invuln_left = 0.0
	_dummy.receive_hit(_player, _cfg.max_hp, Vector3.RIGHT)
	_check(
		not mm.is_running() and mm.winner == _player and mm.survivors().size() == _gm.characters.size(),
		"先拿到 %d 殺直接獲勝（場上 %d 人都還沒出局）" % [_cfg.kill_target, mm.survivors().size()],
	)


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


## 只開關某一隻 AI 的控制器（道具測試用）。
func _set_ai_enabled_for(character: SlimeCharacter, enabled: bool) -> void:
	for child in character.get_children():
		if child is AIController:
			child.process_mode = Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED
	character.move_input = Vector2.ZERO
	character.slash.cancel_aim()


## 把地上的技能書、問號箱、地雷全部清掉。
func _clear_pickups() -> void:
	for group: StringName in [BookPickup.GROUP, ItemBox.GROUP, SlimeMine.GROUP]:
		for node in get_tree().get_nodes_in_group(group):
			node.queue_free()
	await _frames(1)


## 對戰計時與自動出書、出問號箱一起開關。重新打開時把時間調回開場。
func _set_match_clock_enabled(enabled: bool) -> void:
	var mode := Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED
	_gm.match_manager.process_mode = mode
	_gm.book_spawner.process_mode = mode
	_gm.item_spawner.process_mode = mode
	if enabled:
		_gm.match_manager.time_left = _cfg.match_duration


## 把對戰調到「已經過了 elapsed 秒」，等安全區跟上。
func _set_match_elapsed(elapsed: float) -> void:
	_gm.match_manager.time_left = _cfg.match_duration - elapsed
	await _frames(2)


## around 周圍半徑 reach 的八個方向裡，離所有史萊姆最遠的那一點（放東西時不會被順手撿走）。
func _point_away_from_slimes(reach: float, around := Vector3.ZERO) -> Vector3:
	var best := around
	var best_distance := -1.0
	for i in 8:
		var angle := TAU * i / 8.0
		var point := around + Vector3(cos(angle), 0.0, sin(angle)) * reach
		var nearest := INF
		for character in _gm.characters:
			nearest = minf(nearest, character.flat_distance_to(point))
		if nearest > best_distance:
			best_distance = nearest
			best = point
	return best


func _check_zone(elapsed: float, expected_radius: float, expected_center: Vector3, label: String) -> void:
	await _set_match_elapsed(elapsed)
	var zone := _gm.safe_zone
	var center_error := Vector2(zone.center.x - expected_center.x, zone.center.z - expected_center.z).length()
	_check(
		absf(zone.radius - expected_radius) < 0.02 and center_error < 0.02,
		"縮圈時刻表－%s：第 %d 秒半徑 %.2f（應為 %.2f）、圓心差 %.2f" % [
			label, int(elapsed), zone.radius, expected_radius, center_error,
		],
	)


## 離 around 剛好 reach 公尺、又在場地地板上（離牆至少 0.8 公尺）的點，從八個方向挑。
func _floor_points_outside(around: Vector3, reach: float) -> Array[Vector3]:
	var limit := _cfg.arena_half_size - 0.8
	var points: Array[Vector3] = []
	for i in 8:
		var angle := TAU * i / 8.0
		var point := around + Vector3(cos(angle), 0.0, sin(angle)) * reach
		point.y = 0.0
		if absf(point.x) <= limit and absf(point.z) <= limit:
			points.append(point)
	return points


func _record_item_use(character: SlimeCharacter, item_type: int) -> void:
	_item_uses.append({"character": character, "type": item_type})


func _ai_used(character: SlimeCharacter, type: PowerItem.Type) -> bool:
	for use in _item_uses:
		if use["character"] == character and use["type"] == type:
			return true
	return false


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


## parent 底下第 skip 個之後新加的像素特效（照加入順序）。
func _new_vfx(parent: Node, skip: int) -> Array[SpriteVfx]:
	var found: Array[SpriteVfx] = []
	for child in parent.get_children():
		if child is SpriteVfx and not child.is_queued_for_deletion():
			found.append(child)
	return found.slice(skip)


## parent 底下現在有幾個像素特效。
func _count_vfx(parent: Node) -> int:
	var count := 0
	for child in parent.get_children():
		if child is SpriteVfx and not child.is_queued_for_deletion():
			count += 1
	return count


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


func _control_center(control: Control) -> Vector2:
	return get_viewport().get_final_transform() * (control.global_position + control.size * 0.5)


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
