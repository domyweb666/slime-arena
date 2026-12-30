extends "res://scripts/debug/run_test.gd"
## 跳斬的強化（五本技能書）的測試（正常遊玩不會載入）：資料、沒帶時跟原本一樣、五個強化各自的效果、
## 致命對小兵與對頭目、選強化那一頁、帶進下一站、地上不會有書。
## 開場景、擺位置那些工具沿用 run_test.gd，所以旗標也一樣。
## 用法：godot --headless --fixed-fps 60 --path . res://scenes/debug/BoonTest.tscn -- --autotest-run

const RUN := "res://scenes/main/Run.tscn"
const ALL: Array[StringName] = [&"boon_instant", &"boon_double", &"boon_shock", &"boon_lethal", &"boon_chain"]
const FAR := Vector3(0, 0, -6.5)
const Book := SkillBook.Type

var _gm: GameManager
var _me: SlimeCharacter


func _run() -> void:
	_check(RunProgress.path_for_run() == RunProgress.TEST_PATH, "測試用另一個存檔")
	_test_table()
	await _test_none()
	await _test_instant()
	await _test_double()
	await _test_shock()
	await _test_lethal_small()
	await _test_lethal_big()
	await _test_lethal_mixed()
	await _test_chain()
	await _test_page()
	_clean()
	print("[boontest] ===== 通過 %d 項，失敗 %d 項 =====" % [_passes, _failures.size()])
	for failure in _failures:
		print("[boontest] 失敗：%s" % failure)
	get_tree().quit(1 if not _failures.is_empty() else 0)


# ---------- 工具 ----------

## 開一場五個人的，玩家帶 boon（空的就不帶），其他人站遠、血 1000、電腦關掉。
func _new_match(boon: StringName) -> void:
	_gm = await _open_match(_rules(5))
	_me = _gm.player
	_me.controls_locked = false
	_me.invuln_left = 0.0
	var spare := 0
	for foe in _gm.characters.slice(1):
		foe.stand_at(FAR + Vector3(1.7 * spare - 2.5, 0, 0), Vector3.ZERO)
		foe.health.setup(1000)
		foe.invuln_left = 0.0
		spare += 1
	_me.stand_at(Vector3(-3, 0, 2), Vector3.ZERO)
	Boons.apply(_me, boon)
	await get_tree().process_frame


## 玩家往 offset 跳，等到落地、站穩。
func _jump(offset: Vector3) -> void:
	_me.invuln_left = 0.0
	if not _me.slash.release_toward(offset):
		_check(false, "跳不出去（狀態 %d，還要等 %.2f 秒）" % [_me.state, _me.slash.ready_in()])
		return
	await _land()


func _land() -> void:
	await _until(func() -> bool: return _me.state == SlimeCharacter.State.FREE or not _me.is_alive(), 5.0)
	await get_tree().process_frame


## 玩家往 offset 跳去砸 who：等 who 被砸飛、落地、暈完，回傳他最久暈幾秒（沒砸到回傳 -1）。
func _jump_on(who: SlimeCharacter, offset: Vector3) -> float:
	_me.invuln_left = 0.0
	if not _me.slash.release_toward(offset):
		_check(false, "跳不出去（狀態 %d，還要等 %.2f 秒）" % [_me.state, _me.slash.ready_in()])
		return -1.0
	var longest := -1.0
	for frame in 900:
		await get_tree().process_frame
		var flying := who.state in [SlimeCharacter.State.KNOCKBACK, SlimeCharacter.State.STUNNED]
		if flying:
			longest = maxf(longest, who.stun_left())
		elif longest >= 0.0 or (frame > 120 and _me.state == SlimeCharacter.State.FREE):
			break
	await _land()
	return longest


func _lost(who: SlimeCharacter) -> int:
	return who.health.max_hp - who.health.hp


func _books() -> Array[SkillBook.Type]:
	return _me.inventory.list()


# ---------- 資料 ----------

func _test_table() -> void:
	var ids: Array = RunData.BOONS.map(func(entry: Dictionary) -> StringName: return entry["id"])
	_check(ids == Array(ALL), "強化就是那五個")
	var books := {}
	var worded := true
	for id in ALL:
		books[RunData.boon(id)["book"]] = true
		var line := Boons.description(id)
		worded = worded and not Boons.display_name(id).is_empty() and line.length() >= 6 and line.count("，") <= 1 and Boons.icon(id) != null
		for part in line.split("，"):
			# 選強化那一頁逗號後面換行，一行最多放十二個字。
			worded = worded and part.length() <= 11
	_check(books.size() == 5 and worded, "五個強化各是一本不同的書，名字、說明、圖示都有，說明一行放得下")
	_check(Boons.is_known(&"boon_chain") and not Boons.is_known(&"boon_fly") and not Boons.is_known(&""), "不認得的強化認得出來")
	_check(float(RunData.boon(&"boon_double")["second_radius"]) > 1.0 and int(RunData.boon(&"boon_lethal")["big_hit"]) > Cfg.data.slash_damage and int(RunData.boon(&"boon_chain")["fast_jumps"]) >= 1 and float(RunData.boon(&"boon_instant")["every"]) > 0.0, "瞬發、二段、致命、連鎖多出來的數字合理")
	for id: StringName in [&"wall", &"spear", &"champion", &"bull"]:
		_check(int(RunData.boon(&"boon_lethal")["big_hit"]) * 2 < int(RunData.kind(id)["hp"]), "致命對頭目扣不到一半血：%s" % RunData.kind(id)["name"])


# ---------- 沒帶 ----------

func _test_none() -> void:
	await _new_match(&"")
	var stats := FighterStats.from_config(Cfg.data)
	_check(Boons.apply(_me, &"") == null and Boons.of(_me) == null and _books().is_empty(), "沒帶強化：身上沒有書、沒有多掛東西")
	var lead := _me.slash.lead_time_for(5.0)
	_gm.characters[1].stand_at(Vector3(1, 0, 2), Vector3.ZERO)
	var stun := await _jump_on(_gm.characters[1], Vector3(4, 0, 0))
	_check(_lost(_gm.characters[1]) == stats.slash_damage and not _me.slash.has_followup() and is_equal_approx(_me.stats.slash_radius, stats.slash_radius) and _me.stats.slash_damage == stats.slash_damage, "沒帶強化：砸一下扣原本的血，沒有多一跳，圈一樣大")
	_check(lead > 0.4 and stun >= 0.0 and stun < Cfg.data.shock_stun_time - 0.2, "沒帶強化：跳的快慢、被砸的人暈多久都照原本（暈 %.2f 秒）" % stun)
	var lying := get_tree().get_nodes_in_group(BookPickup.GROUP).size()
	_check(lying == 0, "這一場地上沒有書")


# ---------- 瞬發 ----------

func _test_instant() -> void:
	await _new_match(&"boon_instant")
	var effect := Boons.of(_me)
	var only: Array[SkillBook.Type] = [Book.INSTANT]
	_check(effect != null and _books() == only and effect.next_jump_boosted(), "瞬發：開場就有，書在身上")
	_check(_me.slash.lead_time_for(5.0) < 0.25, "瞬發：跳 5 公尺不到 0.25 秒就落地")
	_me.slash.release_toward(Vector3(4, 0, 0))
	_check(_me.slash.is_instant_cast(), "瞬發：跳出去的是瞬發那一種")
	await _land()
	_check(_books().is_empty() and not effect.next_jump_boosted() and _me.slash.lead_time_for(5.0) > 0.4 and _me.slash.is_ready(), "瞬發：跳掉就要等，這段時間是原本的快慢")
	_me.slash.release_toward(Vector3(-2, 0, 0))
	_check(not _me.slash.is_instant_cast(), "瞬發：還在等的時候跳出去是原本的")
	await _land()
	_check(effect._instant_wait > float(RunData.boon(&"boon_instant")["every"]) - 2.5 and _books().is_empty(), "瞬發：要等 %.0f 秒，原本的跳斬不會讓它重等" % float(RunData.boon(&"boon_instant")["every"]))
	effect._instant_wait = 0.02
	_me.slash.cooldown_left = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	_check(_books() == only and effect.next_jump_boosted(), "瞬發：等到了又有")
	_gm.characters[1].stand_at(_me.global_position + Vector3(-4, 0, 0), Vector3.ZERO)
	_me.slash.release_toward(Vector3(-4, 0, 0))
	_check(_me.slash.is_instant_cast(), "瞬發：等到的這一跳又是瞬發")
	await _land()
	_check(_lost(_gm.characters[1]) == _me.stats.slash_damage and _books().is_empty() and not _gm.characters[1].inventory.has_book(Book.INSTANT), "瞬發：砸中也一樣要重新等；別人沒有")


# ---------- 二段 ----------

func _test_double() -> void:
	await _new_match(&"boon_double")
	var effect := Boons.of(_me)
	var base := _me.stats.slash_radius
	var big := base * float(RunData.boon(&"boon_double")["second_radius"])
	_check(not effect.next_jump_boosted() and is_equal_approx(_me.slash.next_cast_radius(), base), "二段：第一跳是原本的圈")
	await _jump(Vector3(3, 0, 0))
	_check(_me.slash.has_followup() and effect.next_jump_boosted() and is_equal_approx(_me.slash.next_cast_radius(), big), "二段：落地送一跳，這一跳的圈比較大")
	var left := _me.slash.cooldown_left
	_me.slash.release_toward(Vector3(-3, 0, 0))
	_check(is_equal_approx(_me.slash.cast_radius(), big) and is_equal_approx(_me.stats.slash_radius, base) and is_equal_approx(_me.slash.cooldown_left, left), "二段：送的那一跳圈放大、不花格子，起跳後下一跳變回原本的圈")
	await _land()
	_check(not _me.slash.has_followup() and not effect.next_jump_boosted() and is_equal_approx(_me.slash.next_cast_radius(), base), "二段：送的那一跳落地不會再送")
	await _jump(Vector3(3, 0, 0))
	_check(_me.slash.has_followup() and is_equal_approx(_me.slash.next_cast_radius(), big), "二段：下一次花格子的跳又送一跳")


# ---------- 震盪 ----------

func _test_shock() -> void:
	await _new_match(&"boon_shock")
	var foe := _gm.characters[1]
	foe.stand_at(Vector3(1, 0, 2), Vector3.ZERO)
	var stun := await _jump_on(foe, Vector3(4, 0, 0))
	_check(_lost(foe) == _me.stats.slash_damage and stun > float(RunData.boon(&"boon_shock")["stun"]) - 0.1 and float(RunData.boon(&"boon_shock")["stun"]) >= Cfg.data.shock_stun_time, "震盪：被砸中的人落地暈 %.1f 秒（暈了 %.2f）" % [float(RunData.boon(&"boon_shock")["stun"]), stun])
	_check(_books() == ([Book.SHOCK] as Array[SkillBook.Type]), "震盪：書整場都在")
	# 剛醒的人馬上再砸一下：不會再暈住（不能把同一個人一路暈到倒）。醒來超過 1 秒再砸，又會暈。
	_me.stand_at(foe.global_position + Vector3(-3, 0, 0), foe.global_position)
	_me.slash.cooldown_left = 0.0
	var again := await _jump_on(foe, Vector3(3, 0, 0))
	_check(again >= 0.0 and again < 0.5 and _lost(foe) == _me.stats.slash_damage * 2, "震盪：剛醒的人馬上再被砸，照樣扣血，但不會再暈住（暈了 %.2f 秒）" % again)
	await get_tree().create_timer(1.5).timeout
	_me.stand_at(foe.global_position + Vector3(-3, 0, 0), foe.global_position)
	_me.slash.cooldown_left = 0.0
	var later := await _jump_on(foe, Vector3(3, 0, 0))
	_check(later > float(RunData.boon(&"boon_shock")["stun"]) - 0.1, "震盪：醒來超過 1 秒再被砸，又會暈住（暈了 %.2f 秒）" % later)
	_check(_books() == ([Book.SHOCK] as Array[SkillBook.Type]), "震盪：砸完書還在身上")


# ---------- 致命 ----------

func _test_lethal_small() -> void:
	await _new_match(&"boon_lethal")
	var effect := Boons.of(_me)
	var damage := _me.stats.slash_damage
	_check(effect.lethal_left() and effect.next_jump_boosted() and _books() == ([Book.LETHAL] as Array[SkillBook.Type]), "致命：開場還沒用，書在身上")
	await _jump(Vector3(3, 0, 0))
	_check(effect.lethal_left() and _books() == ([Book.LETHAL] as Array[SkillBook.Type]), "致命：打空不算用掉")
	var first := _gm.characters[1]
	var second := _gm.characters[2]
	first.stand_at(Vector3(-3, 0, 2), Vector3.ZERO)
	await _jump(Vector3(-3, 0, 0))
	_check(not first.is_alive() and first.health.max_hp == 1000, "致命：第一下砸中的小兵直接倒下（血 1000 也一樣）")
	_check(not effect.lethal_left() and not effect.next_jump_boosted() and _books().is_empty() and _me.stats.slash_damage == damage, "致命：用掉就沒了，書不在身上")
	second.stand_at(_me.global_position + Vector3(3, 0, 0), Vector3.ZERO)
	await _jump(Vector3(3, 0, 0))
	_check(second.is_alive() and _lost(second) == damage, "致命：用掉之後砸人是原本的傷害")


func _test_lethal_big() -> void:
	await _new_match(&"boon_lethal")
	var effect := Boons.of(_me)
	var damage := _me.stats.slash_damage
	var big_hit := int(RunData.boon(&"boon_lethal")["big_hit"])
	var boss := _gm.characters[1]
	boss.elite_id = "bull"
	_check(Boons.is_big_foe(boss) and not Boons.is_big_foe(_gm.characters[2]), "致命：頭目、帶隊的人認得出來")
	boss.stand_at(Vector3(0, 0, 2), Vector3.ZERO)
	await _jump(Vector3(3, 0, 0))
	_check(boss.is_alive() and _lost(boss) == big_hit, "致命：砸到頭目不會一下就倒，扣 %d（扣了 %d）" % [big_hit, _lost(boss)])
	_check(not effect.lethal_left() and _books().is_empty() and _me.stats.slash_damage == damage, "致命：砸過頭目也算用掉，傷害變回原本")
	boss.stand_at(_me.global_position + Vector3(-3, 0, 0), Vector3.ZERO)
	var before := _lost(boss)
	await _jump(Vector3(-3, 0, 0))
	_check(_lost(boss) - before == damage, "致命：之後砸頭目是原本的傷害")


func _test_lethal_mixed() -> void:
	await _new_match(&"boon_lethal")
	var big_hit := int(RunData.boon(&"boon_lethal")["big_hit"])
	var boss := _gm.characters[1]
	var small := _gm.characters[2]
	boss.elite_id = "wall"
	boss.stand_at(Vector3(0, 0, 2.6), Vector3.ZERO)
	small.stand_at(Vector3(0, 0, 1.4), Vector3.ZERO)
	await _jump(Vector3(3, 0, 0))
	_check(boss.is_alive() and _lost(boss) == big_hit and small.is_alive() and _lost(small) == big_hit and not Boons.of(_me).lethal_left(), "致命：頭目跟小兵一起砸到，兩個都扣 %d" % big_hit)
	# 頭目站在圈外不遠：照樣是小兵直接倒下。
	await _new_match(&"boon_lethal")
	boss = _gm.characters[1]
	small = _gm.characters[2]
	boss.elite_id = "wall"
	boss.stand_at(Vector3(0, 0, 2) + Vector3(_me.stats.slash_radius + 2.5, 0, 0), Vector3.ZERO)
	small.stand_at(Vector3(0, 0, 2), Vector3.ZERO)
	await _jump(Vector3(3, 0, 0))
	_check(not small.is_alive() and _lost(boss) == 0, "致命：頭目在圈外，砸到的小兵照樣直接倒下")


# ---------- 連鎖 ----------

func _test_chain() -> void:
	await _new_match(&"boon_chain")
	var effect := Boons.of(_me)
	_check(not effect.next_jump_boosted() and _books() == ([Book.CHAIN] as Array[SkillBook.Type]), "連鎖：開場只有連鎖那本書")
	_take_down(_gm.characters[3], _gm.characters[4])
	_check(not effect.next_jump_boosted() and _books() == ([Book.CHAIN] as Array[SkillBook.Type]), "連鎖：別人打倒的不算")
	_me.slash.cooldown_left = 3.5
	_take_down(_gm.characters[1], _me)
	_check(is_zero_approx(_me.slash.cooldown_left) and effect.next_jump_boosted() and _books() == ([Book.CHAIN, Book.INSTANT] as Array[SkillBook.Type]), "連鎖：打倒人，跳斬補滿，下一跳是瞬發")
	_me.slash.release_toward(Vector3(4, 0, 0))
	_check(_me.slash.is_instant_cast() and _books() == ([Book.CHAIN] as Array[SkillBook.Type]), "連鎖：這一跳是瞬發，起跳後就用掉")
	await _land()
	_me.slash.release_toward(Vector3(-4, 0, 0))
	_check(not _me.slash.is_instant_cast() and not effect.next_jump_boosted(), "連鎖：再下一跳變回原本的")
	await _land()


# ---------- 畫面與帶進場 ----------

func _test_page() -> void:
	_clean()
	RunProgress.forget()
	var run := RunProgress.current()
	run.start_again()
	for id: StringName in [&"sand", &"pit", &"rest", &"brazier", &"ring", &"boss"]:
		run.enter(id)
		if run.state == RunProgress.State.FIGHT:
			run.finish_fight(true, 100, 1, 1)
		if run.state == RunProgress.State.PICK:
			run.pick(run.offer[0])
	_check(run.state == RunProgress.State.BOON and run.boon == &"" and run.offer.is_empty(), "打贏瘋牛：只選強化，不選牌")
	var offer := run.boon_offer()
	await _open(RUN)
	var screen := await _screen()
	var page := screen.page as RunBoon
	_check(page != null and page.buttons.keys() == Array(offer) and offer.size() == RunData.BOON_OFFER_COUNT, "選強化那一頁：照種子擺三個")
	var fits := true
	var area := SafeArea.rect().grow(0.5)
	for id in page.buttons:
		var card := page._cards[id]
		var title := card.get_node(^"Name") as Label
		var line := card.get_node(^"Line") as Label
		fits = fits and title.text == Boons.display_name(id) and line.get_line_count() <= 2 and area.encloses(page.buttons[id].get_global_rect())
		fits = fits and Rect2(Vector2.ZERO, KitCard.CARD_SIZE).grow(0.5).encloses(Rect2(line.position, line.size))
	_check(fits, "選強化那一頁：三張牌有名字、說明最多兩行、沒有長出牌外，「拿走」都在安全區裡")
	_check(RunBoon.chip(&"") == null and RunBoon.chip(&"boon_fly") == null, "小牌子：沒帶就沒有")
	var chip := RunBoon.chip(offer[1])
	_check(chip != null and (chip.get_child(1) as Label).text == Boons.display_name(offer[1]), "小牌子：帶著的強化有圖有名字")
	chip.free()
	await _press(page.buttons[offer[1]], "第二個強化的「拿走」")
	_check(run.boon == offer[1] and run.state == RunProgress.State.MAP and screen.page is RunMap, "按了就拿：回路線圖")
	_check(RunProgress.load_saved().boon == offer[1], "存檔記得帶哪個強化")
	var fifth: Dictionary = run.lineup(RunData.STEPS_PER_ACT + 1)[0]
	await _go(screen, fifth["id"], fifth["name"])
	var gm := await _match()
	var effect := Boons.of(gm.player)
	_check(effect != null and effect.id == offer[1] and gm.player.inventory.has_book(effect.book), "下一站：強化帶進場")
	var others_clean := true
	for foe in gm.characters.slice(1):
		others_clean = others_clean and Boons.of(foe) == null and foe.inventory.list().is_empty()
	_check(others_clean and get_tree().get_nodes_in_group(BookPickup.GROUP).is_empty() and not gm.book_spawner.is_processing(), "下一站：對手沒有強化，地上沒有書、也不會生書")
	_take_down(gm.player, gm.characters[1])
	screen = await _screen()
	await _press((screen.page as RunResult).again_button, "「再來一趟」")
	_check(run.boon == &"" and screen.page is RunMap, "倒下再來一趟：強化沒了")
