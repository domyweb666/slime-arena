extends Node
## 同隊輪流出手的量測（正常遊玩不會載入）：第 8 站的頭目多久出第一招、出幾次；同一時間幾個人在出招、超過兩個時是誰加誰；
## 玩家實際在第幾秒被誰扣了幾滴。只看、不改任何對戰行為。
## 兩種量法：
## 站樁（預設，擺法跟 boss_test 的「三個人輪流上」一樣）：玩家站著不動、打不死，每個頭目各打幾個種子、各打幾秒。
##   godot --headless --fixed-fps 60 --path . res://scenes/debug/TurnsProbe.tscn -- --autotest-turns --tp-boss=wall --tp-seeds=20 --tp-out=wall
## 代打（--tp-live，跟 sim.gd 的參數一起下）：場次、代打玩家、種子都照 sim.gd，這支只在旁邊看，每場從頭看到結束。
##   godot --headless --fixed-fps 60 --path . res://scenes/debug/TurnsProbe.tscn -- --autotest-turns --tp-live --tp-out=wall_live --sim --sim-matches=40 --sim-run=boss_wall
## --tp-boss=wall|spear|champion|bull（站樁用，不寫就打第 8 站那三個；bull 是第 4 站的瘋牛，擺法跟 kind_test 的「三個人輪流上」一樣：大家站出生點）、--tp-seeds=幾個種子（預設 20）、--tp-seed-from=從第幾號種子（預設 1）、
## --tp-seconds=每場看幾秒（預設 30；代打時是「前幾秒」的那個幾秒）、--tp-out=名字（結果寫到 .autotest/tp_<名字>.json，一場一列）。

const FLAG := "--autotest-turns"
const LIVE_FLAG := "--tp-live"
const VALUE_FLAGS: Array[String] = ["--tp-boss", "--tp-seeds", "--tp-seed-from", "--tp-seconds", "--tp-out"]
const MATCH := "res://scenes/main/Main.tscn"
const OUT_DIR := "res://.autotest/"
const BOSSES: Array[StringName] = [&"wall", &"spear", &"champion"]
## 第 4 站的瘋牛：要指名才打（--tp-boss=bull），站的 id 不是 boss_ 開頭。
const BULL := &"bull"
const BULL_STATION := &"boss"
## 超過兩個人之後幾秒內，玩家實際被幾個不同的人打到、扣幾滴（每段細節都附）。
const AFTERMATH := 3.0
## 一場最多記幾段「超過兩個人」的細節（次數照算，細節只留前幾段）。
const EPISODES_KEPT := 12

var _live := false
var _bosses: Array[StringName] = []
var _seeds := 20
var _seed_from := 1
var _seconds := 30.0
var _out := "probe"

var _gm: GameManager
var _me: SlimeCharacter
var _boss: SlimeCharacter
var _foes: Array[SlimeCharacter] = []
var _rows: Array[Dictionary] = []
## 這一場的紀錄；沒在量就是空的。
var _row: Dictionary = {}
var _clock := 0.0
var _was_aiming: Dictionary[SlimeCharacter, bool] = {}
## 每個人這一跳是怎麼跳出去的（瞄過才跳、還是直接跳），落點離玩家幾公尺。
var _jump_note: Dictionary[SlimeCharacter, String] = {}
var _move_was_on := false
var _over := false
var _over_at_me := false


func _ready() -> void:
	var arguments := OS.get_cmdline_user_args()
	if not FLAG in arguments or not _read(arguments):
		push_error("[tp] 這支量測要加 %s，參數只有 %s 與 %s（後面接 =值）" % [FLAG, LIVE_FLAG, "、".join(VALUE_FLAGS)])
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 排在 TeamTurns 後面看：這一幀被收回去的瞄準不算。
	process_priority = 100
	GameEvents.slash_started.connect(_on_slash_started)
	GameEvents.character_hit.connect(_on_character_hit)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _read(arguments: PackedStringArray) -> bool:
	_bosses.assign(BOSSES)
	for argument in arguments:
		if not argument.begins_with("--tp-"):
			continue
		if argument == LIVE_FLAG:
			_live = true
			continue
		var flag := argument.get_slice("=", 0)
		var value := argument.trim_prefix(flag + "=")
		if not flag in VALUE_FLAGS or not argument.contains("=") or value.is_empty():
			return false
		match flag:
			"--tp-boss":
				if not StringName(value) in BOSSES and StringName(value) != BULL:
					return false
				_bosses.assign([StringName(value)])
			"--tp-seeds":
				_seeds = value.to_int()
			"--tp-seed-from":
				_seed_from = value.to_int()
			"--tp-seconds":
				_seconds = value.to_float()
			"--tp-out":
				_out = value
	return _seeds >= 1 and _seed_from >= 1 and _seconds > 0.0 and RegEx.create_from_string("^[A-Za-z0-9_-]+$").search(_out) != null


func _run() -> void:
	if _live:
		get_tree().change_scene_to_file(MATCH)
		return
	assert(RunProgress.path_for_run() == RunProgress.TEST_PATH, "量測用另一個存檔")
	for id in _bosses:
		for i in _seeds:
			await _stand_match(id, _seed_from + i)
	_save()
	get_tree().quit(0)


# ---------- 站樁 ----------

func _stand_match(id: StringName, match_seed: int) -> void:
	seed(match_seed)
	var entry := RunData.station(BULL_STATION if id == BULL else StringName("boss_%s" % id))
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
	while true:
		var scene := get_tree().current_scene
		if scene is GameManager and scene.get_instance_id() != old_id and scene.is_node_ready():
			break
		await get_tree().process_frame
	var gm := get_tree().current_scene as GameManager
	gm.safe_zone.lethal = false
	if gm.crowd != null:
		gm.crowd.process_mode = Node.PROCESS_MODE_DISABLED
	for character in gm.characters:
		character.invuln_left = 0.0
		for child in character.get_children():
			if child is PlayerController:
				child.process_mode = Node.PROCESS_MODE_DISABLED
	var me := gm.player
	me.health.max_hp = 99999
	me.health.hp = 99999
	if id != BULL:
		_place(gm.characters[1], Vector3(-4, 0, 0), Vector3.RIGHT)
		_place(gm.characters[2], Vector3(0, 0, 5), Vector3.BACK)
		_place(gm.characters[3], Vector3(0, 0, -5), Vector3.FORWARD)
		me.stand_at(Vector3(3, 0, 0), Vector3(3, 0, 0) + Vector3.LEFT)
	_begin_row(gm, {"boss": String(id), "seed": match_seed, "mode": "stand"})
	while _clock < _seconds:
		await get_tree().process_frame
	_end_row()


func _place(character: SlimeCharacter, at: Vector3, toward: Vector3) -> void:
	character.stand_at(at, at + toward)
	character.health.reset()
	character.slash.reset()


# ---------- 每幀看 ----------

func _process(delta: float) -> void:
	if _live:
		_follow_live()
	if _row.is_empty() or get_tree().paused or not is_instance_valid(_gm):
		return
	if _live and not _gm.match_manager.is_running():
		_end_row()
		return
	_clock += delta
	_sample(delta)
	for foe in _foes:
		_was_aiming[foe] = foe.slash.is_aiming


## 代打：sim.gd 每場重載一次場景，看到新的一場就開一列。
func _follow_live() -> void:
	var gm := get_tree().current_scene as GameManager
	if gm == null or not gm.is_node_ready() or gm == _gm:
		return
	_end_row()
	_over = false
	_over_at_me = false
	var boss_id := ""
	for character in gm.characters:
		if character.kind != null and RunData.is_boss_kind(character.kind.id):
			boss_id = String(character.kind.id)
	assert(boss_id != "", "代打量測要打頭目站（--sim-run=boss_wall 之類）")
	_begin_row(gm, {"boss": boss_id, "seed": _rows.size() + 1, "mode": "live"})


func _begin_row(gm: GameManager, head: Dictionary) -> void:
	_gm = gm
	_me = gm.player
	_foes.assign(gm.characters.filter(func(character: SlimeCharacter) -> bool: return character.team == GameManager.ENEMY_TEAM))
	_boss = null
	for foe in _foes:
		if foe.kind != null and RunData.is_boss_kind(foe.kind.id):
			_boss = foe
	assert(_boss != null and _boss.signature != null and _foes.size() >= 3, "這一站沒有頭目帶小兵")
	_clock = 0.0
	_was_aiming.clear()
	_jump_note.clear()
	_move_was_on = false
	_over = false
	_over_at_me = false
	_row = head
	_row.merge({
		# 頭目第一次有動作（瞄準、跳、招牌招式，就是 boss_test 的「頭目有出招」）、第一次出招牌招式、第一次跳斬是第幾秒；-1 是整場沒有。
		"first_any": -1.0, "first_move": -1.0, "first_slash": -1.0,
		# 前 --tp-seconds 秒裡招牌招式幾次、跳斬幾次；整場幾次。
		"moves": 0, "slashes": 0, "moves_all": 0, "slashes_all": 0,
		# 同一時間 TeamTurns.is_attacking 的人數最大值（boss_test 的算法）；只算已經跳出去或招式亮出來的（不算還在瞄準的）最大值。
		"most": 0, "most_committed": 0, "over_frames": 0, "over_times": 0, "episodes": [],
		# 只算打得到玩家的（瞄準、招式、瘦猴兩下之間、落點圈罩得到玩家的那一跳）最大值；超過兩個的次數與前幾段的細節。
		"most_at_me": 0, "over_at_me_times": 0, "episodes_at_me": [],
		# 招牌招式還沒出第一次之前，頭目的時間花在哪（秒）：冷卻、被同隊佔滿名額擋住、對手不在出招距離裡、在距離裡但時機不對（還在等）。
		"wait": {"cooldown": 0.0, "held_full": 0.0, "out_of_reach": 0.0, "bad_time": 0.0, "cannot_act": 0.0, "other_casting": 0.0, "unarmed": 0.0, "ready": 0.0},
		# 頭目的電腦是哪一種打法、平常想跟目標保持幾公尺；招式最遠幾公尺出得了。
		"style": _style_of(_boss), "keeps": _keeps_of(_boss), "far": float(_boss.signature.data["far"]),
		"hits": [], "length": 0.0, "player_hp_left": 0,
	})


func _end_row() -> void:
	if _row.is_empty():
		return
	_row["length"] = snappedf(_clock, 0.01)
	for episode: Dictionary in (_row["episodes"] as Array) + (_row["episodes_at_me"] as Array):
		var by: Dictionary[String, bool] = {}
		var lost := 0
		for hit: Array in _row["hits"]:
			if hit[0] >= episode["at"] and hit[0] <= episode["at"] + AFTERMATH:
				by[hit[1]] = true
				lost += hit[2]
		episode["hit_by"] = by.keys()
		episode["lost"] = lost
	_row["player_hp_left"] = _me.health.hp if is_instance_valid(_me) else -1
	print("[tp] %s 種子 %d：頭目第一次動作 %.1f 秒、第一招 %.1f 秒、招式 %d 次、跳斬 %d 次；同時出招最多 %d 個（已經出手的最多 %d 個），超過兩個 %d 次" % [
		_row["boss"], _row["seed"], _row["first_any"], _row["first_move"], _row["moves"], _row["slashes"], _row["most"], _row["most_committed"], _row["over_times"],
	])
	_rows.append(_row)
	_row = {}
	if _live:
		_save()


func _sample(delta: float) -> void:
	var move := _boss.signature
	var early := _clock <= _seconds
	var busy: Array[SlimeCharacter] = _foes.filter(func(foe: SlimeCharacter) -> bool: return foe.is_alive() and TeamTurns.is_attacking(foe))
	var committed := busy.filter(func(foe: SlimeCharacter) -> bool: return not foe.slash.is_aiming)
	if _boss in busy and _row["first_any"] < 0.0:
		_row["first_any"] = snappedf(_clock, 0.01)
	var move_on := _boss.is_alive() and move.is_threatening() and not move.roaring
	if move_on and not _move_was_on:
		_row["moves_all"] += 1
		if early:
			_row["moves"] += 1
		if _row["first_move"] < 0.0:
			_row["first_move"] = snappedf(_clock, 0.01)
	_move_was_on = move_on
	if _row["first_move"] < 0.0 and _boss.is_alive():
		_row["wait"][_why_waiting(busy)] += delta
	if not early:
		return
	_row["most"] = maxi(_row["most"], busy.size())
	_row["most_committed"] = maxi(_row["most_committed"], committed.size())
	if busy.size() > TeamTurns.ATTACKERS:
		_row["over_frames"] += 1
		if not _over:
			_row["over_times"] += 1
			if (_row["episodes"] as Array).size() < EPISODES_KEPT:
				(_row["episodes"] as Array).append({"at": snappedf(_clock, 0.01), "who": busy.map(_describe), "frames": 0})
		if _row["over_times"] <= EPISODES_KEPT:
			(_row["episodes"] as Array)[-1]["frames"] += 1
	_over = busy.size() > TeamTurns.ATTACKERS
	var at_me := busy.filter(_can_hurt_me)
	_row["most_at_me"] = maxi(_row["most_at_me"], at_me.size())
	if at_me.size() > TeamTurns.ATTACKERS and not _over_at_me:
		_row["over_at_me_times"] += 1
		if (_row["episodes_at_me"] as Array).size() < EPISODES_KEPT:
			(_row["episodes_at_me"] as Array).append({"at": snappedf(_clock, 0.01), "who": at_me.map(_describe)})
	_over_at_me = at_me.size() > TeamTurns.ATTACKERS


## 這個正在出招的人打不打得到玩家：頭目換招停著的那一下不算；已經跳出去的看落點圈罩不罩得到玩家現在的位置。
func _can_hurt_me(foe: SlimeCharacter) -> bool:
	return not (foe.signature != null and foe.signature.roaring) and TeamTurns.threatens(foe, _me)


func _ai_of(character: SlimeCharacter) -> AIController:
	for child in character.get_children():
		if child is AIController:
			return child
	return null


func _style_of(character: SlimeCharacter) -> String:
	return AIProfile.Style.find_key(_ai_of(character)._profile.style)


func _keeps_of(character: SlimeCharacter) -> float:
	return snappedf(character.stats.slash_range * _ai_of(character)._profile.keep_distance_ratio, 0.1)


## 招牌招式現在為什麼還沒出。
func _why_waiting(busy: Array[SlimeCharacter]) -> String:
	var move := _boss.signature
	if move.get(&"stuck") != null and move.call(&"is_unarmed"):
		return "unarmed"
	if move.cooldown_left > 0.1 + 0.001:
		return "cooldown"
	if not _boss.can_act() or _boss.is_invulnerable():
		return "cannot_act"
	if busy.size() >= TeamTurns.ATTACKERS and not _boss in busy:
		return "held_full"
	if move.cooldown_left > 0.0:
		return "cooldown"
	if move._someone_else_casting():
		return "other_casting"
	var gap := _boss.flat_distance_to(_me.global_position)
	if not _me.is_alive() or gap < float(move.data["near"]) or gap > float(move.data["far"]):
		return "out_of_reach"
	var targets: Array[SlimeCharacter] = [_me]
	return "bad_time" if move.opening(targets) == null else "ready"


func _describe(foe: SlimeCharacter) -> String:
	var what := "?"
	if foe.signature != null and foe.signature.is_threatening():
		what = "換招停著" if foe.signature.roaring else "招式%s" % ("警示" if foe.signature.phase == SignatureMove.Phase.WARN else "出招")
	elif foe.slash.is_aiming:
		what = "瞄準"
	elif foe.slash.is_casting():
		what = "%s（%s）" % ["起跳" if foe.state == SlimeCharacter.State.WINDUP else "空中", _jump_note.get(foe, "?")]
	elif foe.kind != null and foe.kind.get(&"_next_leap") == true:
		what = "兩下之間"
	return "%s#%d %s｜人離玩家 %.1f 公尺、%s" % [foe.kind.id if foe.kind != null else &"?", _gm.characters.find(foe), what, _me.flat_distance_to(foe.global_position), "打得到" if _can_hurt_me(foe) else "打不到"]


func _on_slash_started(who: SlimeCharacter, at: Vector3) -> void:
	if _row.is_empty() or not who in _foes:
		return
	_jump_note[who] = "%s，落點離玩家 %.1f 公尺" % ["瞄過才跳" if _was_aiming.get(who, false) else "直接跳", _me.flat_distance_to(at)]
	if who != _boss:
		return
	_row["slashes_all"] += 1
	if _clock <= _seconds:
		_row["slashes"] += 1
	if _row["first_slash"] < 0.0:
		_row["first_slash"] = snappedf(_clock, 0.01)


func _on_character_hit(victim: SlimeCharacter, attacker: SlimeCharacter, damage: int, _lethal: bool) -> void:
	if _row.is_empty() or victim != _me or damage <= 0:
		return
	var by := "?"
	if attacker != null and attacker in _foes:
		var with_move := attacker.signature != null and attacker.signature.is_casting()
		by = "%s#%d%s" % [attacker.kind.id if attacker.kind != null else &"?", _gm.characters.find(attacker), "招式" if with_move else ""]
	(_row["hits"] as Array).append([snappedf(_clock, 0.01), by, damage])


func _save() -> void:
	var path := ProjectSettings.globalize_path("%stp_%s.json" % [OUT_DIR, _out])
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert(file != null, "寫不了 %s" % path)
	file.store_string(JSON.stringify({"seconds": _seconds, "rows": _rows}, "\t"))
	print("[tp] ===== 寫到 %s，共 %d 場 =====" % [path, _rows.size()])
