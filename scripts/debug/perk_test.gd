extends "res://scripts/debug/run_test.gd"
## 二十張牌的測試（正常遊玩不會載入）：每張牌有拿、沒拿、對手拿，全部一起拿，連鎖的上限，算誰打倒的，同隊不誤傷，下一場不殘留。
## 撞牆、撞人兩派八張在前半（ALL）；連跳、陷阱、玩命三派十二張在後半（NEW），外加互相打架的牌抽不到一起。
## 開場景、擺位置那些工具沿用 run_test.gd，所以旗標也一樣。
## 用法：godot --headless --fixed-fps 60 --path . res://scenes/debug/PerkTest.tscn -- --autotest-run
## 不加 --headless、後面加 --perk-shots：每張牌拍一張到 .autotest/perks/。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const SHOTS_FLAG := "--perk-shots"
const SHOT_DIR := "res://.autotest/perks/"
const ALL: Array[StringName] = [&"wall_hurt", &"wall_daze", &"wall_blast", &"wall_triple", &"crash_hurt", &"crash_far", &"crash_chain", &"crash_quake"]
const NEW: Array[StringName] = [
	&"combo_quick", &"combo_store", &"combo_streak", &"combo_four", &"trap_echo", &"trap_decoy", &"trap_pull", &"trap_fire",
	&"risk_outside", &"risk_feast", &"risk_last", &"risk_giant",
]
const FAR := Vector3(0, 0, -7)

var _gm: GameManager


func _run() -> void:
	_check(RunProgress.path_for_run() == RunProgress.TEST_PATH, "測試用另一個存檔")
	_check(RunData.open_perks([]).map(func(entry: Dictionary) -> StringName: return entry["id"]) == Array(ALL) + Array(NEW), "做好的牌都測到")
	_test_clash()
	if SHOTS_FLAG in OS.get_cmdline_user_args():
		await _shoot_all()
	else:
		await _test_wall_cards()
		await _test_blast()
		await _test_triple()
		await _test_crash_cards()
		await _test_chain()
		await _test_quake()
		await _test_credit()
		await _test_allies()
		await _test_aim()
		await _test_steer()
		await _test_everything()
		await _test_stat_cards()
		await _test_streak_and_pant()
		await _test_echo()
		await _test_pull()
		await _test_jump_cards()
		await _test_fire()
		await _test_heals()
		await _test_last()
		await _test_new_together()
		await _test_no_leftover()
	print("[perktest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures.size()])
	get_tree().quit(1 if not _failures.is_empty() else 0)


# ---------- 工具 ----------

func _new_match(fighters := 5, allied := false) -> void:
	_gm = await _open_match(_rules(fighters, allied))


## 全部站好、血補滿、牌換掉。places 照 characters 的順序，沒給的站到遠處。
func _setup(by: SlimeCharacter, cards: Array, places: Dictionary[SlimeCharacter, Vector3]) -> void:
	var spare := 0
	for character in _gm.characters:
		character.perks.clear()
		character.stand_at(places.get(character, FAR + Vector3(1.6 * spare, 0, 0.3 * spare)), Vector3.ZERO)
		spare += int(not places.has(character))
		character.health.setup(1000)
		character.invuln_left = 0.0
	for id: StringName in cards:
		by.perks.add(id)


## 等到大家都落地、站穩。回傳每個人這段時間暈最久幾秒、飛了幾公尺、被定格幾秒。
func _watch() -> Dictionary:
	var stun: Dictionary[SlimeCharacter, float] = {}
	var flown: Dictionary[SlimeCharacter, float] = {}
	var frozen: Dictionary[SlimeCharacter, float] = {}
	var last: Dictionary[SlimeCharacter, Vector3] = {}
	for character in _gm.characters:
		stun[character] = 0.0
		flown[character] = 0.0
		frozen[character] = 0.0
		last[character] = character.global_position
	var frames := 0
	while frames < 900:
		await get_tree().process_frame
		frames += 1
		var busy := false
		for character in _gm.characters:
			stun[character] = maxf(stun[character], character.stun_left())
			flown[character] += character.global_position.distance_to(last[character])
			last[character] = character.global_position
			frozen[character] += int(character.hit_stop.is_active()) / 60.0
			busy = busy or character.state in [SlimeCharacter.State.KNOCKBACK, SlimeCharacter.State.STUNNED]
		if not busy:
			break
	_check(frames < 900, "十五秒內大家都停下來")
	return {"stun": stun, "flown": flown, "frozen": frozen}


func _lost(character: SlimeCharacter) -> int:
	return character.health.max_hp - character.health.hp


## 三種拿法：沒牌、出手的人拿、被打的人拿。
func _who_has() -> Array:
	return ["沒牌", "自己拿", "對手拿"]


# ---------- 撞牆派 ----------

func _test_wall_cards() -> void:
	await _new_match(3)
	for pair: Array in [[_gm.characters[0], _gm.characters[1]], [_gm.characters[1], _gm.characters[0]]]:
		var by: SlimeCharacter = pair[0]
		var victim: SlimeCharacter = pair[1]
		var who := "玩家打" if by.is_local_player else "對手打"
		var place: Dictionary[SlimeCharacter, Vector3] = {by: Vector3(-3, 0, 0), victim: Vector3(5, 0, 0)}
		for id: StringName in [&"wall_hurt", &"wall_daze"]:
			var results: Array = []
			for how in 3:
				_setup(by, [id] if how == 1 else [], place)
				if how == 2:
					victim.perks.add(id)
				victim.receive_hit(by, 10, Vector3.RIGHT)
				var seen := await _watch()
				results.append([_lost(victim), snappedf(seen["stun"][victim], 0.05)])
				_check(victim.knockback.wall_hits >= 1 and _lost(by) == 0, "%s、%s、%s：有撞到牆，出手的人沒事" % [who, id, _who_has()[how]])
			var expected := [[10, 0.2], [40, 0.2], [10, 0.2]] if id == &"wall_hurt" else [[10, 0.2], [10, 1.0], [10, 0.2]]
			_check(results == expected, "%s、%s：沒牌／自己拿／被打的人拿 → 扣血與暈幾秒 %s" % [who, id, results])
	# 暈完馬上再撞牆：不會一直暈下去。
	var own := _gm.player
	var foe := _gm.characters[1]
	_setup(own, [&"wall_daze"], {own: Vector3(-3, 0, 0), foe: Vector3(5, 0, 0)})
	foe.receive_hit(own, 1, Vector3.RIGHT)
	await _watch()
	foe.global_position = Vector3(5, 0, 0)
	foe.receive_hit(own, 1, Vector3.RIGHT)
	var again := await _watch()
	_check(again["stun"][foe] < 0.3, "剛醒來又撞牆：不會接著暈（%.2f 秒）" % again["stun"][foe])
	# 沒撞到牆就沒事。
	_setup(own, ALL, {own: Vector3(-6, 0, 0), foe: Vector3(-5, 0, 0)})
	foe.receive_hit(own, 10, Vector3.RIGHT)
	await _watch()
	_check(_lost(foe) == 10 and foe.knockback.wall_hits == 0, "沒撞牆沒撞人：八張都拿也只扣原本的血")


func _test_blast() -> void:
	await _new_match(5)
	var c := _gm.characters
	for how in 3:
		_setup(c[0], [&"wall_blast"] if how == 1 else [], {c[0]: Vector3(-3, 0, 0), c[1]: Vector3(5.5, 0, 0), c[2]: Vector3(6.2, 0, 2.2), c[3]: Vector3(1.0, 0, -5.4), c[4]: Vector3(-6, 0, 0)})
		if how == 2:
			c[1].perks.add(&"wall_blast")
		c[1].receive_hit(c[0], 10, Vector3.RIGHT)
		var seen := await _watch()
		var lost := c.map(func(character: SlimeCharacter) -> int: return _lost(character))
		_check(lost == ([0, 10, 30, 0, 0] if how == 1 else [0, 10, 0, 0, 0]), "撞牆爆炸、%s：近的扣 30，撞牆的人與遠的不扣 %s" % [_who_has()[how], lost])
		_check((seen["flown"][c[2]] > 2.5) == (how == 1), "撞牆爆炸、%s：近的有沒有彈開（%.1f 公尺）" % [_who_has()[how], seen["flown"][c[2]]])
	# 出手的人站在旁邊也不會炸到自己。
	_setup(c[0], [&"wall_blast"], {c[0]: Vector3(6, 0, 1.2), c[1]: Vector3(6, 0, 0)})
	c[1].receive_hit(c[0], 10, Vector3.RIGHT)
	await _watch()
	_check(_lost(c[0]) == 0, "撞牆爆炸：不會炸到自己")


func _test_triple() -> void:
	await _new_match(3)
	var own := _gm.player
	var foe := _gm.characters[1]
	var rows: Array = []
	for cards: Array in [[&"wall_hurt"], [&"wall_hurt", &"wall_triple"]]:
		# 貼著牆斜斜飛，一路擦著圓牆彈；血少飛得遠，才彈得到四次以上。
		_setup(own, cards, {own: Vector3(-3, 0, 0), foe: Vector3(0, 0, 6.8)})
		foe.receive_hit(own, 0, Vector3(1, 0, 0.45), 70.0)
		var seen := await _watch()
		rows.append([_lost(foe), foe.knockback.wall_hits, seen["flown"][foe]])
	_check(rows[0][0] == 30 and rows[0][1] >= 2, "沒有連彈三次：彈幾次都只算一次 %s" % [rows[0]])
	_check(rows[1][0] == 90 and rows[1][1] >= 4, "連彈三次：算三次，第四次起不算 %s" % [rows[1]])
	_check(rows[1][2] > rows[0][2] + 3.0, "連彈三次：彈開不減速，飛得比較遠（%.1f、%.1f 公尺）" % [rows[0][2], rows[1][2]])


# ---------- 撞人派 ----------

func _test_crash_cards() -> void:
	await _new_match(3)
	for pair: Array in [[_gm.characters[0], _gm.characters[1]], [_gm.characters[1], _gm.characters[0]]]:
		var by: SlimeCharacter = pair[0]
		var flyer: SlimeCharacter = pair[1]
		var hit := _gm.characters[2]
		var who := "玩家打" if by.is_local_player else "對手打"
		var hurt: Array = []
		var flown: Array = []
		for how in 5:
			var card: StringName = &"crash_hurt" if how < 3 else &"crash_far"
			_setup(by, [card] if how in [1, 3] else [], {by: Vector3(-7, 0, 0), flyer: Vector3(-6, 0, 0), hit: Vector3(-3.6, 0, 0.9)})
			if how in [2, 4]:
				flyer.perks.add(card)
			flyer.receive_hit(by, 10, Vector3.RIGHT)
			var seen := await _watch()
			hurt.append([_lost(flyer), _lost(hit)])
			flown.append(seen["flown"][flyer])
		var base := Cfg.data.exp_crash_damage
		_check(hurt.slice(0, 3) == [[10, base], [10, base + 30], [10, base]], "%s、撞人更痛：沒牌／自己拿／被打的人拿 %s" % [who, hurt.slice(0, 3)])
		# 撞到之後不打折，而且剛好多 3 公尺。
		var full: float = Cfg.data.knockback_distance * Knockback.hurt_multiplier(0.99) * (1.0 - Knockback.REFERENCE_STEP / flyer.knockback._duration)
		_check(absf(flown[3] - full - 3.0) < 0.35 and flown[0] < full - 1.0 and absf(flown[4] - flown[0]) < 0.05, "%s、撞了還飛：沒牌 %.1f、自己拿 %.1f、被打的人拿 %.1f 公尺（沒撞到人是 %.1f）" % [who, flown[0], flown[3], flown[4], full])
		_check(hurt[3][1] == base, "%s、撞了還飛：傷害沒變" % who)


## 一排人，一個撞一個，看能傳到第幾層：闖關平常一層、有牌三層；其他玩法照設定。
func _test_chain() -> void:
	await _new_match(8)
	_check(_gm.characters.all(func(character: SlimeCharacter) -> bool: return character.perks.crash_depth_bonus() == 0), "其他玩法：撞人的層數照設定")
	_gm.station = RunData.station(&"hard")
	var c := _gm.characters
	for how in 3:
		var place: Dictionary[SlimeCharacter, Vector3] = {}
		for i in 8:
			place[c[i]] = Vector3(-7 + i * 1.95, 0, 0)
		_setup(c[0], [&"crash_chain"] if how == 1 else [], place)
		if how == 2:
			c[1].perks.add(&"crash_chain")
		var layers: Array[int] = [0]
		var c_perks := c[0].perks
		c_perks.triggers.clear()
		var on_crash := func(_flyer: SlimeCharacter, victim: SlimeCharacter, _by: SlimeCharacter, _lethal: bool) -> void: layers[0] = maxi(layers[0], victim.knockback._crash_depth)
		GameEvents.crash_hit.connect(on_crash)
		c[1].receive_hit(c[0], 10, Vector3.RIGHT)
		await _watch()
		GameEvents.crash_hit.disconnect(on_crash)
		_check(layers[0] == (3 if how == 1 else 1) and c_perks.triggers.has(&"crash_chain") == (how == 1), "撞倒一串、%s：傳到第 %d 層" % [_who_has()[how], layers[0]])


func _test_quake() -> void:
	await _new_match(6)
	var c := _gm.characters
	for how in 4:
		# 1 → 2 → 3 → 4 連撞；5 站在遠處，只有全場震飛會動到他。how 3：有牌但沒撞到人。
		var place: Dictionary[SlimeCharacter, Vector3] = {c[0]: Vector3(-7, 0, 0), c[1]: Vector3(-6, 0, 0), c[2]: Vector3(-3.9, 0, 0), c[3]: Vector3(-1.8, 0, 0), c[4]: Vector3(0.3, 0, 0), c[5]: Vector3(0, 0, 4)}
		if how == 3:
			place[c[4]] = Vector3(0, 0, -5)
			place[c[3]] = Vector3(-6, 0, 4)
			place[c[2]] = Vector3(-6, 0, -4)
		_setup(c[0], [&"crash_quake"] if how in [1, 3] else [], place)
		if how == 2:
			c[1].perks.add(&"crash_quake")
		c[1].receive_hit(c[0], 10, Vector3.RIGHT)
		var seen := await _watch()
		var moved: float = seen["flown"][c[5]]
		var stun: float = seen["stun"][c[5]]
		if how == 1:
			_check(absf(moved - 3.0) < 0.2 and absf(stun - 0.8) < 0.05 and _lost(c[5]) == 0, "全場震飛、撞到人：遠處的人飛 %.1f 公尺、暈 %.2f 秒、不扣血" % [moved, stun])
			_check(seen["flown"][c[0]] < 0.1 and _lost(c[0]) == 0, "全場震飛：自己不動")
			_check(c.slice(1).all(func(foe: SlimeCharacter) -> bool: return seen["stun"][foe] > 0.7), "全場震飛：每個對手都暈")
		else:
			_check(moved < 0.1 and stun == 0.0, "全場震飛、%s：遠處的人沒事" % ("沒撞到人" if how == 3 else _who_has()[how]))


# ---------- 規矩 ----------

func _test_credit() -> void:
	await _new_match(6)
	var c := _gm.characters
	_setup(c[0], [&"wall_hurt", &"wall_blast"], {c[0]: Vector3(-3, 0, 0), c[1]: Vector3(5.5, 0, 0), c[2]: Vector3(6.2, 0, 2.2)})
	c[1].health.hp = 20
	c[2].health.hp = 25
	c[1].receive_hit(c[0], 1, Vector3.RIGHT)
	await _watch()
	_check(not c[1].is_alive() and not c[2].is_alive() and c[0].takedowns == 2, "撞牆扣死、被炸死都算出手的人打倒的（%d）；撞死了照樣炸" % c[0].takedowns)
	_setup(c[0], [&"crash_hurt"], {c[0]: Vector3(-7, 0, 0), c[3]: Vector3(-6, 0, 0), c[4]: Vector3(-3.6, 0, 0)})
	c[4].health.hp = Cfg.data.exp_crash_damage + 5
	c[3].receive_hit(c[0], 1, Vector3.RIGHT)
	await _watch()
	_check(not c[4].is_alive() and c[0].takedowns == 3, "撞人多扣的血扣死：算出手的人打倒的")
	c[0].perks._quake(Vector3.ZERO)
	_check(c[5].ring_out_killer() == c[0], "全場震飛：掉進洞、出圈算出手的人的")
	await _watch()


func _test_allies() -> void:
	await _new_match(4, true)
	var c := _gm.characters
	# 對手拿牌把玩家砸上牆，旁邊是他的同伴。
	_setup(c[1], ALL, {c[0]: Vector3(5.5, 0, 0), c[1]: Vector3(-3, 0, 0), c[2]: Vector3(6.2, 0, 2.2), c[3]: Vector3(6.2, 0, -2.2)})
	c[0].receive_hit(c[1], 10, Vector3.RIGHT)
	await _watch()
	_check(_lost(c[2]) == 0 and _lost(c[3]) == 0 and _lost(c[0]) == 10 + 30 * c[1].perks.triggers.get(&"wall_hurt", 0) and _lost(c[0]) >= 40, "同隊：炸不到、撞不到自己人，玩家照扣")
	c[1].perks._quake(Vector3.ZERO)
	_check(c[0].state == SlimeCharacter.State.KNOCKBACK and c[2].state == SlimeCharacter.State.FREE and c[3].state == SlimeCharacter.State.FREE, "同隊：全場震飛只震玩家")
	await _watch()
	# 玩家砸飛的人炸到他的同伴。
	_setup(c[0], [&"wall_blast"], {c[0]: Vector3(-3, 0, 0), c[1]: Vector3(5.5, 0, 0), c[2]: Vector3(6.2, 0, 2.2)})
	c[1].receive_hit(c[0], 10, Vector3.RIGHT)
	await _watch()
	_check(_lost(c[2]) == 30, "玩家砸飛的人炸得到他的同伴")


## 真的跳斬砸中人：有撞人派的牌，砸飛的方向往旁邊的對手偏；沒有就不變。
func _test_aim() -> void:
	await _new_match(3)
	var c := _gm.characters
	for cards: Array in [[], [&"wall_hurt"], [&"crash_hurt"]]:
		_setup(c[0], cards, {c[0]: Vector3(-4, 0, 0), c[1]: Vector3(-2, 0, 0), c[2]: Vector3(1, 0, 3)})
		var hit := DamageSystem.circle_attack(c[0], Vector3(-3, 0, 0), 1.8, 10)
		c[0].perks.on_landed(Vector3(-3, 0, 0), hit.victims)
		var wanted := Vector3(1, 0, 1).normalized() if &"crash_hurt" in cards else Vector3.RIGHT
		_check(c[1].knockback.heading().is_equal_approx(wanted), "砸飛的方向：%s" % [cards])
		await _watch()


## 三張會轉向的牌：往最近的對手偏，最多 60 度；沒牌方向不變；從牆上彈開不會又轉回牆裡。
func _test_steer() -> void:
	await _new_match(4)
	var c := _gm.characters
	_setup(c[0], [], {c[0]: Vector3(-6, 0, 0), c[1]: Vector3(0, 0, 0), c[2]: Vector3(2, 0, 2), c[3]: Vector3(-3, 0, 3)})
	var perks := c[0].perks
	var none: Array[SlimeCharacter] = []
	_check(perks.wall_bounce_direction(c[1], Vector3.RIGHT, Vector3.RIGHT) == Vector3.RIGHT and perks.crash_direction(c[1], Vector3.RIGHT, none) == Vector3.RIGHT and perks.crash_push(c[3], c[1], Vector3.RIGHT) == Vector3.RIGHT, "轉向：沒牌方向一點都沒變")
	for id: StringName in [&"wall_triple", &"crash_far", &"crash_chain"]:
		perks.add(id)
	var want := Vector3(1, 0, 1).normalized()
	_check(perks.wall_bounce_direction(c[1], Vector3.RIGHT, Vector3.RIGHT).is_equal_approx(want) and perks.crash_direction(c[1], Vector3.RIGHT, none).is_equal_approx(want) and perks.crash_push(c[3], c[1], Vector3.RIGHT).is_equal_approx(want), "轉向：有牌往最近的對手")
	c[3].global_position = Vector3(-1, 0, 0.2)
	c[2].global_position = Vector3(-3, 0, 0.5)
	var turned := perks.crash_direction(c[1], Vector3.RIGHT, none)
	_check(absf(rad_to_deg(turned.angle_to(Vector3.RIGHT)) - 60.0) < 0.5, "轉向：對手在背後，最多偏 60 度")
	_check(perks.wall_bounce_direction(c[1], Vector3.RIGHT, Vector3(1, 0, -1).normalized()) == Vector3.RIGHT, "轉向：會轉回牆裡就不轉")


## 每兩張、八張一起拿，擠成一團亂打：不出錯、會停、連鎖有上限、定格不會疊到停住。
func _test_everything() -> void:
	await _new_match(8)
	var c := _gm.characters
	var sets: Array = [ALL]
	for i in ALL.size():
		for j in range(i + 1, ALL.size()):
			sets.append([ALL[i], ALL[j]])
	seed(5)
	var worst_blasts := 0
	var worst_frozen := 0.0
	for round_ in 60:
		var cards: Array = ALL if round_ >= sets.size() else sets[round_]
		var place: Dictionary[SlimeCharacter, Vector3] = {c[0]: Vector3(4.2, 0, 0)}
		for i in range(1, 8):
			place[c[i]] = Vector3(5.8 + 0.4 * (i % 2), 0, 0).rotated(Vector3.UP, (i - 4) * 0.26)
		_setup(c[0], cards, place)
		var hit := DamageSystem.circle_attack(c[0], Vector3(5.0, 0, randf_range(-2.0, 2.0)), 1.8, 10)
		c[0].perks.on_landed(Vector3.ZERO, hit.victims)
		var cast: RefCounted = c[0].perks._casts.get(hit.victims[0]) if not hit.victims.is_empty() else null
		var seen := await _watch()
		if cast != null:
			worst_blasts = maxi(worst_blasts, cast.blasts)
		worst_frozen = maxf(worst_frozen, seen["frozen"].values().max())
		_check(_lost(c[0]) == 0, "第 %d 組 %s：自己沒受傷" % [round_ + 1, cards if cards.size() < 8 else "八張"])
	_check(worst_blasts >= 2 and worst_blasts <= Perks.BLASTS_PER_CAST, "一次出手最多炸 %d 次（看到最多 %d 次）" % [Perks.BLASTS_PER_CAST, worst_blasts])
	_check(worst_frozen < 0.7, "一個人整段最多被定格 %.2f 秒" % worst_frozen)
	# 貼著牆擠成一團、直接叫爆炸：到上限就停。
	await get_tree().create_timer(2.0).timeout
	_check(get_tree().get_nodes_in_group(SlimeCharacter.GROUP).size() == 8 and _leftovers() == 0, "特效都收乾淨了（剩 %d）" % _leftovers())


func _leftovers() -> int:
	return _gm.get_children().filter(func(node: Node) -> bool: return node.get_script() in [Perks.PerkVfx, Perks.PerkVfx.PerkStars]).size()


func _test_no_leftover() -> void:
	_gm.player.perks.clear()
	_gm.player.perks.add(&"wall_hurt")
	_gm.player.perks.add(&"risk_giant")
	_gm.player.perks.add(&"combo_quick")
	await _new_match(3)
	_check(_gm.characters.all(func(character: SlimeCharacter) -> bool: return character.perks.owned.is_empty() and character.perks._casts.is_empty()), "下一場：牌與連鎖的紀錄都是空的")
	var fresh := _gm.player.stats
	_check(fresh.slash_radius == Cfg.data.slash_radius and fresh.slash_charges == Cfg.data.exp_slash_charges and fresh.slash_charge_time == Cfg.data.slash_charge_time(), "下一場：圈、存幾跳、回多快都是原本的")
	var foe := _gm.characters[1]
	_setup(_gm.player, [], {_gm.player: Vector3(-3, 0, 0), foe: Vector3(5, 0, 0)})
	foe.receive_hit(_gm.player, 10, Vector3.RIGHT)
	await _watch()
	_check(_lost(foe) == 10, "下一場：撞牆沒有多扣")


# ---------- 連跳、陷阱、玩命 ----------

## 互相打架的牌：手上有一邊，選牌與商人都抽不到另一邊；商人同一次擺的兩張也不會打架。
func _test_clash() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var hands: Array = [[&"combo_store"], [&"combo_four"], [&"risk_giant"], []]
	var bans: Array = [[&"risk_giant"], [&"risk_giant"], [&"combo_store", &"combo_four"], []]
	var clean := true
	var seen: Dictionary[StringName, bool] = {}
	for h in hands.size():
		var owned: Array[StringName] = []
		owned.assign(hands[h])
		var banned: Array = bans[h]
		for i in 600:
			var offer := RunData.draw_offer(rng, owned, i % 2 == 0)
			var shop := RunData.draw_shop_cards(rng, owned)
			clean = clean and not offer.any(func(id: StringName) -> bool: return id in banned) and not shop.any(func(id: StringName) -> bool: return id in banned)
			clean = clean and not (&"risk_giant" in offer and (&"combo_store" in offer or &"combo_four" in offer))
			clean = clean and not (&"risk_giant" in shop and (&"combo_store" in shop or &"combo_four" in shop))
			for id in offer + shop:
				seen[id] = true
	_check(clean, "超大一跳跟多存一跳、存四跳：手上有一邊就抽不到另一邊，同一次也不會一起擺出來")
	_check(NEW.all(func(id: StringName) -> bool: return seen.has(id)), "十二張新牌都抽得到")


## 改跳斬本身的四張：只改拿牌的人，拿掉就改回來。
func _test_stat_cards() -> void:
	await _new_match(3)
	var own := _gm.player
	var foe := _gm.characters[1]
	var base := [own.stats.slash_charges, own.stats.slash_charge_time, own.stats.slash_radius]
	var rows: Dictionary[String, Array] = {}
	for cards: Array in [[], [&"combo_quick"], [&"combo_store"], [&"combo_four"], [&"combo_store", &"combo_four"], [&"risk_giant"], [&"combo_quick", &"risk_giant"], []]:
		_setup(own, cards, {own: Vector3(-3, 0, 0), foe: Vector3(3, 0, 0)})
		rows[str(cards)] = [own.stats.slash_charges, roundi(own.stats.slash_charge_time / base[1] * 100.0), roundi(own.stats.slash_radius / base[2] * 100.0), own.slash.charges()]
		_check([foe.stats.slash_charges, foe.stats.slash_charge_time, foe.stats.slash_radius] == base, "%s：對手的跳斬沒變" % [cards])
	var want := {
		"[]": [base[0], 100, 100, base[0]], str([&"combo_quick"]): [base[0], 65, 100, base[0]], str([&"combo_store"]): [base[0] + 1, 100, 100, base[0] + 1],
		str([&"combo_four"]): [4, 100, 100, 4], str([&"combo_store", &"combo_four"]): [5, 100, 100, 5], str([&"risk_giant"]): [1, 100, 135, 1],
		str([&"combo_quick", &"risk_giant"]): [1, 65, 135, 1],
	}
	for key: String in want:
		_check(rows[key] == want[key], "%s：存幾跳、回多快（％）、圈多大（％）、手上幾格 %s" % [key, rows[key]])
	# 真的跳：超大一跳砸得到 2.5 公尺外的人，沒牌砸不到；回得更快真的比較快回來。
	for giant in [false, true]:
		_setup(own, [&"risk_giant"] if giant else [], {own: Vector3(-3, 0, 0), foe: Vector3(-0.2, 0, 0)})
		own.slash.cooldown_left = 0.0
		own.slash.release_toward(Vector3(0.3, 0, 0))
		await _until(func() -> bool: return own.state == SlimeCharacter.State.RECOVERY or own.state == SlimeCharacter.State.FREE)
		await get_tree().process_frame
		_check((_lost(foe) > 0) == giant, "超大一跳、%s：2.5 公尺外的人%s" % ["有拿" if giant else "沒拿", "被砸到" if giant else "沒事"])
		await _watch()
	# 砸中人：沒牌的那一格馬上還回來，超大一跳不還。
	for giant in [false, true]:
		_setup(own, [&"risk_giant"] if giant else [], {own: Vector3(-3, 0, 0), foe: Vector3(-2, 0, 0)})
		own.slash.cooldown_left = 0.0
		own.slash.release_toward(Vector3(0.6, 0, 0))
		await _until(func() -> bool: return own.state == SlimeCharacter.State.RECOVERY or own.state == SlimeCharacter.State.FREE)
		await get_tree().process_frame
		_check(_lost(foe) > 0 and (own.slash.cooldown_left > 0.0) == giant, "砸中人、%s：那一格%s（還要等 %.2f 秒）" % ["超大一跳" if giant else "沒牌", "不還" if giant else "還回來", own.slash.cooldown_left])
		await _watch()
	var waits: Array[float] = []
	for quick in [false, true]:
		_setup(own, [&"combo_quick"] if quick else [], {own: Vector3(-3, 0, 0), foe: Vector3(5, 0, 0)})
		own.slash.cooldown_left = 0.0
		own.slash.release_toward(Vector3(0.3, 0, 0))
		waits.append(own.slash.cooldown_left)
		await _until(func() -> bool: return own.state == SlimeCharacter.State.FREE)
	_check(is_equal_approx(waits[1], waits[0] * 0.65) and waits[0] > 0.0, "回得更快：用掉一格要等 %.2f 秒，沒牌 %.2f 秒" % [waits[1], waits[0]])


func _test_streak_and_pant() -> void:
	await _new_match(3)
	var c := _gm.characters
	var none: Array[SlimeCharacter] = []
	for how in 3:
		_setup(c[0], [&"combo_streak"] if how == 1 else [], {c[0]: Vector3(-5, 0, 0), c[1]: Vector3(0, 0, 0)})
		if how == 2:
			c[1].perks.add(&"combo_streak")
		var hurts: Array = []
		# 連砸五下、打空一下、再砸一下。
		for swing in 7:
			c[1].stand_at(Vector3.ZERO, Vector3.LEFT)
			c[1].invuln_left = 0.0
			var before := _lost(c[1])
			if swing == 5:
				c[0].perks.on_landed(Vector3(4, 0, 4), none)
				continue
			var hit := DamageSystem.circle_attack(c[0], Vector3(-0.5, 0, 0), 1.8, 50)
			c[0].perks.on_landed(Vector3(-0.5, 0, 0), hit.victims)
			hurts.append(_lost(c[1]) - before)
		_check(hurts == ([50, 65, 80, 95, 95, 50] if how == 1 else [50, 50, 50, 50, 50, 50]), "越砸越痛、%s：連砸五下、打空、再砸 %s" % [_who_has()[how], hurts])
		await _watch()
	for how in 3:
		_setup(c[0], [&"combo_four"] if how == 1 else [], {c[0]: Vector3(-5, 0, 0), c[1]: Vector3(0, 0, 0)})
		if how == 2:
			c[1].perks.add(&"combo_four")
		c[0].perks.on_landed(Vector3(-5, 0, 0), none)
		var stunned := snappedf(c[0].stun_left(), 0.05)
		_check(stunned == (0.5 if how == 1 else 0.0), "存四跳、%s：打空喘 %.2f 秒" % [_who_has()[how], stunned])
		await _watch()
	_setup(c[0], [&"combo_four"], {c[0]: Vector3(-1, 0, 0), c[1]: Vector3(0, 0, 0)})
	var landed := DamageSystem.circle_attack(c[0], Vector3(-0.5, 0, 0), 1.8, 50)
	c[0].perks.on_landed(Vector3(-0.5, 0, 0), landed.victims)
	_check(c[0].stun_left() == 0.0 and c[0].state == SlimeCharacter.State.FREE, "存四跳：有砸到人就不用喘")
	await _watch()


func _test_echo() -> void:
	await _new_match(4)
	var c := _gm.characters
	var none: Array[SlimeCharacter] = []
	var center := Vector3(-4, 0, 0)
	var spot := Vector3(-3.5, 0, 0)
	# 平常被砸一下飛多遠，拿來比。
	# 再震的圈是那一跳的七成（1.8 公尺的跳斬震 1.26 公尺）：c[3] 站在 2.1 公尺外，一樣大的圈震得到、七成的震不到。
	var edge := center + Vector3(0, 0, 2.1)
	# 砸中人的那一跳才震：這裡當成砸中了站在遠處的 c[2]（不真的扣他血）。
	var hit: Array[SlimeCharacter] = [c[2]]
	_setup(c[0], [], {c[0]: Vector3(0, 0, -6), c[1]: spot, c[2]: Vector3(0, 0, 5)})
	c[1].receive_hit(c[0], 25, Vector3.RIGHT)
	await _watch()
	var full := c[1].global_position.distance_to(spot)
	for how in 3:
		_setup(c[0], [&"trap_echo"] if how == 1 else [], {c[0]: Vector3(0, 0, -6), c[1]: spot, c[2]: Vector3(0, 0, 5), c[3]: edge})
		if how == 2:
			c[1].perks.add(&"trap_echo")
		c[0].slash.show_landing(1.8)
		c[0].perks.on_landed(center, hit)
		await get_tree().create_timer(0.8).timeout
		var early := _lost(c[1])
		await get_tree().create_timer(0.4).timeout
		await _watch()
		var row := [early, _lost(c[1]), _lost(c[2]), _lost(c[0]), _lost(c[3])]
		_check(row == ([0, 25, 0, 0, 0] if how == 1 else [0, 0, 0, 0, 0]), "再震一次、%s：0.8 秒還沒震，1 秒後圈裡的人扣 25，遠的、自己、站在七成圈外的不扣 %s" % [_who_has()[how], row])
		if how == 1:
			var moved := c[1].global_position.distance_to(spot)
			_check(absf(moved / full - 0.5) < 0.12, "再震一次：打飛的距離是平常的一半（%.1f、平常 %.1f 公尺）" % [moved, full])
	# 打空的那一跳不震。
	_setup(c[0], [&"trap_echo"], {c[0]: Vector3(0, 0, -6), c[1]: spot, c[2]: Vector3(0, 0, 5)})
	var echoed: int = c[0].perks.triggers.get(&"trap_echo", 0)
	c[0].slash.show_landing(1.8)
	c[0].perks.on_landed(center, none)
	await get_tree().create_timer(1.2).timeout
	_check(_lost(c[1]) == 0 and c[0].perks.triggers.get(&"trap_echo", 0) == echoed, "再震一次：打空的那一跳不震")
	# 震倒算我打倒的；我先倒下就不震了。
	_setup(c[0], [&"trap_echo"], {c[0]: Vector3(0, 0, -6), c[1]: spot, c[2]: Vector3(0, 0, 5)})
	c[1].health.hp = 20
	var downs := c[0].takedowns
	c[0].slash.show_landing(1.8)
	c[0].perks.on_landed(center, hit)
	await get_tree().create_timer(1.2).timeout
	_check(not c[1].is_alive() and c[0].takedowns == downs + 1, "再震一次：震倒算出手的人打倒的")
	c[2].perks.add(&"trap_echo")
	c[2].slash.show_landing(1.8)
	c[2].perks.on_landed(Vector3(0, 0, -6), [c[3]] as Array[SlimeCharacter])
	_take_down(c[2], c[0])
	await get_tree().create_timer(1.3).timeout
	_check(_lost(c[0]) == 0, "再震一次：放的人先倒下就不震了")


func _test_pull() -> void:
	await _new_match(4)
	var c := _gm.characters
	for how in 4:
		# how 3：有牌但有砸到人，不吸。
		_setup(c[0], [&"trap_pull"] if how in [1, 3] else [], {c[0]: Vector3(0, 0, -3), c[1]: Vector3(3, 0, 0), c[2]: Vector3(0, 0, 6), c[3]: Vector3(-0.8, 0, 0)})
		if how == 2:
			c[1].perks.add(&"trap_pull")
		var hit: Array[SlimeCharacter] = []
		if how == 3:
			hit.append(c[2])
		c[0].perks.on_landed(Vector3.ZERO, hit)
		await get_tree().create_timer(0.35).timeout
		var early := c[1].flat_distance_to(Vector3.ZERO)
		await get_tree().create_timer(0.3).timeout
		var credit := c[1].ring_out_killer()
		await _watch()
		var row := [roundi(early * 10.0), roundi(c[1].flat_distance_to(Vector3.ZERO) * 10.0), roundi(c[2].flat_distance_to(Vector3.ZERO) * 10.0), roundi(c[3].flat_distance_to(Vector3.ZERO) * 10.0), _lost(c[1])]
		var what: String = "有砸到人" if how == 3 else _who_has()[how]
		# 拉完落地會跟旁邊的人互相擠開一點，所以腳邊算 1.1～1.4 公尺。
		if how == 1 and row[1] >= 11 and row[1] <= 14:
			row[1] = 12
		_check(row == ([30, 12, 60, 8, 0] if how == 1 else [30, 30, 60, 8, 0]), "吸過來、%s：0.35 秒還沒吸；4 公尺內的拉到腳邊、遠的與已經很近的不動、不扣血（離落點幾公寸）%s" % [what, row])
		_check((credit == c[0]) == (how == 1), "吸過來、%s：被拉的時候掉進洞、出圈算誰的" % what)


## 真的跳一下：留個假人、一路放火都是起跳、落地那一刻發動。
func _test_jump_cards() -> void:
	await _new_match(3)
	var own := _gm.player
	var foe := _gm.characters[1]
	var from := Vector3(-3, 0, 0)
	for how in 3:
		_setup(own, [&"trap_decoy", &"trap_fire"] if how == 1 else [], {own: from, foe: Vector3(0, 0, 6)})
		if how == 2:
			foe.perks.add(&"trap_decoy")
			foe.perks.add(&"trap_fire")
		own.slash.cooldown_left = 0.0
		own.slash.release_toward(Vector3(4, 0, 0))
		await get_tree().process_frame
		_check((own.lure_point == from) == (how == 1) and foe.lure_point == Vector3.INF and _decoys() == int(how == 1), "留個假人、%s：起跳點有沒有假人（%d 個）" % [_who_has()[how], _decoys()])
		_check(_fires().is_empty(), "一路放火：還沒落地不燒")
		await _until(func() -> bool: return own.state == SlimeCharacter.State.FREE)
		var fires := _fires()
		_check(fires.size() == (3 if how == 1 else 0) and fires.all(func(fire) -> bool: return fire.by == own and fire.spares_owner and fire.damage == 8 and fire.tick == 0.5 and fire.global_position.x <= 1.01), "一路放火、%s：跳 4 公尺放 %d 片，都在跳過的路上、算自己的" % [_who_has()[how], fires.size()])
		_check((own.lure_point == from) == (how == 1), "留個假人：自己落地不會砸碎自己的假人")
		await get_tree().create_timer(3.6).timeout
		_check(own.lure_point == Vector3.INF and _decoys() == 0 and _fires().is_empty(), "%s：假人 1 秒、火 3 秒後都不見了" % _who_has()[how])
	# 對手砸在假人上就碎。
	_setup(own, [&"trap_decoy"], {own: from, foe: Vector3(0, 0, 6)})
	own.slash.cooldown_left = 0.0
	own.slash.release_toward(Vector3(4, 0, 0))
	await _until(func() -> bool: return own.state == SlimeCharacter.State.FREE)
	foe.slash.show_landing(1.8)
	own.perks._on_any_slash_landed(foe, Vector3(4, 0, 4), [], 0)
	_check(own.lure_point == from, "留個假人：對手砸在別的地方，假人還在")
	own.perks._on_any_slash_landed(foe, from + Vector3(0.6, 0, 0.4), [], 0)
	await get_tree().process_frame
	_check(own.lure_point == Vector3.INF and _decoys() == 0 and own.perks.triggers.get(&"trap_decoy_hit", 0) == 1, "留個假人：對手砸在假人上，假人碎掉")
	# 原地跳：不留假人、不放火。
	_setup(own, [&"trap_decoy", &"trap_fire"], {own: from, foe: Vector3(0, 0, 6)})
	own.slash.cooldown_left = 0.0
	own.slash.release_toward(Vector3(0.4, 0, 0))
	await _until(func() -> bool: return own.state == SlimeCharacter.State.FREE)
	_check(own.lure_point == Vector3.INF and _decoys() == 0 and _fires().is_empty(), "原地跳：不留假人、不放火")


func _decoys() -> int:
	return _gm.get_children().filter(func(node: Node) -> bool: return node.get_script() == Perks.PerkVfx and node == _gm.player.perks._decoy).size()


func _fires() -> Array:
	return get_tree().get_nodes_in_group(Perks.FirePatch.GROUP).filter(func(fire) -> bool: return fire.is_burning())


func _test_fire() -> void:
	await _new_match(4, true)
	var c := _gm.characters
	var none: Array[SlimeCharacter] = []
	# 玩家放火：對手站在火上被燒，玩家自己站在火上沒事。
	_setup(c[0], [&"trap_fire"], {c[0]: Vector3(-4, 0, 0), c[1]: Vector3(-1, 0, 0), c[2]: Vector3(0, 0, 6)})
	c[0].perks.on_takeoff(Vector3(-4, 0, 0), Vector3(2, 0, 0))
	c[0].perks.on_landed(Vector3(2, 0, 0), none)
	_check(_fires().size() == 5, "一路放火：跳 6 公尺放 5 片（%d）" % _fires().size())
	c[1].health.hp = 40
	var downs := c[0].takedowns
	await get_tree().create_timer(3.6).timeout
	_check(_lost(c[0]) == 0 and _lost(c[2]) == 0, "一路放火：放火的人自己站在火上不扣，沒踩到的也不扣")
	_check(not c[1].is_alive() and c[0].takedowns == downs + 1, "一路放火：站在火上 3 秒至少扣 40（每 0.5 秒 8），燒倒算放火的人打倒的")
	# 對手放火：他的同伴踩了沒事，玩家踩了會扣。
	_setup(c[2], [&"trap_fire"], {c[2]: Vector3(-4, 0, 0), c[0]: Vector3(-1, 0, 0), c[3]: Vector3(0.5, 0, 0)})
	c[2].perks.on_takeoff(Vector3(-4, 0, 0), Vector3(2, 0, 0))
	c[2].perks.on_landed(Vector3(2, 0, 0), none)
	await get_tree().create_timer(3.6).timeout
	_check(_lost(c[0]) >= 40 and _lost(c[3]) == 0 and _lost(c[2]) == 0, "對手放火：玩家踩了扣 %d，他的同伴不扣" % _lost(c[0]))


func _test_heals() -> void:
	await _new_match(6)
	var c := _gm.characters
	var none: Array[SlimeCharacter] = []
	var gained: Array = []
	for how in 3:
		_setup(c[0], [&"risk_feast"] if how == 1 else [], {c[0]: Vector3(-3, 0, 0), c[1 + how]: Vector3(0, 0, 0)})
		if how == 2:
			c[1 + how].perks.add(&"risk_feast")
		c[0].health.hp = 500
		_take_down(c[1 + how], c[0])
		gained.append(c[0].health.hp - 500)
	_check(gained == [0, 15, 0], "打倒回血：沒牌／自己拿／被打倒的人拿 %s" % [gained])
	# 圈縮到一半大：6 公尺外是圈外。
	_gm.safe_zone.hold_at(0.5)
	gained.clear()
	for how in 5:
		# 0 沒牌圈外砸中、1 有牌圈外砸中、2 有牌圈內砸中、3 有牌圈外打空、4 對手拿
		var at := Vector3(1, 0, 0) if how == 2 else Vector3(6, 0, 0)
		_setup(c[0], [&"risk_outside"] if how in [1, 2, 3] else [], {c[0]: at, c[4]: at + Vector3(0.6, 0, 0)})
		if how == 4:
			c[4].perks.add(&"risk_outside")
		c[0].health.hp = 500
		var hit := DamageSystem.circle_attack(c[0], at, 1.8, 10)
		c[0].perks.on_landed(at, none if how == 3 else hit.victims)
		gained.append(c[0].health.hp - 500)
		await _watch()
	_check(_gm.safe_zone.is_inside(Vector3(1, 0, 0)) and not _gm.safe_zone.is_inside(Vector3(6, 0, 0)) and gained == [0, 15, 0, 0, 0], "圈外回血：沒牌／圈外砸中／圈內砸中／圈外打空／對手拿 %s" % [gained])
	c[0].health.hp = 995
	c[0].perks.add(&"risk_feast")
	_take_down(c[5], c[0])
	_check(c[0].health.hp == 1000, "回血不會超過上限")
	await get_tree().create_timer(0.5).timeout


func _test_last() -> void:
	await _new_match(6)
	var c := _gm.characters
	# 拿牌的是對手（一個一個換人，倒了不會讓這一場結束），打他的是玩家，站在 1.5 公尺外；c[5] 站遠處。
	for how in 3:
		var holder := c[1 + how]
		_setup(holder, [&"risk_last"] if how == 1 else [], {holder: Vector3.ZERO, c[0]: Vector3(1.5, 0, 0), c[5]: Vector3(0, 0, 6)})
		if how == 2:
			c[0].perks.add(&"risk_last")
		holder.health.hp = 30
		var lethal := holder.receive_hit(c[0], 10, Vector3.LEFT)
		await _watch()
		holder.stand_at(Vector3.ZERO, Vector3.RIGHT)
		_check(not lethal and holder.health.hp == 20 and holder.perks.triggers.get(&"risk_last", 0) == 0, "擋下致命一擊、%s：打不倒人的那一下照扣，牌沒用掉" % _who_has()[how])
		lethal = holder.receive_hit(c[0], 50, Vector3.LEFT)
		var saved := how == 1
		_check(lethal != saved and holder.is_alive() == saved and holder.health.hp == (20 if saved else 0), "擋下致命一擊、%s：會倒下的那一下%s" % [_who_has()[how], "不算，血沒扣" if saved else "照樣倒下"])
		if saved:
			_check(holder.state == SlimeCharacter.State.FREE and c[0].state == SlimeCharacter.State.KNOCKBACK and c[5].state == SlimeCharacter.State.FREE and c[0].ring_out_killer() == holder, "擋下致命一擊：自己沒被打飛，旁邊的人被震開，遠的不動")
			var seen := await _watch()
			_check(seen["flown"][c[0]] > 2.5 and _lost(c[0]) == 0, "擋下致命一擊：旁邊的人震開 %.1f 公尺、不扣血" % seen["flown"][c[0]])
			holder.health.hp = 20
			lethal = holder.receive_light_hit(c[5], 20, Vector3.LEFT)
			_check(lethal and not holder.is_alive(), "擋下致命一擊：一場只擋一次，第二下就倒")
		await _watch()
	_setup(c[4], [&"risk_last"], {c[4]: Vector3.ZERO})
	c[4].health.hp = 20
	c[4].die_in_zone()
	_check(not c[4].is_alive() and c[4].perks.triggers.get(&"risk_last", 0) == 0, "擋下致命一擊：毒圈不擋")


## 十二張新牌配舊的八張一起拿（超大一跳跟存幾跳的不能一起，分兩組），擠成一團真的跳：不出錯、會停、特效收乾淨。
func _test_new_together() -> void:
	await _new_match(8)
	var c := _gm.characters
	var no_giant: Array = (Array(ALL) + Array(NEW)).filter(func(id: StringName) -> bool: return id != &"risk_giant")
	var with_giant: Array = (Array(ALL) + Array(NEW)).filter(func(id: StringName) -> bool: return not id in [&"combo_store", &"combo_four"])
	seed(9)
	for round_ in 6:
		var cards: Array = no_giant if round_ % 2 == 0 else with_giant
		var place: Dictionary[SlimeCharacter, Vector3] = {c[0]: Vector3(0, 0, 0)}
		for i in range(1, 8):
			place[c[i]] = Vector3(5.2 + 0.5 * (i % 2), 0, 0).rotated(Vector3.UP, (i - 4) * 0.3)
		_setup(c[0], cards, place)
		# 先在人堆前面打空一下（吸過來、喘、再震一次、假人、火），再往被吸過來的人堆砸一下，再砸一下。
		for jump: Vector3 in [Vector3(2.0, 0, 0), Vector3(2.0, 0, randf_range(-0.5, 0.5)), Vector3(3.0, 0, randf_range(-1.0, 1.0))]:
			c[0].stand_at(Vector3.ZERO, Vector3.RIGHT)
			c[0].invuln_left = 0.0
			c[0].slash.cooldown_left = 0.0
			_check(c[0].slash.release_toward(jump), "第 %d 組：跳得出去" % (round_ + 1))
			await _until(func() -> bool: return c[0].state != SlimeCharacter.State.WINDUP and c[0].state != SlimeCharacter.State.AIRBORNE)
			await get_tree().create_timer(1.3).timeout
		await _watch()
		_check(_lost(c[0]) == 0 and c[0].is_alive(), "第 %d 組：自己沒受傷" % (round_ + 1))
	var used := c[0].perks.triggers
	_check(used.get(&"trap_echo", 0) >= 1 and used.get(&"trap_pull", 0) >= 1 and used.get(&"trap_fire", 0) >= 1 and used.get(&"trap_decoy", 0) >= 1 and used.get(&"combo_streak", 0) + used.get(&"combo_four", 0) >= 1, "一起拿：陷阱派四張與連跳派都有發動 %s" % used)
	await get_tree().create_timer(4.0).timeout
	_check(_leftovers() == 0 and _fires().is_empty() and c[0].lure_point == Vector3.INF, "新牌的特效、火、假人都收乾淨了（剩 %d）" % _leftovers())


# ---------- 拍照 ----------

func _shoot_all() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	var rules := _rules(6)
	rules.classic_pickups = false
	_gm = await _open_match(rules)
	await get_tree().create_timer(2.5).timeout
	var c := _gm.characters
	for id in ALL:
		var wall := String(id).begins_with("wall")
		var place: Dictionary[SlimeCharacter, Vector3] = {c[0]: Vector3(1.5, 0, 0.5), c[1]: Vector3(5, 0, 0), c[2]: Vector3(6.2, 0, 2.4), c[3]: Vector3(0, 0, -3), c[4]: Vector3(-3, 0, 3), c[5]: Vector3(3, 0, 5)}
		if not wall:
			place = {c[0]: Vector3(-5.5, 0, 0.8), c[1]: Vector3(-4.5, 0, 0), c[2]: Vector3(-2.4, 0, 0), c[3]: Vector3(-0.3, 0, 0), c[4]: Vector3(1.8, 0, 0), c[5]: Vector3(-1, 0, 4)}
		if id == &"wall_daze":
			place[c[1]] = Vector3(4.5, 0, 2.5)
			place[c[2]] = Vector3(2, 0, -4)
		_setup(c[0], [id], place)
		_gm.camera_rig.snap_to_target()
		await get_tree().create_timer(0.5).timeout
		# 旁邊放一個對手的紅色落點，看特效有沒有蓋住它。暈的那張要等久一點才拍，不放（會先砸下來）。
		if id != &"wall_daze":
			c[5].slash._start_cast(Vector3(5.6, 0, 1.2) if wall else Vector3(-0.4, 0, 1.2))
		await get_tree().create_timer(0.12).timeout
		var shown: Array[bool] = [false]
		var note := func(_a: Variant = null, _b: Variant = null, _c: Variant = null, _d: Variant = null) -> void: shown[0] = true
		var wanted := 2 if id == &"crash_chain" else 1
		var hits: Array[int] = [0]
		var on_crash := func(_f: SlimeCharacter, _v: SlimeCharacter, _by: SlimeCharacter, _l: bool) -> void:
			hits[0] += 1
			if hits[0] >= wanted:
				note.call()
		if wall:
			GameEvents.wall_bounced.connect(note, CONNECT_ONE_SHOT)
		GameEvents.crash_hit.connect(on_crash)
		c[1].receive_hit(c[0], 1, Vector3.RIGHT)
		await _until(func() -> bool: return shown[0], 5.0)
		await get_tree().create_timer(0.7 if id == &"wall_daze" else 0.13).timeout
		await DrawnFrame.wait(get_tree())
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(SHOT_DIR + id + ".png"))
		GameEvents.crash_hit.disconnect(on_crash)
		await _watch()
		await get_tree().create_timer(1.0).timeout
