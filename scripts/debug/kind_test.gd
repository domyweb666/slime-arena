extends Node
## 盾兵、炸彈兵、頭目瘋牛的行為測試（正常遊玩不會載入）。
## 用法：godot --headless --fixed-fps 60 --path . res://scenes/debug/KindTest.tscn -- --autotest-kind
## 加 --autotest-shots（不要 headless）：每種招式的預告與出手截圖到 .autotest/kinds/。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const Shield := preload("res://scripts/run/kinds/shield_kind.gd")
const Bomber := preload("res://scripts/run/kinds/bomber_kind.gd")
const Fuse := preload("res://scripts/run/kinds/bomber_fuse.gd")
const Bull := preload("res://scripts/run/kinds/bull_kind.gd")
const Charge := preload("res://scripts/run/kinds/bull_charge.gd")
const FLAG := "--autotest-kind"
const SHOTS_FLAG := "--autotest-shots"
const SHOT_DIR := "res://.autotest/kinds/"

var _passes := 0
var _failures := 0
var _shots := false
var _gm: GameManager
var _me: SlimeCharacter
var _foes: Array[SlimeCharacter] = []


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("這個測試要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	_shots = SHOTS_FLAG in OS.get_cmdline_user_args()
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	seed(11)
	await _test_shield()
	await _test_shield_turn()
	await _test_bomber()
	await _test_bomber_slash()
	await _test_bomber_down()
	await _test_bomber_dodge()
	await _test_bull()
	await _test_bull_rush()
	await _test_bull_team()
	await _test_mixed_team()
	await _test_league_bull()
	print("[kindtest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


# ---------- 盾兵 ----------

func _test_shield() -> void:
	await _open([&"shield", &"recruit"])
	var foe := _foes[0]
	var kind := foe.kind as Shield
	var full := foe.health.max_hp
	for angle: float in [0.0, 65.0, 75.0, 180.0]:
		_stand(foe, Vector3.ZERO, Vector3.RIGHT)
		var from := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(angle)) * 1.5
		_check(kind.blocks_from(from, _me) == (angle < 70.0), "盾兵：從 %d 度打過來%s" % [angle, "擋得下" if angle < 70.0 else "擋不住"])

	# 真的從正面跳過去。
	_stand(foe, Vector3(-2, 0, 0), Vector3.RIGHT)
	_stand(_me, Vector3(2.5, 0, 0), Vector3.LEFT)
	await _frames(3)
	var blocks: Array = []
	var on_block := func(defender: SlimeCharacter, attacker: SlimeCharacter) -> void: blocks.append([defender, attacker])
	GameEvents.skill_blocked.connect(on_block)
	await _shot("shield_1_guard")
	_me.slash.release_toward(Vector3(-3.3, 0, 0))
	await _until(func() -> bool: return not blocks.is_empty(), 3.0)
	_check(blocks.size() == 1 and blocks[0] == [foe, _me], "盾兵：正面砸下去有擋住的畫面，只來一次")
	await _frames(5)
	await _shot("shield_2_block")
	_check(foe.health.hp == full and foe.state == SlimeCharacter.State.FREE and _me.state == SlimeCharacter.State.KNOCKBACK, "盾兵：正面砸不扣血、不飛，出手的人被彈開")
	await _until(func() -> bool: return _me.state == SlimeCharacter.State.FREE, 3.0)
	_check(_me.global_position.x > 1.5 and _me.health.hp == _me.health.max_hp, "盾兵：彈開的人往回飛，不扣血（在 %.1f）" % _me.global_position.x)
	GameEvents.skill_blocked.disconnect(on_block)

	# 跳過他頭上，落在背後。
	_stand(foe, Vector3(-2, 0, 0), Vector3.RIGHT)
	_stand(_me, Vector3(1.0, 0, 0), Vector3.LEFT)
	_me.slash.release_toward(Vector3(-4.2, 0, 0))
	await _until(func() -> bool: return _me.state == SlimeCharacter.State.RECOVERY, 3.0)
	await _frames(2)
	_check(foe.health.hp < full, "盾兵：跳到背後砸得到")

	# 被人撞到：正面也受傷。
	_stand(foe, Vector3(0, 0, 0), Vector3.LEFT)
	_stand(_foes[1], Vector3(-2.5, 0, 0), Vector3.RIGHT)
	_stand(_me, Vector3(-6, 0, 0), Vector3.RIGHT)
	await _frames(1)
	_foes[1].receive_hit(_me, 10, Vector3.RIGHT)
	await _seconds(1.0)
	_check(foe.health.hp < full, "盾兵：被飛過來的人撞到照樣受傷")

	# 他自己跳斬：盾放下，落地喘一下。
	_stand(foe, Vector3(-3, 0, 0), Vector3.RIGHT)
	_stand(_me, Vector3(1, 0, 0), Vector3.LEFT)
	_stand(_foes[1], Vector3(0, 0, 7), Vector3.LEFT)
	await _frames(2)
	foe.slash.release_toward(Vector3(3.0, 0, 0))
	await _frames(4)
	await _shot("shield_3_jump")
	_check(foe.slash.is_casting() and not foe.blocks_from(_me.global_position, _me), "盾兵：自己跳的時候盾放下")
	await _until(func() -> bool: return foe.state == SlimeCharacter.State.RECOVERY, 3.0)
	await _frames(12)
	await _shot("shield_4_tired")
	var clock := 0.0
	while foe.state == SlimeCharacter.State.RECOVERY:
		clock += get_process_delta_time()
		await get_tree().process_frame
	_check(clock > 0.4 and foe.blocks_from(foe.global_position + foe.facing, _me), "盾兵：落地喘一下才舉回盾")


func _test_shield_turn() -> void:
	await _open([&"shield"])
	var foe := _foes[0]
	_stand(_me, Vector3(3, 0, 0), Vector3.LEFT)
	_stand(foe, Vector3.ZERO, Vector3.LEFT)
	await _frames(1)
	var before := foe.facing
	await _seconds(1.0)
	var turned := rad_to_deg(before.angle_to(foe.facing))
	_check(absf(turned - 100.0) < 5.0, "盾兵：一秒轉 100 度（量到 %.0f）" % turned)
	# 往旁邊走，盾還是對著人。
	await _seconds(1.0)
	foe.move_input = Vector2(0, 1)
	await _seconds(0.4)
	foe.move_input = Vector2.ZERO
	var toward := (_me.global_position - foe.global_position).normalized()
	_check(foe.velocity.length() > 1.0 and rad_to_deg(foe.facing.angle_to(toward)) < 25.0, "盾兵：往旁邊走，盾還是對著人")


# ---------- 炸彈兵 ----------

func _test_bomber() -> void:
	await _open([&"bomber", &"recruit"])
	var foe := _foes[0]
	var kind := foe.kind as Bomber
	# 這一段單看追人、點火：先關掉他的跳斬（會跳斬的樣子在 _test_bomber_slash）。
	kind.slashes = false
	var slashes: Array[int] = [0]
	var on_slash := func(who: SlimeCharacter, _at: Vector3) -> void: slashes[0] += int(who == foe)
	GameEvents.slash_started.connect(on_slash)
	_check(kind.barrel_mesh() != null, "炸彈兵：身上有桶子")
	_stand(foe, Vector3(-5, 0, 0), Vector3.RIGHT)
	_stand(_me, Vector3(2, 0, 0), Vector3.LEFT)
	_stand(_foes[1], Vector3(7, 0, 0), Vector3.LEFT)
	_ai(foe, true)
	await _seconds(0.3)
	await _shot("bomber_1_chase")
	await _until(func() -> bool: return kind.fuse != null, 4.0)
	_check(foe.flat_distance_to(_me.global_position) <= 2.0, "炸彈兵：追到 2 公尺內才點火")
	var fuse := kind.fuse
	var stood := foe.global_position
	var clock := 0.0
	var shot := false
	while is_instance_valid(kind.fuse) and not kind.fuse.is_queued_for_deletion():
		clock += get_process_delta_time()
		if clock > 0.5 and not shot:
			shot = true
			_check(foe.flat_distance_to(stood) < 0.9, "炸彈兵：點火後停下來")
			await _shot("bomber_2_fuse")
		await get_tree().process_frame
	_check(absf(clock - 0.8) < 0.06, "炸彈兵：引信 0.8 秒（量到 %.2f）" % clock)
	await _frames(3)
	await _shot("bomber_3_blast")
	_check(_me.health.hp == _me.health.max_hp - 45 and not foe.is_alive() and _foes[1].health.hp == _foes[1].health.max_hp, "炸彈兵：旁邊的人扣 45，自己倒下，遠的沒事")
	_check(slashes[0] == 0, "炸彈兵：關掉跳斬時從頭到尾沒有跳")
	await _seconds(1.5)
	_check(_me.health.hp == _me.health.max_hp - 45, "炸彈兵：只炸一次")
	GameEvents.slash_started.disconnect(on_slash)


## 2026-12-30 多米：每個角色都要有原本的跳斬。炸彈兵跳得到就先跳一下（5 折），落地接著追上去點火。
func _test_bomber_slash() -> void:
	await _open([&"bomber", &"recruit"])
	var foe := _foes[0]
	var kind := foe.kind as Bomber
	_check(kind.slashes and foe.stats.slash_damage == roundi(Cfg.data.slash_damage * Bomber.SLASH_SCALE), "炸彈兵：會跳斬，只有平常的 5 折（%d）" % foe.stats.slash_damage)
	var events: Array[String] = []
	var on_slash := func(who: SlimeCharacter, _at: Vector3) -> void:
		if who == foe:
			events.append("slash" if kind.fuse == null else "slash_lit")
	GameEvents.slash_started.connect(on_slash)
	_stand(foe, Vector3(-5, 0, 0), Vector3.RIGHT)
	_stand(_me, Vector3(2, 0, 0), Vector3.LEFT)
	_stand(_foes[1], Vector3(7, 0, 5), Vector3.LEFT)
	_me.health.max_hp = 1000
	_me.health.hp = 1000
	var ai := _ai_of(foe)
	ai._profile = AIProfile.new()
	ai._profile.aim_error = 0.0
	_ai(foe, true)
	await _until(func() -> bool: return kind.fuse != null or not foe.is_alive(), 12.0)
	GameEvents.slash_started.disconnect(on_slash)
	_check(events == (["slash"] as Array[String]), "炸彈兵：點火前先跳斬一下，點了火就不再跳（%s）" % [events])
	_check(kind.fuse != null and foe.flat_distance_to(_me.global_position) <= 2.0 + 0.3, "炸彈兵：跳完接著追上去點火")


## 被打倒、砸進人堆：引信照走，在身體落地的地方炸，炸倒人算打倒他的人的。
func _test_bomber_down() -> void:
	await _open([&"bomber", &"recruit", &"recruit"])
	var foe := _foes[0]
	var kind := foe.kind as Bomber
	_stand(_me, Vector3(-6, 0, 0), Vector3.RIGHT)
	_stand(foe, Vector3(-4.5, 0, 0), Vector3.LEFT)
	_stand(_foes[1], Vector3(5.5, 0, 2.2), Vector3.LEFT)
	_stand(_foes[2], Vector3(5.5, 0, -2.2), Vector3.LEFT)
	_foes[1].health.hp = 20
	var before := _me.takedowns
	foe.receive_hit(_me, Cfg.data.slash_damage, Vector3.RIGHT)
	await _frames(1)
	_check(foe.is_alive() and foe.state == SlimeCharacter.State.KNOCKBACK and kind.fuse != null, "炸彈兵：一下砸不死，飛出去、點著火")
	var fuse := kind.fuse
	await _seconds(0.3)
	await _shot("bomber_4_flying")
	_check(fuse.global_position.x > 0.0, "炸彈兵：紅圈跟著人飛（在 %.1f）" % fuse.global_position.x)
	await _until(func() -> bool: return not is_instance_valid(kind.fuse), 2.0)
	await _frames(3)
	await _shot("bomber_5_crowd_blast")
	_check(not _foes[1].is_alive() and _foes[2].health.hp < _foes[2].health.max_hp, "炸彈兵：砸進人堆，兩個都炸到")
	_check(not foe.is_alive() and _me.takedowns == before + 2, "炸彈兵：他自己和炸倒的人都算玩家的（%d 個）" % (_me.takedowns - before))
	_check(_me.health.hp == _me.health.max_hp, "炸彈兵：砸出去的人離得遠，沒事")

	# 直接打死：在身體倒下的地方一樣 0.8 秒後炸。
	await _open([&"bomber", &"recruit"])
	_stand(_me, Vector3(-6, 0, 0), Vector3.RIGHT)
	_stand(_foes[0], Vector3(0, 0, 0), Vector3.LEFT)
	_stand(_foes[1], Vector3(2.5, 0, 0), Vector3.LEFT)
	_foes[0].receive_hit(_me, 999, Vector3.RIGHT)
	await _seconds(0.7)
	_check((_foes[0].kind as Bomber).fuse.credit == _me and _foes[1].health.hp == _foes[1].health.max_hp, "炸彈兵：倒下也點火，算打倒他的人的，還沒炸")
	await _seconds(0.3)
	_check(_foes[1].health.hp == _foes[1].health.max_hp - 45, "炸彈兵：倒下 0.8 秒後在身體旁邊炸")

	# 最後一個對手是他：分出勝負之後的爆炸不傷人。
	await _open([&"bomber"])
	_stand(_me, Vector3(-1, 0, 0), Vector3.RIGHT)
	_stand(_foes[0], Vector3(0, 0, 0), Vector3.LEFT)
	_me.health.hp = 10
	_foes[0].receive_hit(_me, 999, Vector3.RIGHT, 0.0)
	await _seconds(1.5)
	_check(_me.is_alive() and _gm.match_manager.winner == _me, "炸彈兵：打贏之後才炸，不會把贏的人炸倒")


func _test_bomber_dodge() -> void:
	var escaped := 0
	for i in 6:
		await _open([&"bomber", &"recruit"])
		var other := _foes[1]
		_stand(_me, Vector3(0, 0, 7), Vector3.LEFT)
		_stand(_foes[0], Vector3.ZERO, Vector3.LEFT)
		_stand(other, Vector3.RIGHT.rotated(Vector3.UP, i) * 2.2, Vector3.LEFT)
		_ai(other, true)
		(_foes[0].kind as Bomber).light()
		await _seconds(1.0)
		escaped += int(other.health.hp == other.health.max_hp)
	_check(escaped >= 4, "炸彈兵：電腦對手會跑出快炸的圈（6 次躲掉 %d 次）" % escaped)


# ---------- 瘋牛 ----------

func _test_bull() -> void:
	await _open_boss()
	var bull := _foes[0]
	var kind := bull.kind as Bull
	var charge := kind.charge
	_check(bull.signature == charge and bull.health.max_hp == RunData.kind(&"bull")["hp"] and not charge.mad, "瘋牛：一開始是普通衝撞")

	# 平常：衝一次，路上撞得到自己的小兵。
	_stand(bull, Vector3(-5, 0, 0), Vector3.RIGHT)
	_stand(_foes[1], Vector3(-2, 0, 0.2), Vector3.LEFT)
	_stand(_foes[2], Vector3(0, 0, 7), Vector3.LEFT)
	_stand(_me, Vector3(1.5, 0, 0), Vector3.LEFT)
	charge.cooldown_left = 0.0
	_check(charge.start(_me), "瘋牛：出得了招")
	await _seconds(0.6)
	await _shot("bull_1_warn")
	await _until(func() -> bool: return charge.phase == SignatureMove.Phase.ACTIVE, 2.0)
	await _until(func() -> bool: return _foes[1].state == SlimeCharacter.State.KNOCKBACK, 2.0)
	await _frames(4)
	await _shot("bull_2_charge")
	await _until(func() -> bool: return charge.phase == SignatureMove.Phase.REST, 2.0)
	_check(_foes[1].health.hp < _foes[1].health.max_hp and _me.health.hp < _me.health.max_hp, "瘋牛：衝過去，玩家和自己的小兵都撞飛")
	_check(charge.rush == 0, "瘋牛：血還多，只衝一次")
	await _until(func() -> bool: return bull.can_act(), 5.0)


func _test_bull_rush() -> void:
	await _open_boss()
	var bull := _foes[0]
	var kind := bull.kind as Bull
	var charge := kind.charge
	_stand(bull, Vector3(-3, 0, 0), Vector3.RIGHT)
	_stand(_me, Vector3(3, 0, 0), Vector3.LEFT)
	_stand(_foes[1], Vector3(-2, 0, 7), Vector3.LEFT)
	_stand(_foes[2], Vector3(2, 0, 7), Vector3.LEFT)
	bull.health.hp = roundi(bull.health.max_hp * 0.55)
	await _frames(3)
	_check(not charge.mad, "瘋牛：血還有一半以上不發狂")
	bull.receive_hit(_me, 30, Vector3.LEFT)
	await _until(func() -> bool: return charge.is_roaring(), 4.0)
	_check(charge.mad and bull.is_armored() and charge.area == null, "瘋牛：剩一半就吼，吼的時候打不斷、地上還沒有紅區")
	await _seconds(0.35)
	await _shot("bull_3_roar")
	_check(bull.visual._meshes[0].material_overlay == kind._glow, "瘋牛：變色")

	# 接著連衝三次，記每次的預告、方向。玩家照著躲。
	var warns: Array[float] = []
	var ways: Array[Vector3] = []
	await _until(func() -> bool: return not charge.is_roaring(), 3.0)
	for i in 3:
		var clock := 0.0
		var shot := false
		while charge.phase == SignatureMove.Phase.WARN and charge.rush == i:
			clock += get_process_delta_time()
			if clock > 0.45 and not shot:
				shot = true
				await _shot("bull_4_rush%d_warn" % (i + 1))
			var out := charge.area.way_out(_me.global_position) if charge.area.contains(_me.global_position, 0.9) and clock > 0.25 else Vector3.ZERO
			_me.move_input = Vector2(out.x, out.z)
			await get_tree().process_frame
		_me.move_input = Vector2.ZERO
		warns.append(clock)
		ways.append(charge.direction)
		await _frames(8)
		await _shot("bull_5_rush%d_go" % (i + 1))
		await _until(func() -> bool: return charge.phase != SignatureMove.Phase.ACTIVE, 3.0)
	_check(warns.size() == 3 and warns.all(func(seconds: float) -> bool: return seconds >= 0.6), "瘋牛：連衝三次，每次預告都有 0.6 秒（%s）" % [warns])
	_check(ways[0].angle_to(ways[1]) > 0.3 and ways[1].angle_to(ways[2]) > 0.3, "瘋牛：每次重新瞄準")
	_check(_me.health.hp == _me.health.max_hp, "瘋牛：照紅區躲得掉（剩 %d）" % _me.health.hp)
	_check(charge.phase == SignatureMove.Phase.REST and charge.dizzy and is_equal_approx(charge.phase_length, 2.5), "瘋牛：最後一次暈 2.5 秒")
	_check(not ArenaBounds.contains(bull.global_position, bull.solid_radius() + 0.1), "瘋牛：最後一次停在牆邊")
	await _seconds(0.5)
	await _shot("bull_6_dizzy")
	var hp := bull.health.hp
	bull.receive_hit(_me, 50, Vector3.RIGHT)
	_check(bull.health.hp == hp - 50 and bull.state == SlimeCharacter.State.KNOCKBACK, "瘋牛：暈的時候砸得飛")
	await _until(func() -> bool: return bull.can_act(), 5.0)
	charge.cooldown_left = 0.0
	_check(charge.start(_me) and not charge.is_roaring() and charge.area != null, "瘋牛：之後不再吼，直接連衝")
	charge.interrupt()
	bull.state = SlimeCharacter.State.FREE

	# 圈外不衝：安全區縮小了，三次都停在圈裡。
	charge.keep_safe = func(point: Vector3) -> Vector3: return point.limit_length(4.0)
	_stand(bull, Vector3(-2, 0, 0), Vector3.RIGHT)
	_stand(_me, Vector3(3, 0, 0), Vector3.LEFT)
	charge.cooldown_left = 0.0
	charge.start(_me)
	var farthest := 0.0
	while charge.is_threatening():
		farthest = maxf(farthest, bull.global_position.length())
		await get_tree().process_frame
	_check(farthest < 5.0 and charge.dizzy and charge.phase_length == 2.5, "瘋牛：縮圈後不衝出圈，一樣暈（最遠 %.1f）" % farthest)


## 三個人都盯玩家，同時打得到玩家的最多兩個。
func _test_bull_team() -> void:
	await _open_boss()
	await _watch_team("瘋牛")


## 沒有頭目、混著大塊頭、瘦猴、矛兵的一隊也一樣。
func _test_mixed_team() -> void:
	await _open([&"big", &"monkey", &"lancer"], true)
	await _watch_team("混合隊")


## 數的是打得到玩家的人（TeamTurns.threatens，跟 boss_test 同一個算法），不是 TeamTurns.is_attacking 的人數：
## 瘋牛的衝撞連自己人也撞得到，紅區一亮兩個小兵會跳開躲，那一跳照樣佔名額，落點卻離玩家六、七公尺。
## turns_probe 量瘋牛站 20 個種子各 40 秒：is_attacking 數到 3 的有 2 場，都是「衝撞警示加兩個小兵跳開」，
## 那之後 3 秒玩家只被瘋牛撞到一下；只數打得到玩家的，20 場最大值都是 2。
func _watch_team(who: String) -> void:
	_me.health.max_hp = 99999
	_me.health.hp = 99999
	for foe in _foes:
		_ai(foe, true)
	await _seconds(1.5)
	_check(_foes.all(func(foe: SlimeCharacter) -> bool: return _ai_of(foe).current_target() == _me), "%s：三個人都盯著玩家，沒有人閒著" % who)
	var most := 0
	var fought: Dictionary[SlimeCharacter, bool] = {}
	for i in 60 * 40:
		var busy := _foes.filter(func(foe: SlimeCharacter) -> bool: return TeamTurns.threatens(foe, _me))
		most = maxi(most, busy.size())
		for foe: SlimeCharacter in busy:
			fought[foe] = true
		await get_tree().process_frame
	_check(most == 2, "%s：40 秒裡同時打得到玩家的最多 2 個（量到 %d）" % [who, most])
	_check(fought.size() == 3, "%s：三個人都有出招" % who)


## 聯賽的瘋牛還是原本那一支。
func _test_league_bull() -> void:
	var rules := MatchRules.create(4, 0, 28.0, 1)
	rules.elites.assign(["bull"])
	await _load(rules)
	var move := _foes[0].signature
	_check(move.get_script() == load("res://scripts/elite/moves/charge_move.gd") and move.data == EliteData.entry("bull")["move"] and _foes[0].kind == null, "聯賽的瘋牛沒動到")


# ---------- 工具 ----------

func _open(kinds: Array[StringName], allied := false) -> void:
	var rules := MatchRules.create(kinds.size() + 1, 0, 16.0, 1, MatchRules.MIN_FIGHTERS)
	rules.enemy_kinds.assign(kinds)
	rules.enemies_allied = allied
	rules.classic_pickups = false
	await _load(rules)


func _open_boss() -> void:
	var rules := MatchRules.create(4, 0, 16.0, 1, MatchRules.MIN_FIGHTERS)
	rules.enemy_kinds.assign([&"bull", &"recruit", &"recruit"])
	rules.elites.assign(["bull"])
	rules.enemies_allied = true
	rules.classic_pickups = false
	await _load(rules)


func _load(rules: MatchRules) -> void:
	RunProgress.playing = false
	CareerProgress.playing = false
	LeagueProgress.playing = false
	var old := _gm
	MatchRules.next = rules
	get_tree().change_scene_to_file("res://scenes/main/Main.tscn")
	await get_tree().process_frame
	await _until(func() -> bool: return get_tree().current_scene is GameManager and get_tree().current_scene != old and get_tree().current_scene.is_node_ready(), 10.0)
	_gm = get_tree().current_scene as GameManager
	_gm.safe_zone.lethal = false
	_me = _gm.player
	_foes.assign(_gm.characters.slice(1))
	for character in _gm.characters:
		character.invuln_left = 0.0
		for child in character.get_children():
			if child is AIController or child is PlayerController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(2)


func _ai_of(character: SlimeCharacter) -> AIController:
	for child in character.get_children():
		if child is AIController:
			return child
	return null


func _ai(character: SlimeCharacter, on: bool) -> void:
	_ai_of(character).process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _stand(character: SlimeCharacter, at: Vector3, toward: Vector3) -> void:
	character.stand_at(at, at + toward)
	character.health.reset()
	character.slash.reset()
	# 站定時會從小長大，截圖要看得到人。
	character.visual._appear = 1.0
	if character.kind is Shield:
		(character.kind as Shield)._facing = toward


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## 遊戲時間。
func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## limit 是遊戲時間。
func _until(ready: Callable, limit: float) -> void:
	var clock := 0.0
	while not ready.call():
		clock += get_process_delta_time()
		if clock > limit:
			_check(false, "等太久了")
			return
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	if not _shots:
		return
	await DrawnFrame.wait(get_tree())
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(SHOT_DIR + shot_name + ".png"))


func _check(ok: bool, what: String) -> void:
	if ok:
		_passes += 1
		print("[kindtest] PASS %s" % what)
	else:
		_failures += 1
		print("[kindtest] FAIL: %s" % what)
