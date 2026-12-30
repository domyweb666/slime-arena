extends Node
## 電腦對手的強度階（AIProfile.for_tier）與 2026-12-30 加的本事的測試（正常遊玩不會載入）：
## 三級的數字、打進羅馬的對手開場就套上、抓落地硬直出手、預判、把人往尖刺牆砸、躲的方向不撞牆、搶雞腿、瘋牛也會跳斬。
## 用法：godot --headless --fixed-fps 60 --path . res://scenes/debug/AiTierTest.tscn -- --autotest-aitier

const Bull := preload("res://scripts/run/kinds/bull_kind.gd")
const FLAG := "--autotest-aitier"
const MATCH := "res://scenes/main/Main.tscn"

var _passes := 0
var _failures := 0
var _gm: GameManager
var _me: SlimeCharacter
var _foes: Array[SlimeCharacter] = []


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("這個測試要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	_check(RunProgress.path_for_run() == RunProgress.TEST_PATH, "測試用另一個存檔")
	seed(41)
	_test_table()
	await _open(&"spikes")
	_test_applied()
	_test_timing()
	_test_lead()
	_test_dodge_way()
	_test_chicken()
	await _test_slam()
	await _open(&"boss")
	await _test_bull()
	print("[aitiertest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures])
	RunProgress.forget()
	get_tree().quit(1 if _failures > 0 else 0)


# ---------- 三級的數字 ----------

func _test_table() -> void:
	var plain := AIProfile.new()
	_check(is_equal_approx(plain.open_wait_scale, 1.0) and plain.slam_chance == 0.0 and plain.snatch_chance < 0.0, "沒分級的電腦：不抓硬直、不挑落點、不理雞腿（跟以前一樣）")
	_check(AIProfile.TIERS.size() == 3 and AIProfile.station_tier({}) == 0 and AIProfile.station_tier({"ai_tier": 2}) == 2, "站的資料沒寫 ai_tier 是第 0 級，寫了照它")
	for style: AIProfile.Style in AIProfile.Style.values():
		var normal := AIProfile.load_style(style).tuned(AIProfile.DIFFICULTY_TUNING[MatchSetup.Difficulty.NORMAL])
		var tiers: Array[AIProfile] = [normal.for_tier(0), normal.for_tier(1), normal.for_tier(2)]
		var title: String = AIProfile.STYLE_NAMES[style]
		_check(tiers.all(func(tier: AIProfile) -> bool: return tier.find_problem() == ""), "%s：三級的參數都在合法範圍" % title)
		_check(tiers[0].dodge_chance > normal.dodge_chance and tiers[0].hesitation < normal.hesitation and tiers[0].lead_factor > normal.lead_factor, "%s 第 0 級：比普通略強（閃 %.0f%% → %.0f%%、愣 %.2f → %.2f 秒）" % [title, normal.dodge_chance * 100.0, tiers[0].dodge_chance * 100.0, normal.hesitation, tiers[0].hesitation])
		_check(tiers[0].dodge_chance < normal.dodge_chance * 1.31 and tiers[0].hesitation > normal.hesitation * 0.74, "%s 第 0 級：只用倍數，沒有硬拉到某個數字" % title)
		_check(tiers[2].dodge_chance >= 0.45 and tiers[2].hesitation <= 0.5 and tiers[2].slam_chance >= 0.9 and is_zero_approx(tiers[2].open_wait_scale), "%s 第 2 級：閃至少 45%%、愣最多 0.5 秒、會挑落點（閃 %.0f%%、愣 %.2f 秒）" % [title, tiers[2].dodge_chance * 100.0, tiers[2].hesitation])
		var rising := true
		for i in 2:
			rising = rising and tiers[i + 1].dodge_chance >= tiers[i].dodge_chance and tiers[i + 1].hesitation <= tiers[i].hesitation and tiers[i + 1].lead_factor >= tiers[i].lead_factor and tiers[i + 1].aim_error <= tiers[i].aim_error and tiers[i + 1].slam_chance > tiers[i].slam_chance and tiers[i + 1].snatch_chance > tiers[i].snatch_chance and tiers[i + 1].punish_chance >= tiers[i].punish_chance
		_check(rising, "%s：一級比一級強" % title)
	var gaps: Array = AIProfile.TIERS.map(func(tier: Dictionary) -> float: return tier["team_gap"])
	_check(gaps[0] < TeamTurns.ATTACK_GAP and gaps[0] > gaps[1] and gaps[1] > gaps[2] and is_equal_approx(gaps[2], 2.5), "同隊出手的間隔：%s 秒（沒分級是 %.1f）；同時出手還是最多 %d 個" % [gaps, TeamTurns.ATTACK_GAP, TeamTurns.ATTACKERS])


# ---------- 開場就套上 ----------

func _test_applied() -> void:
	var tier: Dictionary = AIProfile.TIERS[0]
	var all_tiered := true
	for foe in _foes:
		var profile := _ai_of(foe)._profile
		all_tiered = all_tiered and is_equal_approx(profile.slam_chance, tier["slam_chance"]) and is_equal_approx(profile.snatch_chance, tier["snatch_chance"]) and is_equal_approx(profile.open_wait_scale, tier["open_wait_scale"])
	_check(all_tiered and _foes.size() == 3, "打進羅馬的站：每個對手開場就是第 0 級")


# ---------- 抓落地硬直 ----------

func _test_timing() -> void:
	var foe := _foes[2]
	var ai := _ai_of(foe)
	_park()
	_stand(foe, Vector3(-3, 0, 0), Vector3.RIGHT)
	_stand(_me, Vector3(1, 0, 0), Vector3.LEFT)
	ai._target = _me
	ai._profile.hesitation = 2.0
	ai._profile.engage_patience = 0.0
	ai._profile.open_wait_scale = 0.5
	ai._ready_time = 1.2
	ai._turn_hold = 0.0
	ai._punish_left = 0.0
	var idle := ai._should_engage()
	_me.state = SlimeCharacter.State.RECOVERY
	var recovering := ai._should_engage()
	ai._turn_hold = 0.1
	var held := ai._should_engage()
	ai._turn_hold = 0.0
	_me.state = SlimeCharacter.State.STUNNED
	var stunned := ai._should_engage()
	_me.state = SlimeCharacter.State.FREE
	ai._whiffed_at[_me] = ai._clock
	var whiffed := ai._should_engage()
	ai._whiffed_at.clear()
	_check(not idle and recovering and stunned and whiffed, "抓時機：玩家站著還要愣；落地硬直、暈著、剛砸空就提早出手（%s、%s、%s、%s）" % [idle, recovering, stunned, whiffed])
	_check(not held, "抓時機：同隊還沒輪到他就照常等")
	ai._ready_time = 0.5
	_me.state = SlimeCharacter.State.RECOVERY
	_check(not ai._should_engage(), "抓時機：還是要愣到剩下的那幾成（不是瞬間出手）")
	_me.state = SlimeCharacter.State.FREE


# ---------- 預判 ----------

func _test_lead() -> void:
	var foe := _foes[2]
	var ai := _ai_of(foe)
	_park()
	_stand(foe, Vector3(-4, 0, 0), Vector3.RIGHT)
	_stand(_me, Vector3(1, 0, 0), Vector3.LEFT)
	ai._target = _me
	_me.velocity = Vector3(0, 0, 4)
	ai._profile.lead_factor = 0.0
	var still := ai._predicted_position(5.0)
	ai._profile.lead_factor = 1.0
	var led := ai._predicted_position(5.0)
	_me.velocity = Vector3.ZERO
	var travel := foe.slash.lead_time_for(5.0)
	_check(still.distance_to(_me.global_position) < 0.01 and absf((led.z - _me.global_position.z) - 4.0 * travel) < 0.05 and travel > 0.3, "預判：預判程度 1 就瞄他跑過去的地方（往前 %.1f 公尺），0 就瞄現在的位置" % (led.z - _me.global_position.z))


# ---------- 躲的方向 ----------

func _test_dodge_way() -> void:
	var foe := _foes[2]
	var ai := _ai_of(foe)
	_park()
	_stand(foe, Vector3.ZERO, Vector3.RIGHT)
	var open := ai._safe_dodge(Vector3.RIGHT)
	_stand(foe, Vector3(ArenaBounds.radius - 1.0, 0, 0), Vector3.RIGHT)
	var walled := ai._safe_dodge(Vector3.RIGHT)
	_check(open.is_equal_approx(Vector3.RIGHT), "躲的方向：場中間照原本的方向躲")
	_check(walled.dot(Vector3.RIGHT) < 0.8 and is_equal_approx(walled.length(), 1.0) and ai._dodge_way_is_safe(walled), "躲的方向：前面是牆就改走偏一點的（偏了 %.0f 度）" % rad_to_deg(walled.angle_to(Vector3.RIGHT)))


# ---------- 雞腿 ----------

func _test_chicken() -> void:
	var foe := _foes[2]
	var ai := _ai_of(foe)
	_park()
	_stand(foe, Vector3(-3, 0, 0), Vector3.RIGHT)
	_stand(_me, Vector3(3, 0, 0), Vector3.LEFT)
	var drop := CrowdDrop.create(&"chicken", _gm)
	_gm.add_child(drop)
	drop.global_position = Vector3(-1, 0, 0)
	ai._scan()
	ai._profile.pickup_seek = 8.0
	ai._profile.snatch_chance = 0.0
	var full_never := ai._wants_chicken(drop)
	foe.health.hp = foe.health.max_hp - 10
	var hurt := ai._wants_chicken(drop) and ai._pickup_direction().dot(Vector3.RIGHT) > 0.9
	foe.health.reset()
	ai._snatch.clear()
	ai._profile.snatch_chance = 1.0
	var full_always := ai._wants_chicken(drop)
	ai._profile.snatch_chance = -1.0
	foe.health.hp = 10
	var off := ai._wants_chicken(drop) or ai._rush_chicken(Vector3.ZERO, Vector3.ZERO)
	_check(not full_never and full_always, "雞腿：滿血時看機率去搶（機率 0 不去、1 一定去）")
	_check(hurt, "雞腿：血不滿就去撿")
	_check(not off, "雞腿：沒分級的電腦不理雞腿")
	ai._profile.snatch_chance = 0.0
	ai._character.slash.cancel_aim()
	var rushed := ai._rush_chicken(Vector3.ZERO, Vector3.ZERO) and foe.move_input.x > 0.9
	drop.global_position = Vector3(6, 0, 0)
	var far := ai._rush_chicken(Vector3.ZERO, Vector3.ZERO)
	_check(rushed and not far, "雞腿：血剩一半以下、6 公尺內有雞腿先去吃；太遠就不追")
	# 滿血、玩家缺血、雞腿離玩家比較近：截走的機率多 0.4。
	foe.health.reset()
	drop.global_position = Vector3(2, 0, 0)
	_me.health.hp = 30
	ai._scan()
	ai._profile.snatch_chance = 0.6
	var took := 0
	for i in 40:
		ai._snatch.clear()
		took += int(ai._wants_chicken(drop))
	_me.health.reset()
	_check(took == 40, "雞腿：玩家缺血、雞腿離玩家近，更想截走（機率 0.6 加 0.4，40 次去 %d 次）" % took)
	foe.move_input = Vector2.ZERO
	drop.queue_free()


# ---------- 把人往尖刺牆砸 ----------

func _test_slam() -> void:
	var foe := _foes[2]
	var ai := _ai_of(foe)
	_park()
	_stand(_me, Vector3.ZERO, Vector3.LEFT)
	_stand(foe, Vector3(-4, 0, 0), Vector3.RIGHT)
	ai._target = _me
	_check(ai._slam_direction_for(_me) == Vector3.ZERO, "砸牆：玩家在場中間（離牆比擊飛遠）就照平常瞄")
	var near := ArenaBounds.radius - 3.0
	_stand(_me, Vector3(near, 0, 0), Vector3.LEFT)
	_stand(foe, Vector3(near - 4.5, 0, 2.5), Vector3.RIGHT)
	var toward_wall := ai._slam_direction_for(_me)
	_check(toward_wall.dot(Vector3.RIGHT) > 0.85, "砸牆：玩家離尖刺牆 3 公尺，挑往牆的方向（%s）" % toward_wall)
	ai._profile.slam_chance = 0.0
	ai._plan_slam()
	var plain := ai._attack_point(5.0 - 0.0)
	ai._profile.slam_chance = 1.0
	ai._profile.aim_error = 0.0
	ai._aim_error = Vector3.ZERO
	ai._plan_slam()
	var slam := ai._attack_point(5.0)
	_check(ai._slam_on and slam.x < _me.global_position.x - 0.6 and absf(slam.z) < 0.5 and plain.distance_to(_me.global_position) < 0.05, "砸牆：落點挪到玩家靠場內的那一側（挪了 %.1f 公尺）" % (_me.global_position.x - slam.x))
	var before := _me.health.hp
	foe.slash.release_toward(slam - foe.global_position)
	await _until(func() -> bool: return _me.state == SlimeCharacter.State.KNOCKBACK, 3.0)
	var flying := _me.knockback._direction.dot(Vector3.RIGHT)
	await _until(func() -> bool: return _me.state != SlimeCharacter.State.KNOCKBACK, 4.0)
	var spikes: int = RunData.hazard(&"spikes")["damage"]
	_check(flying > 0.85 and before - _me.health.hp == foe.stats.slash_damage + spikes, "砸牆：真的往牆上飛、撞上尖刺多扣 %d（一共扣 %d）" % [spikes, before - _me.health.hp])
	ai._profile.slam_chance = 0.0
	ai._plan_slam()


# ---------- 瘋牛 ----------

func _test_bull() -> void:
	var bull := _foes[0]
	var kind := bull.kind as Bull
	_check(kind != null and bull.stats.slash_damage == Bull.SLASH_DAMAGE and Bull.SLASH_DAMAGE == 20, "瘋牛：自己的跳斬 %d（平常的 4 折）" % bull.stats.slash_damage)
	kind.charge.cooldown_left = 6.0
	var free := kind.ready_to_attack()
	kind.charge.cooldown_left = 1.0
	var saving := kind.ready_to_attack()
	_check(free and not saving, "瘋牛：平常會跳斬，衝撞快好了（剩 1 秒）就留給衝撞")
	var turns := _gm.get_node_or_null(^"TeamTurns") as TeamTurns
	_check(turns != null and is_equal_approx(turns._gap, AIProfile.TIERS[0]["team_gap"]), "瘋牛那一站：同隊出手的間隔是第 0 級的 %.1f 秒" % (turns._gap if turns != null else -1.0))
	await _frames(3)
	# 這一站對手的跳斬先照站上的折扣打（RunData.foe_damage_of，瘋牛那一站 5 折），小兵再乘瘋牛給的 4 折，兩次各自四捨五入（跟 boss 測試同一個算法）。
	var helper_want := roundi(roundi(Cfg.data.slash_damage * RunData.foe_damage_of(RunData.station(&"boss"))) * Bull.HELPER_DAMAGE)
	var helper_got := _foes.slice(1).map(func(foe: SlimeCharacter) -> int: return foe.stats.slash_damage)
	_check(helper_got.all(func(damage: int) -> bool: return damage == helper_want), "瘋牛：小兵的跳斬是這一站的折扣再乘 4 折（要 %d，實際 %s）" % [helper_want, helper_got])


# ---------- 共用 ----------

func _open(station_id: StringName) -> void:
	var entry := RunData.station(station_id)
	assert(not entry.is_empty(), "沒有這一站：%s" % station_id)
	RunProgress.forget()
	var run := RunProgress.current()
	run.station = entry["id"]
	run.state = RunProgress.State.FIGHT
	RunProgress.playing = true
	CareerProgress.playing = false
	LeagueProgress.playing = false
	var old_id := _gm.get_instance_id() if is_instance_valid(_gm) else 0
	MatchRules.next = RunData.match_rules(entry)
	get_tree().change_scene_to_file(MATCH)
	await get_tree().process_frame
	await _until(func() -> bool:
		var scene := get_tree().current_scene
		return scene is GameManager and scene.get_instance_id() != old_id and scene.is_node_ready()
	, 10.0)
	_gm = get_tree().current_scene as GameManager
	_gm.safe_zone.lethal = false
	if _gm.crowd != null:
		_gm.crowd.process_mode = Node.PROCESS_MODE_DISABLED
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


## 所有對手站到場地後面排好，不擋路。
func _park() -> void:
	for i in _foes.size():
		_foes[i].stand_at(Vector3(-3.0 + 3.0 * i, 0, 6.0), Vector3(-3.0 + 3.0 * i, 0, 0))
		_foes[i].slash.reset()


func _stand(character: SlimeCharacter, at: Vector3, toward: Vector3) -> void:
	character.stand_at(at, at + toward)
	character.health.reset()
	character.slash.reset()


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## limit 是遊戲時間。
func _until(ready: Callable, limit: float) -> void:
	var clock := 0.0
	while not ready.call():
		clock += get_process_delta_time()
		if clock > limit:
			_check(false, "等太久了")
			return
		await get_tree().process_frame


func _check(ok: bool, what: String) -> void:
	if ok:
		_passes += 1
		print("[aitiertest] PASS %s" % what)
	else:
		_failures += 1
		print("[aitiertest] FAIL: %s" % what)
