extends Node
## 普攻與大劍客外觀的測試（正常遊玩不會載入）。
## 測試：godot --headless --path . --fixed-fps 60 res://scenes/debug/MeleeTest.tscn -- --autotest-melee
## 截圖：godot --path . --resolution 1559x720 res://scenes/debug/MeleeTest.tscn -- --autotest-melee --shots（存到 .autotest/gladiator/）
## 參數用 --autotest 開頭，成就才會寫到測試用的存檔。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FrameClock := preload("res://scripts/debug/frame_clock.gd")
const FLAG := "--autotest-melee"
const SHOTS_FLAG := "--shots"
const MATCH_SCENE_PATH := "res://scenes/main/Main.tscn"
const SHOT_DIR := "res://.autotest/gladiator/"
const FAR := Vector3(0.0, 0.0, -6.0)

var _passes := 0
var _failures: Array[String] = []
var _gm: GameManager
var _me: SlimeCharacter
var _foe: SlimeCharacter
var _other: SlimeCharacter


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("普攻測試要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	if SHOTS_FLAG in OS.get_cmdline_user_args():
		await _take_shots()
		get_tree().quit()
		return
	if not await FrameClock.is_fixed(get_tree()):
		push_error("普攻測試要加 --fixed-fps 60，照真實時間跑結果會跟著機器忙不忙變")
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	await _open_match(4, 6)
	await _test_damage_and_combo()
	await _test_cone()
	await _test_refund()
	await _test_slash_out_of_swing()
	await _test_blocked_states()
	await _test_rules()
	await _test_speed_and_facing()
	await _test_input()
	await _test_ai()
	await _test_visual()
	print("[meleetest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures.size()])
	get_tree().quit(1 if not _failures.is_empty() else 0)


## 傷害、三段連擊、第三下推開、停手後從第一下重來。
func _test_damage_and_combo() -> void:
	_reset()
	var hp := _foe.health.hp
	var steps: Array[int] = []
	var damages: Array[int] = []
	var states: Array[int] = []
	var drift: Array[float] = []
	for i in 3:
		_foe.global_position = Vector3(1.5, 0.0, 0.0)
		_check(_me.melee.request_attack(), "第 %d 下揮得出來" % (i + 1))
		steps.append(_me.melee.step)
		await _until(func() -> bool: return _foe.health.hp < hp, 1.0)
		damages.append(hp - _foe.health.hp)
		states.append(_foe.state)
		hp = _foe.health.hp
		await _until(func() -> bool: return not _me.melee.is_attacking(), 1.5)
		drift.append(_foe.global_position.x - 1.5)
	_check(steps == [0, 1, 2], "連按三次是第一、二、三段（%s）" % [steps])
	_check(damages == [20, 20, 20], "每下 20 傷害（%s）" % [damages])
	_check(states[0] == SlimeCharacter.State.FREE and states[1] == SlimeCharacter.State.FREE, "前兩下不打斷對方")
	_check(states[2] == SlimeCharacter.State.KNOCKBACK, "第三下把人推開")
	_check(absf(drift[0]) < 0.05 and absf(drift[1]) < 0.05 and drift[2] > 0.8 and drift[2] < 3.0, "只有第三下位移、而且是小擊退（%s）" % [drift])
	_me.melee.request_attack()
	_check(_me.melee.step == 0, "第三下之後回到第一段")
	await _wait(1.2)
	_me.melee.request_attack()
	_check(_me.melee.step == 0, "停手超過接招時間：從第一段重來")
	_reset()
	# 按住：兩秒大約揮 4 下，五下打倒 100 血。
	var swings := [0]
	var count := func(who: SlimeCharacter, _step: int) -> void: swings[0] += 1 if who == _me else 0
	GameEvents.melee_swung.connect(count)
	var clock := 0.0
	while clock < 2.0:
		_me.melee.request_attack()
		await get_tree().process_frame
		clock += get_process_delta_time()
	GameEvents.melee_swung.disconnect(count)
	_check(swings[0] >= 3 and swings[0] <= 4, "按住兩秒揮 %d 下（一下約 0.5 秒）" % swings[0])


func _test_cone() -> void:
	# [角度, 距離, 打不打得到]
	for case: Array in [[0.0, 2.1, true], [55.0, 2.0, true], [-55.0, 2.0, true], [66.0, 2.0, false], [180.0, 1.3, false], [0.0, 2.35, false]]:
		_reset()
		_foe.global_position = Vector3.BACK.rotated(Vector3.UP, deg_to_rad(case[0])) * case[1]
		_me.facing = Vector3.BACK
		# 直接驗判定，不讓自動面向幫忙轉過去。
		var result := DamageSystem.cone_attack(_me, Vector3.BACK, 0.0)
		_check(result.victims.has(_foe) == case[2] and (_foe.health.hp < 100) == case[2], "扇形：偏 %d 度、%.2f 公尺 → %s" % [case[0], case[1], "打到" if case[2] else "打不到"])
	_reset()
	_foe.global_position = Vector3(0.0, 0.0, 1.5)
	_foe.visual_height = 2.5
	_check(DamageSystem.cone_attack(_me, Vector3.BACK, 0.0).victims.is_empty(), "跳得比劍高的人砍不到")
	_foe.visual_height = 0.0


func _test_refund() -> void:
	_reset()
	_other.global_position = Vector3(0.0, 0.0, 1.6)
	_foe.global_position = Vector3(0.9, 0.0, 1.4)
	_me.slash.cooldown_left = 2.0
	# 冷卻自己也在走：先記下走了多久。
	var seen := [0]
	var spent := [0.0]
	var on_land := func(_a: SlimeCharacter, victims: Array, _k: int) -> void: seen[0] = victims.size()
	GameEvents.melee_landed.connect(on_land)
	_me.melee.request_attack()
	while seen[0] == 0 and spent[0] < 1.0:
		var before := _me.slash.cooldown_left
		await get_tree().process_frame
		if seen[0] == 0:
			spent[0] += before - _me.slash.cooldown_left
	GameEvents.melee_landed.disconnect(on_land)
	var refunded: float = 2.0 - spent[0] - _me.slash.cooldown_left
	_check(seen[0] == 2, "一下打中兩個人")
	_check(refunded > 0.45 and refunded < 0.62, "打中兩個人跳斬也只少等一次 0.5 秒（少了 %.2f，含一幀的冷卻）" % refunded)
	_reset()
	_foe.global_position = FAR
	_me.slash.cooldown_left = 2.0
	_me.melee.request_attack()
	await _wait(0.5)
	_check(_me.slash.cooldown_left > 1.4 and _me.slash.cooldown_left < 1.6, "揮空不減（剩 %.2f）" % _me.slash.cooldown_left)


func _test_slash_out_of_swing() -> void:
	for wait: float in [0.05, 0.3]:
		_reset()
		_me.melee.request_attack()
		await _wait(wait)
		_check(_me.melee.is_attacking(), "揮到 %.2f 秒，還在揮" % wait)
		var hp := _foe.health.hp
		_check(_me.slash.release_toward(Vector3(-3.0, 0.0, 0.0)) and _me.state == SlimeCharacter.State.WINDUP, "揮到 %.2f 秒接跳斬：當場起跳" % wait)
		_check(not _me.melee.is_attacking(), "起跳後這一下普攻就作廢")
		_check(is_equal_approx(_me.slash.windup_time(), Cfg.data.slash_windup_time), "蓄勢時間沒變")
		await _until(func() -> bool: return _me.state == SlimeCharacter.State.FREE, 2.0)
		_check(_foe.health.hp == hp, "作廢的那一下沒有再打到人")


func _test_blocked_states() -> void:
	_reset()
	_me.slash.release_toward(Vector3(-3.0, 0.0, 0.0))
	var tried := {}
	var swung := [false]
	while _me.state != SlimeCharacter.State.FREE:
		tried[_me.state] = true
		swung[0] = swung[0] or _me.melee.request_attack()
		await get_tree().process_frame
	_check(tried.has(SlimeCharacter.State.WINDUP) and tried.has(SlimeCharacter.State.AIRBORNE) and tried.has(SlimeCharacter.State.RECOVERY) and not swung[0], "跳斬蓄勢、滯空、落地硬直都不能普攻")
	_reset()
	_me.apply_stun(0.5)
	_check(not _me.melee.request_attack(), "暈著不能揮")
	_reset()
	_me.invuln_left = 1.0
	_check(not _me.melee.request_attack(), "復活無敵中不能揮（跟跳斬一樣）")
	_reset()
	_me.controls_locked = true
	_check(not _me.melee.request_attack(), "操作鎖住時不能揮")
	_me.controls_locked = false
	_reset()
	# 揮到一半被打死：不能揮，那一下也不會再打到人。
	_me.melee.request_attack()
	await _wait(0.05)
	_me.receive_hit(_other, 100, Vector3.RIGHT)
	_check(not _me.is_alive() and not _me.melee.request_attack(), "死人不能揮")
	await _wait(0.6)
	_check(_foe.health.hp == 100, "揮到一半死掉，那一下不算")


func _test_rules() -> void:
	_reset()
	_foe.invuln_left = 5.0
	_check(DamageSystem.cone_attack(_me, Vector3.RIGHT, 0.0).victims.is_empty() and _foe.health.hp == 100, "復活無敵的人砍不到")
	_reset()
	_foe.items.shield_left = 5.0
	_me.slash.cooldown_left = 3.0
	_me.melee.request_attack()
	await _wait(0.3)
	_check(_foe.health.hp == 100 and not _foe.items.has_shield() and _me.state == SlimeCharacter.State.KNOCKBACK, "護盾擋下一劍、護盾破掉、揮的人被彈開")
	_check(_me.slash.cooldown_left > 2.6, "只砍到護盾不減跳斬等待（剩 %.2f）" % _me.slash.cooldown_left)
	_reset()
	_foe.health.hp = 20
	var kills := _me.kills
	var deaths := _foe.deaths
	_me.melee.request_attack()
	await _until(func() -> bool: return not _foe.is_alive(), 1.0)
	_check(not _foe.is_alive() and _me.kills == kills + 1 and _foe.deaths == deaths + 1, "普攻打倒人算擊殺")
	_check(is_equal_approx(Engine.time_scale, 1.0), "普攻的擊殺沒有慢動作")
	var after := DamageSystem.cone_attack(_me, Vector3.RIGHT, 0.0)
	_check(after.victims.is_empty(), "倒下的人不會再被砍")
	_reset()
	_me.stats.attack_damage = 33
	_me.melee.request_attack()
	await _until(func() -> bool: return _foe.health.hp < 100, 1.0)
	_check(_foe.health.hp == 67 and _foe.stats.attack_damage == 20, "普攻傷害看自己那份屬性（剩 %d）" % _foe.health.hp)
	_me.stats.attack_damage = 20
	_reset()
	_me.melee.request_attack()
	await _until(func() -> bool: return _me.hit_stop.is_active(), 1.0)
	_check(_me.hit_stop.time_left <= 0.041 and _foe.hit_stop.is_active() and not _other.hit_stop.is_active(), "打擊停頓只停雙方、不超過 0.04 秒（%.3f）" % _me.hit_stop.time_left)


func _test_speed_and_facing() -> void:
	_reset()
	_foe.global_position = Vector3(-1.2, 0.0, 1.0)
	_other.global_position = Vector3(2.0, 0.0, 0.0)
	_me.facing = Vector3.RIGHT
	_me.melee.request_attack()
	await _wait(0.1)
	var toward := (_foe.global_position - _me.global_position).normalized()
	_check(_me.facing.dot(toward) > 0.99, "自動面向最近的對手")
	_reset()
	_foe.global_position = FAR
	_key(KEY_S, true)
	await _wait(0.25)
	var full := _me.velocity.length()
	_key(KEY_S, false)
	_key(KEY_D, true)
	await _frames(3)
	_me.melee.request_attack()
	_check(_me.melee.direction.dot(Vector3.RIGHT) > 0.99, "附近沒人：朝移動的方向揮")
	await _wait(0.2)
	var slow := _me.velocity.length()
	_check(absf(slow / full - 0.55) < 0.02, "揮劍時跑速剩 55%%（%.2f → %.2f）" % [full, slow])
	_key(KEY_D, false)
	await _frames(2)
	_reset()
	_me.melee.can_see = func(who: SlimeCharacter) -> bool: return who != _foe
	_me.facing = Vector3.LEFT
	_me.melee.request_attack()
	_check(_me.melee.direction.dot(Vector3.LEFT) > 0.99, "看不到的人不會自動面向過去")
	_me.melee.can_see = Callable()


## 真的輸入：普攻鈕、滑鼠左鍵、J；手指模擬出來的滑鼠、滑鼠模擬出來的觸控都不會誤觸。
func _test_input() -> void:
	var button := _gm.hud.attack_button
	var center := button.global_position + button.size * 0.5
	_reset()
	_touch(3, center, true)
	await _frames(3)
	_check(_me.melee.is_attacking() and button.is_pressed and not _gm.hud.aim_stick.is_pressed, "按普攻鈕會揮，不會碰到跳斬搖桿")
	_touch(3, center, false)
	await _wait(1.0)
	_check(not _me.melee.is_attacking() and not button.is_pressed, "放開就停")
	_reset()
	_mouse_left(true, 0)
	await _frames(3)
	_check(_me.melee.is_attacking() and _me.state == SlimeCharacter.State.FREE, "滑鼠左鍵會揮，不會跳斬")
	_check(not _gm.hud.aim_stick.is_pressed and not _gm.hud.move_stick.is_pressed, "滑鼠左鍵不會抓到螢幕上的搖桿")
	_mouse_left(false, 0)
	await _wait(1.0)
	_reset()
	_mouse_left(true, InputEvent.DEVICE_ID_EMULATION)
	await _frames(3)
	_check(not _me.melee.is_attacking(), "手指模擬出來的左鍵不算普攻")
	_mouse_left(false, InputEvent.DEVICE_ID_EMULATION)
	_reset()
	_key(KEY_J, true)
	await _frames(3)
	_check(_me.melee.is_attacking(), "J 會揮")
	_key(KEY_J, false)
	await _wait(1.0)
	# 兩顆鈕的大小與間距：普攻鈕比跳斬小，離跳斬外圈、道具鈕至少 12，整顆在畫面裡。
	var aim := _gm.hud.aim_stick
	var item := _gm.hud.item_button
	var jump_gap := center.distance_to(aim.global_position + aim.size * 0.5) - aim.base_radius - button.radius
	var item_gap := center.distance_to(item.global_position + item.size * 0.5) - item.radius - button.radius
	var screen := get_viewport().get_visible_rect().size
	_check(button.radius < aim.knob_radius, "普攻鈕比跳斬鈕小（%.0f < %.0f）" % [button.radius, aim.knob_radius])
	# --headless 的視窗接近正方形，不是手機的比例，那時道具鈕的間距不算數。
	var phone_shape := screen.x / screen.y > 1.7
	_check(jump_gap >= 12.0 and (item_gap >= 12.0 or not phone_shape), "離跳斬外圈 %.0f、離道具鈕 %.0f" % [jump_gap, item_gap])
	_check(Rect2(Vector2.ZERO, screen).encloses(button.get_global_rect()), "普攻鈕整顆在畫面裡")


func _test_ai() -> void:
	_reset()
	var ai := _controller_of(_foe)
	_foe.slash.cooldown_left = _foe.stats.slash_charge_time * 2.0
	_other.global_position = FAR
	var swung := [false]
	var note := func(who: SlimeCharacter, _step: int) -> void: swung[0] = swung[0] or who == _foe
	GameEvents.melee_swung.connect(note)
	ai.process_mode = Node.PROCESS_MODE_INHERIT
	await _until(func() -> bool: return swung[0], 2.0)
	_check(swung[0], "電腦：跳斬還沒好、對手貼著就揮劍")
	ai.process_mode = Node.PROCESS_MODE_DISABLED
	GameEvents.melee_swung.disconnect(note)


## 人形外觀：動作跟著狀態走、播放速度對得上、不會被壓扁拉長、倒地播完才退場。
func _test_visual() -> void:
	_reset()
	await _wait(0.4)
	var visual := _me.visual
	_check(visual.current_clip() == &"idle", "站著是 idle（%s）" % visual.current_clip())
	_key(KEY_D, true)
	await _wait(0.3)
	_check(visual.current_clip() == &"run" and absf(visual.clip_speed() - _me.velocity.length() / GladiatorVisual.RUN_CLIP_SPEED) < 0.05, "跑步的播放速度跟著跑速（%.2f 倍）" % visual.clip_speed())
	_key(KEY_D, false)
	_reset()
	await _wait(0.4)
	var clips: Array[StringName] = []
	var tallest := 0.0
	var stretched := false
	_me.slash.release_toward(Vector3(-4.0, 0.0, 0.0))
	await _frames(2)
	while _me.state != SlimeCharacter.State.FREE:
		await get_tree().process_frame
		if clips.is_empty() or clips[-1] != visual.current_clip():
			clips.append(visual.current_clip())
		var size := visual.model_transform().basis.get_scale()
		stretched = stretched or absf(size.x - size.y) > 0.01 or absf(size.y - 1.0) > 0.01
		tallest = maxf(tallest, _me.visual_height)
	_check(clips == [&"leap_start", &"leap_air", &"leap_slam"], "跳斬依序是起跳、滯空、下砸（%s）" % [clips])
	_check(not stretched and tallest > 1.0, "整段跳斬身體沒有壓扁拉長（跳到 %.1f 公尺）" % tallest)
	_reset()
	_foe.receive_hit(_me, 10, Vector3.RIGHT)
	await _wait(0.15)
	_check(_foe.visual.current_clip() == &"hit", "被打飛播 hit")
	_reset()
	_foe.receive_hit(_me, 100, Vector3.RIGHT)
	await _wait(0.3)
	_check(_foe.visual.current_clip() == &"death" and _foe.visual.is_corpse_shown(), "死掉先倒地，不是馬上消失")
	_check(_foe.facing.dot(Vector3.LEFT) > 0.99, "面向打他的人往後倒")
	await _wait(0.85)
	_check(_foe.visual.is_corpse_shown(), "倒地動作播完之前都還在")
	await _wait(0.6)
	_check(_foe.visual.is_corpse_shown(), "一直躺到復活前")
	_foe.respawn(Vector3(1.5, 0.0, 0.0))
	await _frames(3)
	_check(_foe.visual.current_clip() == &"idle" and _foe.visual.model_transform().origin.distance_to(_foe.global_position) < 0.2, "復活站回來")
	var colors := {}
	for color in TeamPalette.COLORS:
		colors[color] = TeamPalette.avatar(color)
	_check(colors.size() == 10 and not colors.values().has(null), "十個隊伍色都有自己的頭像")


# ---------- 截圖 ----------

func _take_shots() -> void:
	var screen := get_viewport().get_visible_rect().size
	var tag := "16x9" if screen.x / screen.y < 1.9 else "19.5x9"
	await _open_match(4, 6)
	_gm.hud._show_notice("", Color.WHITE, 0.0)
	_reset()
	_foe.global_position = Vector3(3.0, 0.0, 0.0)
	await _wait(0.5)
	await _shot("%s_站著" % tag)
	_key(KEY_D, true)
	await _wait(0.35)
	await _shot("%s_跑" % tag)
	_key(KEY_D, false)
	await _wait(0.3)
	for i in 3:
		_foe.global_position = Vector3(1.6, 0.0, 0.0) + _me.global_position
		_me.melee.request_attack()
		await _until(func() -> bool: return _me.melee.swing_time() >= MeleeAttack.HIT_TIMES[i] - 0.01, 1.0)
		await _shot("%s_普攻%d" % [tag, i + 1])
		await _until(func() -> bool: return not _me.melee.is_attacking(), 1.0)
	_reset()
	_foe.global_position = Vector3(4.0, 0.0, 0.5)
	await _wait(0.3)
	_me.slash.release_toward(Vector3(4.0, 0.0, 0.5))
	await _until(func() -> bool: return _me.slash.cast_progress() > 0.2, 1.0)
	await _shot("%s_跳斬1蓄勢" % tag)
	await _until(func() -> bool: return _me.state == SlimeCharacter.State.AIRBORNE and _me.slash.air_progress() > 0.45, 1.0)
	await _shot("%s_跳斬2空中" % tag)
	await _until(func() -> bool: return _me.state == SlimeCharacter.State.RECOVERY, 1.0)
	await _frames(2)
	await _shot("%s_跳斬3落地" % tag)
	await _until(func() -> bool: return _foe.state == SlimeCharacter.State.KNOCKBACK and _foe.knockback.progress() > 0.3, 1.0)
	await _shot("%s_受擊" % tag)
	_reset()
	await _wait(0.4)
	_foe.receive_hit(_me, 100, Vector3.RIGHT)
	await _wait(0.45)
	await _shot("%s_倒地1" % tag)
	await _wait(0.75)
	await _shot("%s_倒地2" % tag)
	await _open_match(10, 12)
	await _wait(0.6)
	for i in _gm.characters.size():
		var angle := TAU * i / 10.0
		_gm.characters[i].global_position = Vector3(sin(angle) * 4.2, 0.0, cos(angle) * 2.9)
		_gm.characters[i].facing = Vector3(sin(angle), 0.0, cos(angle))
	await _wait(0.4)
	await _shot("%s_十人排開" % tag)
	for character in _gm.characters:
		var ai := _controller_of(character)
		if ai != null:
			ai.process_mode = Node.PROCESS_MODE_INHERIT
	await _wait(3.0)
	await _shot("%s_十人混戰" % tag)
	print("[meleetest] 截圖完成，%d 人混戰時每秒 %d 格" % [_gm.characters.size(), Engine.get_frames_per_second()])


func _shot(shot_name: String) -> void:
	await DrawnFrame.wait(get_tree())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	var error := get_viewport().get_texture().get_image().save_png("%s%s.png" % [SHOT_DIR, shot_name])
	if error != OK:
		push_error("[meleetest] 截圖存不了 %s：%s" % [shot_name, error_string(error)])


# ---------- 共用 ----------

## 開一場，關掉電腦的腦袋與縮圈，只留規則。
func _open_match(fighters: int, kills: int) -> void:
	MatchRules.next = MatchRules.create(fighters, kills)
	get_tree().change_scene_to_file(MATCH_SCENE_PATH)
	await _wait(0.1)
	await _until(func() -> bool: return get_tree().current_scene is GameManager, 10.0)
	_gm = get_tree().current_scene as GameManager
	_me = _gm.player
	_foe = _gm.characters[1]
	_other = _gm.characters[2]
	for character in _gm.characters:
		var ai := _controller_of(character)
		if ai != null:
			ai.process_mode = Node.PROCESS_MODE_DISABLED
	_gm.safe_zone.lethal = false
	for system: Node in [_gm.finisher_director, _gm.book_spawner, _gm.item_spawner, _gm.respawn_manager]:
		system.process_mode = Node.PROCESS_MODE_DISABLED
	for crate in _gm.arena.get_crates():
		crate.process_mode = Node.PROCESS_MODE_DISABLED
		crate.global_position.y = -50.0


## 自己站中間、對手站右邊 1.5 公尺，其他人站遠。大家滿血、沒有狀態。
func _reset() -> void:
	for i in _gm.characters.size():
		var character := _gm.characters[i]
		character.respawn(Vector3(-4.0 + i, 0.0, -5.0))
		character.invuln_left = 0.0
		character.items.shield_left = 0.0
		character.hit_stop.time_left = 0.0
		character.facing = Vector3.BACK
	_me.global_position = Vector3.ZERO
	_foe.global_position = Vector3(1.5, 0.0, 0.0)


func _controller_of(character: SlimeCharacter) -> AIController:
	for child in character.get_children():
		if child is AIController:
			return child
	return null


func _touch(index: int, point: Vector2, is_down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = is_down
	get_viewport().push_input(event, true)


## 左鍵按在畫面右半邊（跳斬搖桿的浮動範圍）；引擎會照設定另外模擬一個觸控。
func _mouse_left(is_down: bool, device: int) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = is_down
	event.device = device
	event.position = get_viewport().get_visible_rect().size * Vector2(0.6, 0.5)
	Input.parse_input_event(event)


func _key(keycode: Key, is_down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = is_down
	Input.parse_input_event(event)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passes += 1
		print("[meleetest] PASS: %s" % label)
	else:
		_failures.append(label)
		print("[meleetest] FAIL: %s" % label)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(condition: Callable, timeout: float) -> void:
	var deadline := FrameClock.usec() + int(timeout * 1000000.0)
	while not condition.call() and FrameClock.usec() < deadline:
		await get_tree().process_frame
