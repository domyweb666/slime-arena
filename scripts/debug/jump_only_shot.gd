extends Node
## 只剩跳斬之後的對戰截圖（開發用，正常遊玩不會載入）：右下角按鈕、陀螺、獵人、鐵牆。存到 .autotest/jumponly/<寬>_<名字>.png。
## 用法：godot --path . --resolution 1688x780 res://scenes/debug/JumpOnlyShot.tscn -- --autotest-jumponlyshot
##       後面加 --shots=buttons,spin 只拍那幾組（名字見 SHOTS）。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const FLAG := "--autotest-jumponlyshot"
const DIR := "res://.autotest/jumponly/"
const SHOTS: Array[String] = ["buttons", "spin", "spear", "wall"]

var _gm: GameManager
var _me: SlimeCharacter
var _elite: SlimeCharacter


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("這個截圖要加 %s，不然會寫到真的存檔" % FLAG)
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
	print("[jumponlyshot] 拍完：%s" % "、".join(wanted))
	get_tree().quit()


## 右下角：沒帶招式、三種招式、冷卻中。
func _take_buttons() -> void:
	await _open("net", 5.0)
	await _save("buttons_none")
	for id: String in ["whirl", "spear", "shield"]:
		PlayerSkill.equip(_me, id)
		await _wait(0.3)
		await _save("buttons_" + id)
	_me.skill.cooldown_left = float(_me.skill.data["cooldown"]) * 0.6
	await _wait(0.1)
	await _save("buttons_cooldown")


func _take_spin() -> void:
	await _open("spin", 4.5)
	var move := _elite.signature
	move.start(_me)
	await _until(func() -> bool: return move.area != null and move.progress() > 0.6, 3.0)
	await _save("spin_1_warn")
	await _until(func() -> bool: return move.is_airborne(), 3.0)
	_me.global_position += Vector3.RIGHT * 2.5
	await _until(func() -> bool: return move.phase == SignatureMove.Phase.ACTIVE and not move.is_airborne(), 3.0)
	await _wait(0.5)
	await _save("spin_2_whirl")
	await _until(func() -> bool: return move.phase == SignatureMove.Phase.REST, 4.0)
	_me.global_position = _elite.global_position + Vector3(2.5, 0.0, -2.0)
	await _wait(0.8)
	await _save("spin_3_dizzy")


func _take_spear() -> void:
	await _open("spear", 6.0)
	var move := _elite.signature
	move.start(_me)
	await _until(func() -> bool: return move.phase == SignatureMove.Phase.WARN and move.progress() > 0.7, 3.0)
	await _save("spear_1_warn")
	await _until(func() -> bool: return move.phase == SignatureMove.Phase.ACTIVE, 3.0)
	await _wait(0.08)
	await _save("spear_2_throw")
	await _until(func() -> bool: return bool(move.call(&"is_unarmed")), 3.0)
	await _until(func() -> bool: return _elite.can_act(), 3.0)
	_me.global_position = _elite.global_position + Vector3(-2.5, 0.0, 2.5)
	await _wait(0.2)
	await _save("spear_3_on_ground")
	_set_ai(_elite, true)
	await _until(func() -> bool: return _elite.flat_distance_to(move.get(&"landed_at")) < 1.0, 4.0)
	await _wait(0.2)
	await _save("spear_4_pick")


func _take_wall() -> void:
	await _open("wall", 5.0)
	var move := _elite.signature
	move.start(_me)
	await _wait(0.4)
	await _save("wall_0_guard")
	_me.slash.release_toward(Vector3.LEFT * 2.8)
	await _until(func() -> bool: return _me.state == SlimeCharacter.State.KNOCKBACK, 3.0)
	await _save("wall_1_block")
	await _wait(0.12)
	await _save("wall_2_fly")
	await _until(func() -> bool: return _me.stun_left() > 0.0, 2.0)
	await _wait(0.25)
	await _save("wall_3_wobble")


## 菁英在左、自己在右 distance 公尺，其他人站遠，電腦都不動。
func _open(elite: String, distance: float) -> void:
	seed(7)
	LeagueProgress.playing = false
	MatchRules.next = MatchRules.create(4, 0, 28.0, 1)
	MatchRules.next.elites.assign([elite])
	get_tree().change_scene_to_file("res://scenes/main/Main.tscn")
	await get_tree().process_frame
	await _until(func() -> bool: return get_tree().current_scene is GameManager and get_tree().current_scene != _gm, 10.0)
	_gm = get_tree().current_scene as GameManager
	_me = _gm.player
	_elite = _gm.characters[1]
	_gm.safe_zone.lethal = false
	for i in _gm.characters.size():
		_set_ai(_gm.characters[i], false)
		_gm.characters[i].global_position = Vector3(4.0 + 4.0 * i, 0.0, 11.0)
	_elite.global_position = Vector3(-distance * 0.5, 0.0, 0.0)
	_elite.facing = Vector3.RIGHT
	_me.global_position = Vector3(distance * 0.5, 0.0, 0.0)
	_me.facing = Vector3.LEFT
	await _until(func() -> bool: return not _me.controls_locked, 8.0)
	_elite.signature.cooldown_left = 0.0
	await _wait(1.2)
	_elite.invuln_left = 0.0
	_me.invuln_left = 0.0


func _set_ai(character: SlimeCharacter, on: bool) -> void:
	for child in character.get_children():
		if child is AIController or (child is PlayerController and not on):
			child.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _save(shot: String) -> void:
	await DrawnFrame.wait(get_tree())
	var picture := get_viewport().get_texture().get_image()
	picture.save_png("%s%d_%s.png" % [DIR, picture.get_width(), shot])


func _wait(seconds: float) -> void:
	await _until(func() -> bool: return false, seconds)


func _until(done: Callable, limit: float) -> void:
	var clock := 0.0
	while clock < limit and not done.call():
		clock += get_process_delta_time()
		await get_tree().process_frame
