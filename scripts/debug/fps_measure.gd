extends Node
## 量「每秒格數不同，位移差多少」（正常遊玩不會載入）。
## 每一格固定長：godot --headless --fixed-fps 30 --path . res://scenes/debug/FpsMeasure.tscn -- --autotest-fps
## 照真實時間跑、每一格長短不一（像手機掉格）：不要 --fixed-fps，改加 -- --autotest-fps --real=30（平均每秒 30 格）或 --real=mix（60 與 30 混著）
## 只量屍體滑多遠：-- --autotest-fps --corpse=300

const FLAG := "--autotest-fps"
const REAL_FLAG := "--real="
const CORPSE_FLAG := "--corpse="
const ROUNDS := 40
## 照真實時間跑很慢，每項少量幾次。
const REAL_ROUNDS := 12
## 屍體滑超過這麼遠就印出細節（公尺）。
const FAR := 1.2

var _gm: GameManager
var _me: SlimeCharacter
var _foe: SlimeCharacter
var _elite: SlimeCharacter
var _label := ""
var _random := RandomNumberGenerator.new()
## 照真實時間跑：每一格最短幾毫秒（0 = 不管）。
var _slow := Vector2.ZERO
var _frame_start := 0


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	_random.seed = 20261225
	_label = "固定"
	var corpses := 0
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(REAL_FLAG):
			var value := argument.trim_prefix(REAL_FLAG)
			_label = "真實" + value
			_slow = Vector2(1000.0 / 60.0, 1000.0 / 30.0) if value == "mix" else Vector2.ONE * (1000.0 / float(value))
			get_tree().process_frame.connect(_stall)
		if argument.begins_with(CORPSE_FLAG):
			corpses = int(argument.trim_prefix(CORPSE_FLAG))
	if corpses > 0:
		await _measure_corpse(corpses)
	else:
		await _measure_hits()
		await _measure_hunter()
		await _measure_charge()
		await _measure_walk()
		await _measure_crash()
	get_tree().quit()


## 把這一格拖到該有的長度，前後各抖一成；mix 是每一格隨機長或短。
func _stall() -> void:
	var length := _slow.x if _random.randf() < 0.5 else _slow.y
	length *= _random.randf_range(0.9, 1.1)
	var spent := (Time.get_ticks_usec() - _frame_start) / 1000.0
	if spent < length:
		OS.delay_usec(int((length - spent) * 1000.0))
	_frame_start = Time.get_ticks_usec()


func _measure_hits() -> void:
	await _open([])
	# 真的跳斬打中（滿血），撞飛的規則留著。
	await _series("a 跳斬擊飛（滿血）", func() -> float:
		await _place(Vector3(-6.0, 0.0, 0.0), Vector3(-9.0, 0.0, 0.0))
		_me.slash.begin_aim()
		_me.slash.release_toward(Vector3.RIGHT * 2.4)
		return await _flight(_foe))
	await _series("a 跳斬擊飛（殘血，除以該飛的）", func() -> float:
		await _place(Vector3(-8.0, 0.0, 0.0), Vector3(-10.0, 0.0, 0.0))
		_foe.health.hp = _random.randi_range(35, 100)
		_foe.receive_hit(_me, 30, Vector3.RIGHT)
		return await _flight(_foe) / _foe.knockback.distance())
	await _series("b 普攻第三下推開", func() -> float:
		await _place(Vector3.ZERO, Vector3(-1.5, 0.0, 0.0))
		_foe.health.hp = _foe.health.max_hp - 40
		_foe.receive_melee(_me, 20, Vector3.RIGHT, _me.stats.attack_push_distance)
		return await _flight(_foe))
	await _series("d 護盾彈開 3 公尺", func() -> float:
		await _place(Vector3.ZERO, Vector3(-1.5, 0.0, 0.0))
		_foe.push_away(Vector3.RIGHT, 3.0)
		return await _flight(_foe))
	await _series("d 跳斬從放開到能動（秒）", func() -> float:
		await _place(Vector3.ZERO, Vector3(-9.0, 0.0, 0.0))
		_me.slash.begin_aim()
		_me.slash.release_toward(Vector3.RIGHT * 4.0)
		var clock := 0.0
		while not _me.can_act():
			await get_tree().process_frame
			clock += get_process_delta_time()
		return clock)


func _measure_hunter() -> void:
	await _open(["spear"])
	await _series("c 獵人拉完離多遠", func() -> float:
		await _place(Vector3(_random.randf_range(1.0, 4.0), 0.0, 0.0), Vector3(-9.0, 0.0, -9.0))
		_elite.global_position = Vector3(-3.0, 0.0, 0.0)
		_elite.facing = Vector3.RIGHT
		_elite.signature.cooldown_left = 0.0
		if not _elite.signature.start(_foe):
			return NAN
		await _flight(_foe)
		return _elite.flat_distance_to(_foe.global_position))


func _measure_charge() -> void:
	await _open(["bull"])
	await _series("d 瘋牛衝多遠（沒撞到人）", func() -> float:
		await _place(Vector3(3.0, 0.0, 0.0), Vector3(-9.0, 0.0, -9.0))
		_elite.global_position = Vector3(-5.0, 0.0, 0.0)
		_elite.facing = Vector3.RIGHT
		_elite.signature.cooldown_left = 0.0
		if not _elite.signature.start(_foe):
			return NAN
		while _elite.signature.time_left() > 0.2:
			await get_tree().process_frame
		_foe.global_position = Vector3(3.0, 0.0, -11.0)
		while _elite.state == SlimeCharacter.State.SKILL:
			await get_tree().process_frame
		return absf(_elite.global_position.x + 5.0))
	await _series("d 瘋牛撞到路上的人（1 = 中）", func() -> float:
		await _place(Vector3(-5.0 + _random.randf_range(3.0, 8.0), 0.0, 0.0), Vector3(-9.0, 0.0, -9.0))
		_elite.global_position = Vector3(-5.0, 0.0, 0.0)
		_elite.facing = Vector3.RIGHT
		_elite.signature.cooldown_left = 0.0
		if not _elite.signature.start(_foe):
			return NAN
		while _elite.state == SlimeCharacter.State.SKILL:
			await get_tree().process_frame
		return float(_foe.health.hp < _foe.health.max_hp))


func _measure_walk() -> void:
	await _open([])
	await _series("d 推搖桿 0.5 秒再放開走多遠", func() -> float:
		await _place(Vector3.ZERO, Vector3(-9.0, 0.0, 0.0))
		var clock := 0.0
		while clock < 0.4999:
			_foe.move_input = Vector2.RIGHT
			await get_tree().process_frame
			clock += get_process_delta_time()
		_foe.move_input = Vector2.ZERO
		await _wait(0.3)
		return _foe.global_position.x)


func _measure_crash() -> void:
	await _open([])
	var third := _gm.characters[2]
	await _series("d 飛出去撞到路上的人（1 = 中）", func() -> float:
		await _place(Vector3(-6.0, 0.0, 0.0), Vector3(-9.0, 0.0, 0.0))
		third.global_position = Vector3(-6.0 + _random.randf_range(1.2, 5.0), 0.0, _random.randf_range(-0.6, 0.6))
		_foe.receive_hit(_me, 30, Vector3.RIGHT)
		await _flight(_foe)
		return float(third.health.hp < third.health.max_hp))


## 沒有方向就打倒：屍體的腰離原地多遠。照 ragdoll_test 的 _test_death 一樣量第 130 幀之前最後看得到的位置。
func _measure_corpse(count: int) -> void:
	await _open([])
	var far := 0
	var all: Array[float] = []
	for i in count:
		# 殺數到了那一場就結束，隔一陣子換一場。
		if i % 60 == 59:
			await _open([])
		await _place(Vector3.ZERO, Vector3(-1.5, 0.0, 0.0))
		await _wait(5.0 / 60.0)
		var doll := _foe.visual.ragdoll()
		_foe.receive_hit(_me, 999, Vector3.ZERO)
		var path: Array[Vector3] = []
		var clock := 0.0
		var notes := ""
		var lay_from := -1.0
		var lay_at := Vector3.ZERO
		var fast := 0.0
		while clock < 1.9:
			await get_tree().process_frame
			clock += get_process_delta_time()
			if not _foe.visual.is_corpse_shown():
				continue
			path.append(doll.pelvis())
			if lay_from < 0.0 and doll._lay_time >= 0.0:
				lay_from = doll._time
				lay_at = doll.pelvis()
			if path.size() % 6 == 0 and path.size() < 90:
				notes += " %.2f/%.2f" % [Vector2(path[-1].x, path[-1].z).length(), path[-1].y]
			if path.size() > 1:
				fast = maxf(fast, Vector2(path[-1].x - path[-2].x, path[-1].z - path[-2].z).length() / get_process_delta_time())
		var end := Vector2(path[-1].x, path[-1].z).length()
		all.append(end)
		if end > FAR:
			far += 1
		if end > FAR or i < 6:
			print("[fps] 屍體 %d：滑 %.2f，攤平開始 %.2f 秒時 %.2f，最快 %.1f 公尺／秒，每 6 幀 水平／高%s" % [
				i, end, lay_from, Vector2(lay_at.x, lay_at.z).length(), fast, notes,
			])
	all.sort()
	print("[fps] %s 屍體 %d 具：超過 %.1f 公尺 %d 具（%.1f%%），中位數 %.2f、95%% %.2f、99%% %.2f、最遠 %.2f" % [
		_label, count, FAR, far, 100.0 * far / count, all[count / 2], all[int(count * 0.95)], all[int(count * 0.99)], all[-1],
	])


# ---------- 共用 ----------

func _series(title: String, once: Callable) -> void:
	var values: Array[float] = []
	for i in (REAL_ROUNDS if _slow != Vector2.ZERO else ROUNDS):
		var value: float = await once.call()
		if not is_nan(value):
			values.append(value)
	if values.is_empty():
		print("[fps] %s｜%s｜沒量到" % [_label, title])
		return
	print("[fps] %s｜%s｜平均 %.3f｜%.3f～%.3f｜%d 次" % [
		_label, title, values.reduce(func(sum: float, value: float) -> float: return sum + value, 0.0) / values.size(),
		values.min(), values.max(), values.size(),
	])


## 等他開始飛、飛完，回傳水平飛了多遠。
func _flight(who: SlimeCharacter) -> float:
	var clock := 0.0
	var from := who.global_position
	while who.state != SlimeCharacter.State.KNOCKBACK:
		from = who.global_position
		await get_tree().process_frame
		clock += get_process_delta_time()
		if clock > 5.0:
			return NAN
	while who.state == SlimeCharacter.State.KNOCKBACK:
		await get_tree().process_frame
	return who.flat_distance_to(from)


func _open(elites: Array[String]) -> void:
	MatchRules.next = MatchRules.create(4, 99, 28.0)
	MatchRules.next.elites.assign(elites)
	get_tree().change_scene_to_file("res://scenes/main/Main.tscn")
	await _wait(0.1)
	while not (get_tree().current_scene is GameManager and get_tree().current_scene != _gm):
		await get_tree().process_frame
	_gm = get_tree().current_scene as GameManager
	_me = _gm.player
	_elite = _gm.characters[1]
	_foe = _gm.characters[3]
	for character in _gm.characters:
		for child in character.get_children():
			if child is AIController or child is PlayerController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	_gm.safe_zone.lethal = false
	for system: Node in [_gm.finisher_director, _gm.book_spawner, _gm.item_spawner, _gm.respawn_manager]:
		system.process_mode = Node.PROCESS_MODE_DISABLED
	for crate in _gm.arena.get_crates():
		crate.process_mode = Node.PROCESS_MODE_DISABLED
		crate.global_position.y = -50.0


## 被打的人站 foe、出手的人站 me，其他人站遠；等復活的長大動作跑完，再等一小段隨機時間（出手落在一格的哪裡才會不一樣）。
func _place(foe: Vector3, me: Vector3) -> void:
	for i in _gm.characters.size():
		var character := _gm.characters[i]
		character.respawn(Vector3(-6.0 + 4.0 * i, 0.0, 11.0))
		character.invuln_left = 0.0
		character.hit_stop.time_left = 0.0
		character.facing = Vector3.BACK
		character.deaths = 0
	# 時間到會進突然死亡，把大家重新站位。
	_gm.match_manager.time_left = Cfg.data.match_duration
	_foe.global_position = foe
	_me.global_position = me
	await _wait(0.35 + _random.randf() * 0.1)


func _wait(seconds: float) -> void:
	var clock := 0.0
	while clock < seconds - 0.0001:
		await get_tree().process_frame
		clock += get_process_delta_time()
