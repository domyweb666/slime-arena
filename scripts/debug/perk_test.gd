extends "res://scripts/debug/run_test.gd"
## 八張牌的測試（正常遊玩不會載入）：每張牌有拿、沒拿、對手拿，全部一起拿，連鎖的上限，算誰打倒的，同隊不誤傷，下一場不殘留。
## 開場景、擺位置那些工具沿用 run_test.gd，所以旗標也一樣。
## 用法：godot --headless --fixed-fps 60 --path . res://scenes/debug/PerkTest.tscn -- --autotest-run
## 不加 --headless、後面加 --perk-shots：每張牌拍一張到 .autotest/perks/。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const SHOTS_FLAG := "--perk-shots"
const SHOT_DIR := "res://.autotest/perks/"
const ALL: Array[StringName] = [&"wall_hurt", &"wall_daze", &"wall_blast", &"wall_triple", &"crash_hurt", &"crash_far", &"crash_chain", &"crash_quake"]
const FAR := Vector3(0, 0, -7)

var _gm: GameManager


func _run() -> void:
	_check(RunProgress.path_for_run() == RunProgress.TEST_PATH, "測試用另一個存檔")
	_check(RunData.open_perks([]).map(func(entry: Dictionary) -> StringName: return entry["id"]) == Array(ALL), "做好的牌都測到")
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
		character.perks.owned.clear()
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
	_gm.player.perks.owned.clear()
	_gm.player.perks.add(&"wall_hurt")
	await _new_match(3)
	_check(_gm.characters.all(func(character: SlimeCharacter) -> bool: return character.perks.owned.is_empty() and character.perks._casts.is_empty()), "下一場：牌與連鎖的紀錄都是空的")
	var foe := _gm.characters[1]
	_setup(_gm.player, [], {_gm.player: Vector3(-3, 0, 0), foe: Vector3(5, 0, 0)})
	foe.receive_hit(_gm.player, 10, Vector3.RIGHT)
	await _watch()
	_check(_lost(foe) == 10, "下一場：撞牆沒有多扣")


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
