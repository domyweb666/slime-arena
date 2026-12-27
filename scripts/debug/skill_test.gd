extends Node
## 玩家招式的測試（正常遊玩不會載入）：打得到誰、盾擋不擋得住、冷卻、打斷與倒地收乾淨、按鈕；另外驗滑鼠左右鍵瞄準跳斬、大劍客的動作順序與外觀。
## 測試：godot --headless --path . --fixed-fps 60 res://scenes/debug/SkillTest.tscn -- --autotest-skill
## 截圖：godot --path . --resolution 1688x780 res://scenes/debug/SkillTest.tscn -- --autotest-skill --shots（存到 .autotest/skill/）
## 參數用 --autotest 開頭，成就才會寫到測試用的存檔。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FrameClock := preload("res://scripts/debug/frame_clock.gd")
const FLAG := "--autotest-skill"
const SHOTS_FLAG := "--shots"
const MATCH_SCENE_PATH := "res://scenes/main/Main.tscn"
const SHOT_DIR := "res://.autotest/skill/"
const FREE := SlimeCharacter.State.FREE
const CASTING := SlimeCharacter.State.PLAYER_SKILL

var _passes := 0
var _failures: Array[String] = []
var _gm: GameManager
var _me: SlimeCharacter
var _foe: SlimeCharacter
var _other: SlimeCharacter


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("招式測試要加 %s，不然會寫到真的存檔" % FLAG)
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
		push_error("招式測試要加 --fixed-fps 60，照真實時間跑結果會跟著機器忙不忙變")
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	await _open_match()
	await _test_without_skill()
	await _test_whirl()
	await _test_spear()
	await _test_shield()
	await _test_cooldown()
	await _test_interrupts()
	await _test_mixing()
	await _test_button()
	await _test_auto()
	await _test_mouse()
	await _test_visual()
	await _test_pause_and_end()
	print("[skilltest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures.size()])
	get_tree().quit(1 if not _failures.is_empty() else 0)


func _test_without_skill() -> void:
	_reset("")
	await _frames(3)
	_check(_me.skill == null and not _gm.hud.skill_button.is_visible_in_tree(), "沒裝招式：沒有招式鈕")
	_key(KEY_E, true)
	await _frames(3)
	_key(KEY_E, false)
	_check(_me.state == FREE, "沒裝招式：按 E 沒反應")
	for entry in PlayerSkill.SKILLS:
		_check(entry["name"] != "" and entry["desc"] != "" and entry["cooldown"] >= 5.0 and entry["cooldown"] <= 10.0 and entry["damage"] >= 25 and entry["damage"] <= 50, "%s：名字、說明、冷卻、傷害都在範圍裡" % entry["name"])


func _test_whirl() -> void:
	_reset("whirl")
	_foe.global_position = Vector3(2.0, 0.0, 0.0)
	_other.global_position = Vector3(-1.8, 0.0, -0.6)
	var third := _gm.characters[3]
	third.global_position = Vector3(0.0, 0.0, 4.0)
	_check(_me.skill.request() and _me.state == CASTING, "旋風斬：放得出來")
	await _until_free()
	_check(_lost(_foe) == 50 and _lost(_other) == 50, "旋風斬：左右兩邊的人都打到，各 50（%d、%d）" % [_lost(_foe), _lost(_other)])
	_check(_lost(third) == 0, "旋風斬：4 公尺外的人打不到")
	# 傷害 50 會把半血的人打得更遠，撞到牆會彈回來：看途中最遠飛到哪。
	var far := [0.0, 0.0]
	await _until(func() -> bool:
		far[0] = maxf(far[0], _foe.global_position.x)
		far[1] = minf(far[1], _other.global_position.x)
		return false, 0.8)
	_check(far[0] > 4.5 and far[1] < -4.5, "旋風斬：往外打飛（%.1f、%.1f）" % far)
	_check(_me.can_act(), "旋風斬：放完就能動")
	_reset("whirl")
	_foe.invuln_left = 5.0
	_other.global_position = Vector3(-1.5, 0.0, 0.0)
	_other.visual_height = 2.5
	_me.skill.request()
	await _wait(0.3)
	_check(_lost(_foe) == 0 and _lost(_other) == 0, "旋風斬：無敵的、跳得高的人打不到")
	_reset("whirl")
	_foe.health.hp = 20
	var kills := _me.kills
	_me.skill.request()
	await _until(func() -> bool: return not _foe.is_alive(), 4.0)
	_check(not _foe.is_alive() and _me.kills == kills + 1, "旋風斬：打倒人算我的")
	await _until_free()
	_check(_me.can_act(), "旋風斬：打倒人之後能動")


func _test_spear() -> void:
	_reset("spear")
	_foe.global_position = Vector3(3.0, 0.0, 0.0)
	_other.global_position = Vector3(5.0, 0.0, 0.0)
	# 被打飛的人撞到後面的人也會扣血，這裡只看矛，先關掉。
	Cfg.data.exp_crash = false
	_me.facing = Vector3.BACK
	_me.skill.request()
	await _until(func() -> bool: return _lost(_foe) > 0, 4.0)
	await _wait(0.5)
	_check(_lost(_foe) == 50 and _lost(_other) == 0, "擲矛：沒瞄準就丟最近的人，只打第一個（%d、%d）" % [_lost(_foe), _lost(_other)])
	Cfg.data.exp_crash = true
	_check(_me.can_act() and _shots_in_air() == 0, "擲矛：丟完能動，矛收掉了")
	_reset("spear")
	_foe.global_position = Vector3(4.0, 0.0, 0.0)
	_other.global_position = Vector3(0.0, 0.0, 7.0)
	_me.slash.begin_aim()
	_me.slash.update_aim(Vector3(0.0, 0.0, 4.0))
	_me.skill.request()
	await _wait(1.0)
	_check(_lost(_foe) == 0 and _lost(_other) == 50, "擲矛：正在瞄準就照瞄準的方向丟")
	_reset("spear")
	_foe.global_position = Vector3(6.0, 0.0, 0.0)
	_foe.visual_height = 2.5
	_foe.process_mode = Node.PROCESS_MODE_DISABLED
	_me.skill.request()
	await _wait(0.8)
	_check(_lost(_foe) == 0, "擲矛：跳得高的人從上面過去")
	_foe.process_mode = Node.PROCESS_MODE_INHERIT
	# 橫著跑的人：會往他跑的方向多看一點。
	_reset("spear")
	_foe.global_position = Vector3(6.0, 0.0, -3.0)
	_foe.move_input = Vector2(0.0, 1.0)
	await _wait(0.25)
	_me.skill.request()
	await _wait(0.8)
	_check(_lost(_foe) == 50, "擲矛：橫著跑的人也丟得中")
	_reset("spear")
	for character in _gm.characters:
		if character != _me:
			character.invuln_left = 5.0
	_me.facing = Vector3.RIGHT
	_me.skill.request()
	await _until(func() -> bool: return _shots_in_air() == 1, 4.0)
	_check(_shots_in_air() == 1 and _me.facing.dot(Vector3.RIGHT) > 0.99, "擲矛：沒人可打就往面向丟")
	await _wait(1.6)
	_check(_shots_in_air() == 0 and _lost(_foe) == 0, "擲矛：沒打到人，矛插地後自己消失")
	# 丟出去之後自己被打飛，矛照樣飛。
	_reset("spear")
	_foe.global_position = Vector3(8.0, 0.0, 0.0)
	_me.skill.request()
	await _until(func() -> bool: return _shots_in_air() == 1, 4.0)
	_me.receive_hit(_other, 10, Vector3.LEFT)
	await _until(func() -> bool: return _lost(_foe) > 0, 4.0)
	_check(_lost(_foe) == 50, "擲矛：離手之後自己被打飛，矛照樣打到人")


func _test_shield() -> void:
	_reset("shield")
	_me.skill.request()
	await _frames(2)
	_check(_me.skill.is_guarding() and _me.facing.dot(Vector3.RIGHT) > 0.99, "盾擋：一按就舉盾，面向最近的人")
	await _until_free()
	# 正面跳斬：砸在前面、剛好砸在頭上、稍微砸過頭都擋。
	for past: float in [-1.2, 0.0, 0.5]:
		_reset("shield")
		_foe.global_position = Vector3(5.0, 0.0, 0.0)
		_foe.slash.release_toward(Vector3(-5.0 - past, 0.0, 0.0))
		await _until(func() -> bool: return _foe.state == SlimeCharacter.State.AIRBORNE and _foe.slash.air_time_left() < 0.25, 2.0)
		_me.skill.request()
		await _wait(0.45)
		_check(_lost(_me) == 0 and _me.skill.blocked == 1, "盾擋：前面跳過來的跳斬擋得下（落點過頭 %.1f）" % past)
		await _until(func() -> bool: return _foe.stun_left() > 0.0, 1.5)
		_check(_foe.stun_left() > 0.5, "盾擋：砸過來的人彈開之後暈一下（%.2f 秒）" % _foe.stun_left())
		await _wait(1.5)
	# 背後擋不住，人會被打飛。
	_reset("shield")
	_other.global_position = Vector3(-5.0, 0.0, 0.0)
	_me.skill.request()
	await _frames(2)
	DamageSystem.circle_attack(_other, Vector3(-1.2, 0.0, 0.0), 1.8, 50)
	_check(_lost(_me) == 50 and _me.state == SlimeCharacter.State.KNOCKBACK and not _me.skill.is_casting(), "盾擋：背後的跳斬擋不住，人被打飛、盾收掉")
	# 舉完往前撞。
	_reset("shield")
	_foe.global_position = Vector3(1.8, 0.0, 0.0)
	_other.global_position = Vector3(-2.0, 0.0, 0.0)
	_me.skill.request()
	await _until(func() -> bool: return _me.skill.phase == PlayerSkill.Phase.REST, 2.0)
	_check(_lost(_foe) == 40 and _foe.state == SlimeCharacter.State.KNOCKBACK, "盾擋：最後把前面的人撞開")
	_check(_lost(_other) == 0, "盾擋：後面的人撞不到")
	_check(not _me.blocks_from(Vector3(2.0, 0.0, 0.0), _foe), "盾擋：撞出去之後就不擋了")
	await _until_free()


func _test_cooldown() -> void:
	for entry in PlayerSkill.SKILLS:
		_reset(entry["id"])
		_me.skill.request()
		await _until_free()
		_check(not _me.skill.request() and _me.state == FREE, "%s：冷卻中放不出來" % entry["name"])
		_check(_me.skill.cooldown_left > float(entry["cooldown"]) - 2.0, "%s：冷卻從出招那刻算（剩 %.1f）" % [entry["name"], _me.skill.cooldown_left])
		_me.skill.cooldown_left = 0.15
		_check(not _me.skill.request(), "%s：差一點點，先記住" % entry["name"])
		await _wait(0.25)
		_check(_me.skill.is_casting(), "%s：冷卻一好自動放出來" % entry["name"])
		await _until_free()


func _test_interrupts() -> void:
	for entry in PlayerSkill.SKILLS:
		var id: String = entry["id"]
		var cases: Dictionary[String, Callable] = {
			"被打飛": func() -> void: _me.receive_hit(_other, 10, Vector3.LEFT),
			"被暈": func() -> void: _me.apply_stun(0.4),
			"被推開": func() -> void: _me.push_away(Vector3.LEFT, 2.0),
			"倒地": func() -> void: _me.receive_hit(_other, 999, Vector3.LEFT),
			"重新站位": func() -> void: _me.stand_at(Vector3.ZERO, Vector3.RIGHT),
		}
		for label in cases:
			_reset(id)
			_foe.global_position = Vector3(1.8, 0.0, 0.0)
			_me.skill.request()
			await _wait(0.1)
			_check(_me.skill.is_casting(), "%s：%s之前正在放" % [id, label])
			cases[label].call()
			_check(not _me.skill.is_casting() and _me.state != CASTING, "%s：%s就收掉" % [id, label])
			await _wait(1.0)
			_check(_lost(_foe) == 0 and _shots_in_air() == 0, "%s：%s之後那一下不算" % [id, label])
			_check(_sword().visible and (_me.visual._skill_prop == null or not _me.visual._skill_prop.visible), "%s：%s之後大劍還在、手上的東西收掉" % [id, label])
			if label != "倒地":
				_check(_me.can_act(), "%s：%s之後能動" % [id, label])


## 跟跳斬、道具混著按。
func _test_mixing() -> void:
	for entry in PlayerSkill.SKILLS:
		var id: String = entry["id"]
		_reset(id)
		_check(_me.skill.request(), "%s：放得出來" % id)
		await _wait(0.06)
		_check(not _me.slash.release_toward(Vector3(3.0, 0.0, 0.0)) and _me.state == CASTING, "%s：放招中不能起跳" % id)
		_me.items.held = PowerItem.Type.GROW
		_check(_me.items.use() and _me.state == CASTING, "%s：放招中用道具不影響" % id)
		await _until_free()
		await _wait(0.4)
		_check(_me.can_act() or _me.slash.is_casting(), "%s：混著按之後沒有卡住" % id)
		_reset(id)
		_me.slash.release_toward(Vector3(-3.0, 0.0, 0.0))
		await _wait(0.1)
		_check(not _me.skill.request() and not _me.skill.is_casting(), "%s：跳斬途中放不出來" % id)
		await _until(func() -> bool: return _me.skill.is_casting(), 1.5)
		_check(_me.skill.is_casting() and is_zero_approx(_me.visual_height), "%s：跳斬落地後接著放" % id)
		await _until_free()
	_reset("whirl")
	_me.invuln_left = 1.0
	_check(not _me.skill.request(), "復活無敵中放不出來")
	PlayerSkill.equip(_me, "whirl")
	_me.invuln_left = 0.0
	_me.skill.request()
	await _wait(0.1)
	PlayerSkill.equip(_me, "shield")
	_check(_me.skill.id == "shield" and _me.can_act() and _me.find_children("*", "PlayerSkill", false, false).size() == 1, "放招中換一招：只剩新的那招，不會卡住")


func _test_button() -> void:
	var hud := _gm.hud
	var button := hud.skill_button
	for entry in PlayerSkill.SKILLS:
		_reset(entry["id"])
		await _frames(2)
		_check(button.is_visible_in_tree() and button.skill_id == entry["id"], "%s：招式鈕出現" % entry["name"])
		var center := button.global_position + button.size * 0.5
		_touch(4, center, true)
		await _frames(3)
		_check(_me.skill.is_casting() and not hud.aim_stick.is_pressed, "%s：點招式鈕放招，不會碰到跳斬" % entry["name"])
		_check(button.cooldown_ratio > 0.9 and button.cooldown_seconds > float(entry["cooldown"]) - 1.5, "%s：按鈕顯示冷卻" % entry["name"])
		_me.skill.cooldown_left = 0.0
		await _until_free()
		await _wait(0.3)
		_check(not _me.skill.is_casting(), "%s：按著不放只放一次" % entry["name"])
		_touch(4, center, false)
		_reset(entry["id"])
		_key(KEY_E, true)
		await _frames(3)
		_key(KEY_E, false)
		_check(_me.skill.is_casting(), "%s：E 也會放" % entry["name"])
		await _until_free()
	var at := button.global_position + button.size * 0.5
	var gaps := {
		"跳斬外圈": _gap(at, hud.aim_stick, hud.aim_stick.base_radius),
		"道具鈕": _gap(at, hud.item_button, hud.item_button.radius),
	}
	# --headless 的視窗接近正方形，不是手機的比例，那時道具鈕的間距不算數。
	var screen := get_viewport().get_visible_rect().size
	if screen.x / screen.y <= 1.7:
		gaps.erase("道具鈕")
	_check(gaps.values().min() >= 12.0, "招式鈕離其他鈕至少 12（%s）" % [gaps])
	_check(button.radius < hud.aim_stick.knob_radius, "招式鈕比跳斬鈕小（%.0f < %.0f）" % [button.radius, hud.aim_stick.knob_radius])
	_check(Rect2(Vector2.ZERO, screen).encloses(button.get_global_rect()), "招式鈕整顆在畫面裡")
	_reset("")
	await _frames(2)
	_check(not button.is_visible_in_tree(), "拿掉招式：按鈕收起來")


func _gap(at: Vector2, other: Control, radius: float) -> float:
	return at.distance_to(other.global_position + other.size * 0.5) - radius - _gm.hud.skill_button.radius


func _test_auto() -> void:
	_reset("whirl")
	_foe.global_position = Vector3(5.0, 0.0, 0.0)
	_check(not _me.skill.should_auto_use(), "代打：旋風斬身邊沒人不放")
	_foe.global_position = Vector3(1.5, 0.0, 0.0)
	_other.global_position = Vector3(-1.5, 0.0, 0.0)
	_check(_me.skill.should_auto_use(), "代打：被兩個人圍就放旋風斬")
	_reset("spear")
	_foe.global_position = Vector3(6.0, 0.0, 0.0)
	_check(not _me.skill.should_auto_use(), "代打：跳斬還有就先不丟矛")
	_foe.health.hp = 30
	_check(_me.skill.should_auto_use(), "代打：殘血的丟矛收掉")
	_reset("shield")
	_check(not _me.skill.should_auto_use(), "代打：沒人打我不舉盾")
	_foe.global_position = Vector3(5.0, 0.0, 0.0)
	_foe.slash.release_toward(Vector3(-5.0, 0.0, 0.0))
	await _until(func() -> bool: return _me.skill.should_auto_use(), 1.5)
	_check(_foe.state == SlimeCharacter.State.AIRBORNE and _me.skill.should_auto_use(), "代打：有人跳過來砸我就舉盾")
	# 真的讓電腦拿著招式打。
	_reset("")
	PlayerSkill.equip(_foe, "whirl")
	_foe.global_position = Vector3(1.5, 0.0, 0.0)
	_other.global_position = Vector3(2.6, 0.0, 0.8)
	var ai := _controller_of(_foe)
	var seen := [false]
	var note := func(who: SlimeCharacter) -> void: seen[0] = seen[0] or who == _foe
	GameEvents.skill_started.connect(note)
	ai.process_mode = Node.PROCESS_MODE_INHERIT
	await _until(func() -> bool: return seen[0], 4.0)
	GameEvents.skill_started.disconnect(note)
	ai.process_mode = Node.PROCESS_MODE_DISABLED
	_check(seen[0], "代打：電腦裝了招式真的會放")
	PlayerSkill.equip(_foe, "")


## 滑鼠左鍵、右鍵都是按住瞄準、放開跳；點在畫面按鈕上不算；手指模擬出來的左鍵不算；暫停會取消瞄準。
func _test_mouse() -> void:
	var screen := get_viewport().get_visible_rect().size
	for button: MouseButton in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		_reset("")
		_foe.global_position = Vector3(0.0, 0.0, -7.0)
		_mouse(button, true, screen * Vector2(0.6, 0.5))
		await _frames(3)
		var label := "左鍵" if button == MOUSE_BUTTON_LEFT else "右鍵"
		_check(_me.slash.is_aiming and _me.state == FREE and not _gm.hud.aim_stick.is_pressed and not _gm.hud.move_stick.is_pressed, "滑鼠%s按住：瞄準，不會抓到螢幕上的搖桿" % label)
		_mouse(button, false, screen * Vector2(0.6, 0.5))
		await _frames(2)
		_check(_me.slash.is_casting(), "滑鼠%s放開：跳出去" % label)
		await _wait(1.2)
	_reset("")
	_mouse(MOUSE_BUTTON_LEFT, true, screen * Vector2(0.6, 0.5), InputEvent.DEVICE_ID_EMULATION)
	await _frames(3)
	_check(not _me.slash.is_aiming, "手指模擬出來的左鍵不算瞄準")
	_mouse(MOUSE_BUTTON_LEFT, false, screen * Vector2(0.6, 0.5), InputEvent.DEVICE_ID_EMULATION)
	var pause := _gm.hud.pause_button.get_global_rect().get_center()
	_mouse(MOUSE_BUTTON_LEFT, true, pause)
	await _frames(3)
	_check(not _me.slash.is_aiming, "左鍵點暫停鈕：不會變成瞄準")
	_mouse(MOUSE_BUTTON_LEFT, false, pause)
	await _frames(3)
	_check(get_tree().paused and _me.state == FREE, "左鍵點暫停鈕：真的暫停，也沒有跳出去")
	_gm.resume_match()
	_mouse(MOUSE_BUTTON_LEFT, true, screen * Vector2(0.6, 0.5))
	await _frames(3)
	_gm.pause_match()
	await _frames(2)
	_gm.resume_match()
	await _frames(3)
	_check(not _me.slash.is_aiming, "瞄到一半暫停：回來不會還在瞄")
	_mouse(MOUSE_BUTTON_LEFT, false, screen * Vector2(0.6, 0.5))
	await _frames(2)
	_check(_me.state == FREE, "瞄到一半暫停：之後放開也不會跳")


## 人形外觀：動作跟著狀態走、播放速度對得上、不會被壓扁拉長、倒地播完才退場。
func _test_visual() -> void:
	_reset("")
	await _wait(0.4)
	var visual := _me.visual
	_check(visual.current_clip() == &"idle", "站著是 idle（%s）" % visual.current_clip())
	_key(KEY_D, true)
	await _wait(0.3)
	_check(visual.current_clip() == &"run" and absf(visual.clip_speed() - _me.velocity.length() / (GladiatorVisual.RUN_CLIP_SPEED * visual._baked_scale)) < 0.05, "跑步的播放速度跟著跑速（%.2f 倍）" % visual.clip_speed())
	_key(KEY_D, false)
	_reset("")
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
	_reset("")
	_foe.receive_hit(_me, 10, Vector3.RIGHT)
	await _wait(0.15)
	_check(_foe.visual.current_clip() == &"hit", "被打飛播 hit")
	_reset("")
	_foe.receive_hit(_me, _foe.health.max_hp, Vector3.RIGHT)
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


func _test_pause_and_end() -> void:
	_reset("shield")
	await _wait(0.3)
	_me.skill.request()
	await _wait(0.2)
	var before := _me.skill.phase_time
	_gm.pause_match()
	await get_tree().create_timer(0.5, true).timeout
	_check(is_equal_approx(_me.skill.phase_time, before) and _me.skill.is_guarding(), "暫停：停在那一刻")
	_gm.resume_match()
	await _until_free()
	_check(_me.can_act(), "繼續之後照常收招")
	# 比賽結束：飛著的矛、正在放的招都收掉。
	_reset("spear")
	_foe.global_position = Vector3(9.0, 0.0, 0.0)
	_me.skill.request()
	await _until(func() -> bool: return _shots_in_air() == 1, 4.0)
	_me.controls_locked = true
	await _frames(3)
	_check(_shots_in_air() == 0 and not _me.skill.is_casting() and _lost(_foe) == 0, "比賽結束：矛消失、招式收掉")
	_me.controls_locked = false
	_reset("whirl")
	_me.skill.request()
	await _wait(0.05)
	_gm.match_manager.match_ended.emit(_me)
	_gm.match_manager.state = MatchManager.State.ENDED
	await _frames(2)
	_check(not _gm.hud.skill_button.visible, "比賽結束：招式鈕收起來")


# ---------- 截圖 ----------

func _take_shots() -> void:
	await _open_match()
	_gm.hud._show_notice("", Color.WHITE, 0.0)
	_reset("")
	await _wait(0.6)
	await _shot("0_沒有招式")
	_reset("whirl")
	_foe.global_position = Vector3(1.9, 0.0, 0.4)
	_other.global_position = Vector3(-1.7, 0.0, -0.8)
	_gm.characters[3].global_position = Vector3(0.3, 0.0, 2.0)
	await _wait(0.6)
	await _shot("1_旋風斬_按鈕")
	_me.skill.request()
	for step: Array in [["準備", PlayerSkill.Phase.WINDUP, 0.08], ["轉一半", PlayerSkill.Phase.ACTIVE, 0.09], ["打中", PlayerSkill.Phase.ACTIVE, 0.2], ["轉完", PlayerSkill.Phase.REST, 0.01]]:
		await _shot_at("1_旋風斬_" + str(step[0]), step[1], step[2])
	_reset("spear")
	_foe.global_position = Vector3(6.5, 0.0, 1.0)
	await _wait(0.6)
	_me.skill.request()
	await _shot_at("2_擲矛_準備", PlayerSkill.Phase.WINDUP, 0.12)
	await _until(func() -> bool: return _shots_in_air() == 1, 4.0)
	await _shot("2_擲矛_離手")
	await _until(func() -> bool: return _shots_in_air() == 0 or _spear_front() > 3.0, 4.0)
	await _shot("2_擲矛_飛")
	await _until(func() -> bool: return _lost(_foe) > 0, 4.0)
	await _shot("2_擲矛_打中")
	_reset("shield")
	_foe.global_position = Vector3(1.9, 0.0, 0.3)
	await _wait(0.6)
	_me.skill.request()
	await _shot_at("3_盾擋_舉盾", PlayerSkill.Phase.WINDUP, 0.2)
	_foe.slash.release_toward(_me.global_position - _foe.global_position)
	await _until(func() -> bool: return _me.skill.blocked > 0, 4.0)
	await _shot("3_盾擋_擋下")
	await _until_free()
	_reset("shield")
	_foe.global_position = Vector3(1.9, 0.0, 0.3)
	await _wait(0.4)
	_me.skill.request()
	await _shot_at("3_盾擋_撞開", PlayerSkill.Phase.ACTIVE, 0.02)
	print("[skilltest] 截圖完成")


func _shot_at(shot_name: String, phase: PlayerSkill.Phase, at: float) -> void:
	await _until(func() -> bool: return _me.skill.phase > phase or (_me.skill.phase == phase and _me.skill.phase_time >= at), 8.0)
	await _shot(shot_name)


func _shot(shot_name: String) -> void:
	# 先停住再拍，不然存檔的時候招式已經放完了。
	get_tree().paused = true
	await DrawnFrame.wait(get_tree())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	var error := get_viewport().get_texture().get_image().save_png("%s%s.png" % [SHOT_DIR, shot_name])
	get_tree().paused = false
	if error != OK:
		push_error("[skilltest] 截圖存不了 %s：%s" % [shot_name, error_string(error)])


# ---------- 共用 ----------

## 開一場，關掉電腦的腦袋與縮圈，只留規則。
func _open_match() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	MatchRules.next = MatchRules.create(4, 99)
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


## 自己站中間、裝上 id 這一招，對手站右邊 1.5 公尺，其他人站遠。大家滿血、沒有狀態。
func _reset(id: String) -> void:
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		(node as SlimeCharacter).controls_locked = false
	for i in _gm.characters.size():
		var character := _gm.characters[i]
		character.respawn(Vector3(-6.0 + 4.0 * i, 0.0, -9.0))
		character.invuln_left = 0.0
		character.items.clear()
		character.hit_stop.time_left = 0.0
		character.facing = Vector3.BACK
	PlayerSkill.equip(_me, id)
	_me.global_position = Vector3.ZERO
	_foe.global_position = Vector3(1.5, 0.0, 0.0)


func _lost(character: SlimeCharacter) -> int:
	return character.health.max_hp - character.health.hp


func _shots_in_air() -> int:
	return get_tree().root.find_children("*", "SpearShot", true, false).filter(func(shot: Node) -> bool: return not shot.is_queued_for_deletion()).size()


func _spear_front() -> float:
	return (get_tree().root.find_children("*", "SpearShot", true, false)[0] as SpearShot).front


func _sword() -> MeshInstance3D:
	return _me.visual.find_child("Sword", true, false) as MeshInstance3D


func _until_free() -> void:
	await _until(func() -> bool: return not _me.skill.is_casting(), 3.0)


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


func _mouse(button: MouseButton, is_down: bool, at: Vector2, device := 0) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = is_down
	event.device = device
	event.position = get_viewport().get_screen_transform() * at
	Input.parse_input_event(event)


func _key(keycode: Key, is_down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	event.pressed = is_down
	Input.parse_input_event(event)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passes += 1
		print("[skilltest] PASS: %s" % label)
	else:
		_failures.append(label)
		print("[skilltest] FAIL: %s" % label)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(condition: Callable, timeout: float) -> void:
	var deadline := FrameClock.usec() + int(timeout * 1000000.0)
	while not condition.call() and FrameClock.usec() < deadline:
		await get_tree().process_frame
