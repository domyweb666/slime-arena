extends Node
## 全 AI 對戰模擬（量節奏用，正常遊玩不會載入）。
## 用法：godot --headless --fixed-fps 60 --path . -- --sim --sim-matches=30 --pickup-mode=books
## 四隻都由 AIController 控制（玩家那一格也換成 AI，由 GameManager 處理），一場接一場自動重開，
## 第 i 場的全域亂數種子固定是 i（三種模式用同一串種子）。
## 加 --sim-cooldown=秒數 可以只在這次模擬改跳斬冷卻（比較不同冷卻用，不動設定檔）。跑完把每場明細與彙總寫到
## .autotest/sim_<模式>.json 後結束程式。
## 不加 --headless（有畫面）時，另外每 15 秒遊戲時間截一張圖到 .autotest/sim_<模式>_<秒>.png，
## 結果改寫到 .autotest/sim_<模式>_windowed.json（不蓋掉 headless 的結果）。
## 這裡只聽 GameEvents、讀狀態，不改任何戰鬥、道具、AI 的行為。

const OUT_DIR := "res://.autotest/"
const SIM_FLAG := "--sim"
const MATCHES_FLAG := "--sim-matches"
## 比較冷卻用：--sim-cooldown=秒數 只在這次模擬改跳斬冷卻，結果檔名多帶 _cd秒數。
const COOLDOWN_FLAG := "--sim-cooldown"
const AUTOTEST_FLAG := "--autotest"
const MAX_MATCHES := 10000
const BAD_ARGUMENT_EXIT_CODE := 2
const FAILED_EXIT_CODE := 1
## 對戰結束後等多久（遊戲秒）再重開：要比 HUD 跳結算的 1.2 秒久，
## 不然 HUD 那個 await 會在自己被釋放後才醒來報錯。
const RESTART_DELAY := 1.6
## 加時賽保險：一場超過這麼久（遊戲秒）還沒分勝負就中止、標記起來。
const MATCH_TIME_CAP := 900.0
## 有畫面時每隔幾秒截一張圖。
const SHOT_INTERVAL := 15.0
## 「長空檔」：兩次命中之間超過這麼久。
const LONG_HIT_GAP := 5.0
## 「沒事做」：兩次主動行動之間超過這麼久。
const LONG_IDLE := 4.0
## 卡住偵測：自由狀態下速度低於這個值，連續超過 STUCK_MIN 秒就記一筆。
const STUCK_SPEED := 0.3
const STUCK_MIN := 2.0
## 比賽一半的時間點：90 秒，比賽提早結束就用該場一半。
const HALF_TIME := 90.0
const MODE_NAMES := {
	GameConfig.PickupMode.BOOKS_ONLY: "books",
	GameConfig.PickupMode.BOTH: "both",
	GameConfig.PickupMode.ITEMS_ONLY: "items",
}
const GROUNDED_STATES := [
	SlimeCharacter.State.FREE, SlimeCharacter.State.WINDUP,
	SlimeCharacter.State.RECOVERY, SlimeCharacter.State.STUNNED,
]

## 場景重載後這個腳本會重生，跨場的東西用 static 帶過去。
static var _parsed := false
static var _total := 0
## 目前第幾場（1 起算），也是這一場的亂數種子。
static var _index := 0
static var _results: Array[Dictionary] = []
static var _run_started_ms := 0
## 有給 --sim-cooldown 時是「_cd秒數」，加在結果檔名上。
static var _cooldown_tag := ""

var _gm: GameManager
var _cfg: GameConfig
var _match: MatchManager
var _chars: Array[SlimeCharacter] = []
var _windowed := false
var _ended := false
var _restarting := false
var _clock := 0.0
var _frames := 0
var _delta_min := INF
var _delta_max := 0.0
var _slowmo_frames := 0
var _match_started_ms := 0
var _next_shot := SHOT_INTERVAL
var _duration := 0.0
var _overtime := false
var _aborted := false
var _after_end := 0.0
## 決勝那一下的 slash_landed 已經記過了（它在 match_ended 之後才發）。
var _final_landing_seen := false

# 全場計數
var _slashes := 0
var _hit_landings := 0
var _victims_total := 0
var _hit_times: Array[float] = []
var _slash_kills := 0
var _zone_deaths := 0
## 死在圈外（圈外即死）幾次、其中幾次是被打出圈（算打飛他的人的擊殺，也算在 slash_kills 裡）。
var _zone_outs := 0
var _ring_out_kills := 0
## 掉進地洞死幾次、其中幾次是被打進去的（算打飛他的人的擊殺，也算在 slash_kills 裡；自己掉進去的算在 zone_deaths 裡）。
var _pit_deaths := 0
var _pit_kills := 0
## 每筆 [時間, 擊殺者編號]
var _kill_log: Array = []
var _kills: Array[int] = []
var _leader := -1
var _lead_changes := 0
var _books := 0
var _boxes := 0
var _item_used := {}
var _item_lost_on_death := {}
var _item_hold_times := {}
var _shield_blocks := 0
var _mine_triggers := 0
var _quake_uses := 0
var _quake_pushed := 0
var _grown_casts := 0
var _grown_hit_landings := 0
var _grown_victims := 0
# 必殺球與三連斬
var _orbs_warned := 0
var _orbs_spawned := 0
var _orb_hits := 0
var _orbs_broken := 0
var _orb_break_times: Array[float] = []
var _finishers_gained := 0
var _finisher_landings := 0
var _finisher_hit_landings := 0
var _finisher_kills := 0
## 三連斬怎麼沒的：用完／時間到／死掉（Finisher.EndReason 的小寫名字）。
var _finisher_ended := {"used": 0, "timeout": 0, "death": 0}
## 每次三連斬從拿到到沒了幾秒；拿到的時間照角色記。
var _finisher_hold_times: Array[float] = []
var _finisher_since := {}

# 每隻角色
var _anchor: Array[float] = []
var _life_start: Array[float] = []
var _alive_time: Array[float] = []
var _idle_intervals: Array = []
var _idle_censored: Array = []
var _idle_long_time: Array[float] = []
var _held_type: Array[int] = []
var _held_since: Array[float] = []
var _prev_state: Array[int] = []
var _prev_pos: Array[Vector3] = []
var _stuck_run: Array[float] = []
var _stuck_longest: Array[float] = []
var _stuck_long_total: Array[float] = []
var _stuck_long_count: Array[int] = []
var _deaths: Array[int] = []

# 地上的書與箱子：instance id → { kind, t }
var _pickups_on_field := {}
var _book_wait: Array[float] = []
var _box_wait: Array[float] = []


## GameManager 建場景前呼叫：驗參數（只驗一次）、決定這是第幾場、固定亂數種子。
## 參數不合法就報錯、結束程式並回傳 false。
func prepare_match() -> bool:
	if not _parsed:
		if not _parse_arguments():
			return false
		_parsed = true
		_run_started_ms = Time.get_ticks_msec()
	_index += 1
	seed(_index)
	return true


func _parse_arguments() -> bool:
	var arguments := OS.get_cmdline_user_args()
	if not (SIM_FLAG in arguments):
		return _reject("有 --sim 開頭的參數但沒有 --sim 本身：%s" % [arguments])
	if AUTOTEST_FLAG in arguments:
		return _reject("--sim 不能跟 --autotest 一起用")
	var count_text := ""
	var cooldown_text := ""
	for argument in arguments:
		if argument == SIM_FLAG:
			continue
		if not argument.begins_with(SIM_FLAG):
			continue
		if argument.begins_with(COOLDOWN_FLAG + "="):
			if cooldown_text != "":
				return _reject("--sim-cooldown 給了不只一次")
			cooldown_text = argument.trim_prefix(COOLDOWN_FLAG + "=")
			continue
		if not argument.begins_with(MATCHES_FLAG + "="):
			return _reject("不認得的模擬參數：%s（只有 --sim、--sim-matches=N、--sim-cooldown=秒數）" % argument)
		if count_text != "":
			return _reject("--sim-matches 給了不只一次")
		count_text = argument.trim_prefix(MATCHES_FLAG + "=")
	if count_text == "":
		return _reject("模擬要指定場數：--sim-matches=N")
	if not count_text.is_valid_int() or count_text.to_int() < 1 or count_text.to_int() > MAX_MATCHES:
		return _reject("--sim-matches 要是 1～%d 的整數，收到：%s" % [MAX_MATCHES, count_text])
	_total = count_text.to_int()
	if cooldown_text != "":
		if not cooldown_text.is_valid_float() or cooldown_text.to_float() < 0.5 or cooldown_text.to_float() > 10.0:
			return _reject("--sim-cooldown 要是 0.5～10 的秒數，收到：%s" % cooldown_text)
		Cfg.data.slash_cooldown = cooldown_text.to_float()
		_cooldown_tag = "_cd" + cooldown_text
	# 有畫面的那一場是拿來截圖的，截圖檔名只帶秒數，多場會互相蓋掉。
	if DisplayServer.get_name() != "headless" and _total != 1:
		return _reject("有畫面（沒加 --headless）時只能跑一場：--sim-matches=1")
	return true


func _reject(message: String) -> bool:
	push_error("[sim] 參數不合法：" + message)
	# 這時這個節點還沒進場景樹（get_tree() 是 null），從主迴圈拿 SceneTree 來結束。
	(Engine.get_main_loop() as SceneTree).quit(BAD_ARGUMENT_EXIT_CODE)
	return false


func _ready() -> void:
	_gm = get_parent() as GameManager
	assert(_gm != null, "Sim 必須掛在 GameManager 底下")
	_cfg = Cfg.data
	_match = _gm.match_manager
	_chars = _gm.characters
	assert(MODE_NAMES.has(_cfg.pickup_mode), "不認得的撿取模式：%d" % _cfg.pickup_mode)
	_windowed = DisplayServer.get_name() != "headless"
	# 比所有人都早跑：每幀先推時鐘、記下大家這一幀開始時的狀態。
	process_priority = -100
	_match_started_ms = Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	for character in _chars:
		assert(not character.is_local_player, "模擬時不該有本機玩家")
		assert(_find_ai(character), "模擬時每一隻都要有 AIController：%s" % character.display_name)
		_kills.append(0)
		_deaths.append(0)
		_anchor.append(0.0)
		_life_start.append(0.0)
		_alive_time.append(0.0)
		_idle_intervals.append([])
		_idle_censored.append([])
		_idle_long_time.append(0.0)
		_held_type.append(-1)
		_held_since.append(0.0)
		_prev_state.append(character.state)
		_prev_pos.append(character.global_position)
		_stuck_run.append(0.0)
		_stuck_longest.append(0.0)
		_stuck_long_total.append(0.0)
		_stuck_long_count.append(0)
	for type in PowerItem.all_types():
		_item_used[type] = 0
		_item_lost_on_death[type] = 0
		_item_hold_times[type] = []
	GameEvents.slash_started.connect(_on_slash_started)
	GameEvents.slash_landed.connect(_on_slash_landed)
	GameEvents.character_died.connect(_on_character_died)
	GameEvents.zone_killed.connect(_on_zone_killed)
	GameEvents.pit_killed.connect(_on_pit_killed)
	GameEvents.character_respawned.connect(_on_character_respawned)
	GameEvents.book_acquired.connect(_on_book_acquired)
	GameEvents.item_acquired.connect(_on_item_acquired)
	GameEvents.item_used.connect(_on_item_used)
	GameEvents.shield_blocked.connect(_on_shield_blocked)
	GameEvents.mine_triggered.connect(_on_mine_triggered)
	_match.match_ended.connect(_on_match_ended)
	_match.sudden_death_started.connect(func(_fighters: Array[SlimeCharacter]) -> void: _overtime = true)
	var director := _gm.finisher_director
	director.orb_warned.connect(_on_orb_warned)
	director.orb_spawned.connect(_on_orb_spawned)
	director.orb_struck.connect(_on_orb_struck)
	director.finisher_gained.connect(_on_finisher_gained)
	director.finisher_ended.connect(_on_finisher_ended)
	GameEvents.slash_landed.connect(_on_finisher_landed)
	print("[sim] 第 %d/%d 場開始（模式 %s，種子 %d）" % [_index, _total, _mode_name(), _index])


func _find_ai(character: SlimeCharacter) -> bool:
	for child in character.get_children():
		if child is AIController:
			return true
	return false


func _process(delta: float) -> void:
	if _ended:
		_after_end += delta
		if _after_end >= RESTART_DELAY and not _restarting:
			_restarting = true
			_next_match()
		return
	_clock += delta
	_frames += 1
	_delta_min = minf(_delta_min, delta)
	_delta_max = maxf(_delta_max, delta)
	if not is_equal_approx(Engine.time_scale, 1.0):
		_slowmo_frames += 1
	for i in _chars.size():
		var character := _chars[i]
		_track_stuck(i, character, delta)
		_prev_state[i] = character.state
		_prev_pos[i] = character.global_position
	_track_pickups_on_field()
	if _windowed and _clock >= _next_shot:
		_shoot(int(round(_next_shot)))
		_next_shot += SHOT_INTERVAL
	if _clock > MATCH_TIME_CAP:
		push_error("[sim] 第 %d 場超過 %.0f 秒還沒結束（加時賽卡住？），中止這一場" % [_index, MATCH_TIME_CAP])
		_aborted = true
		_finish_match()


# ---------- 事件 ----------

func _on_slash_started(character: SlimeCharacter, _target: Vector3) -> void:
	if _ignored():
		return
	_slashes += 1
	_action(character)


func _on_slash_landed(attacker: SlimeCharacter, _center: Vector3, victims: Array, _kills_count: int) -> void:
	if _ended:
		return
	# 比賽已經分出勝負：只收決勝那一下的落地（它在 match_ended 之後才發），同一幀別人的落地不算。
	if _match.state == MatchManager.State.ENDED:
		if _final_landing_seen or attacker != _match.winner or _kills_count <= 0:
			return
		_final_landing_seen = true
	# 三連斬那幾下攻擊圈本來就放大，扣掉三連斬的倍數才看得出有沒有「變大」。
	var finisher_scale := _cfg.finisher_radius_scale if attacker.slash.last_cast_was_finisher() else 1.0
	var grown := attacker.slash.cast_radius() > _cfg.slash_radius * finisher_scale + 0.001
	if grown:
		_grown_casts += 1
	if victims.is_empty():
		return
	_hit_landings += 1
	_victims_total += victims.size()
	_hit_times.append(_clock)
	if grown:
		_grown_hit_landings += 1
		_grown_victims += victims.size()


func _on_zone_killed(_victim: SlimeCharacter, killer: SlimeCharacter) -> void:
	if _ended or _match.state == MatchManager.State.ENDED:
		return
	_zone_outs += 1
	if killer != null:
		_ring_out_kills += 1


func _on_pit_killed(_victim: SlimeCharacter, killer: SlimeCharacter) -> void:
	if _ended or _match.state == MatchManager.State.ENDED:
		return
	_pit_deaths += 1
	if killer != null:
		_pit_kills += 1


func _on_character_died(victim: SlimeCharacter, killer: SlimeCharacter) -> void:
	if _ended:
		return
	# 比賽已經分出勝負：只收決勝那一殺（MatchManager 有替他加到擊殺數的那一次）。
	if _match.state == MatchManager.State.ENDED:
		if killer == null or killer.kills <= _kills[_chars.find(killer)]:
			return
	var v := _chars.find(victim)
	assert(v >= 0, "死掉的角色不在名單裡")
	_deaths[v] += 1
	if killer == null:
		_zone_deaths += 1
	else:
		var k := _chars.find(killer)
		assert(k >= 0, "擊殺者不在名單裡")
		_slash_kills += 1
		_kills[k] += 1
		_kill_log.append([_clock, k])
		_update_leader()
	# 身上的道具死掉就沒了。
	if _held_type[v] >= 0:
		_item_lost_on_death[_held_type[v]] += 1
		_held_type[v] = -1
	_close_life(v)


func _on_character_respawned(character: SlimeCharacter) -> void:
	if _ignored():
		return
	var i := _chars.find(character)
	_anchor[i] = _clock
	_life_start[i] = _clock


func _on_book_acquired(character: SlimeCharacter, _book_type: int) -> void:
	if _ignored():
		return
	_books += 1
	_action(character)


func _on_item_acquired(character: SlimeCharacter, item_type: int) -> void:
	if _ignored():
		return
	_boxes += 1
	var i := _chars.find(character)
	_held_type[i] = item_type
	_held_since[i] = _clock
	_action(character)


func _on_item_used(character: SlimeCharacter, item_type: int) -> void:
	if _ignored():
		return
	var i := _chars.find(character)
	_item_used[item_type] += 1
	(_item_hold_times[item_type] as Array).append(_clock - _held_since[i])
	_held_type[i] = -1
	_action(character)
	if item_type == PowerItem.Type.QUAKE:
		_quake_uses += 1
		_count_quake_pushes(i)


func _on_shield_blocked(_defender: SlimeCharacter, _attacker: SlimeCharacter) -> void:
	if not _ignored():
		_shield_blocks += 1


func _on_mine_triggered(_victim: SlimeCharacter, _placer: SlimeCharacter, _at: Vector3) -> void:
	if not _ignored():
		_mine_triggers += 1


func _on_orb_warned(_point: Vector3) -> void:
	if not _ignored():
		_orbs_warned += 1


func _on_orb_spawned(_orb: FinisherOrb) -> void:
	if not _ignored():
		_orbs_spawned += 1


func _on_orb_struck(_orb: FinisherOrb, _attacker: SlimeCharacter, hits_left: int) -> void:
	if _ignored():
		return
	_orb_hits += 1
	if hits_left <= 0:
		_orbs_broken += 1
		_orb_break_times.append(_clock)


func _on_finisher_gained(character: SlimeCharacter) -> void:
	if _ignored():
		return
	_finishers_gained += 1
	_finisher_since[character] = _clock


func _on_finisher_ended(character: SlimeCharacter, reason: int) -> void:
	if _ignored():
		return
	_finisher_ended[Finisher.EndReason.keys()[reason].to_lower()] += 1
	if _finisher_since.has(character):
		_finisher_hold_times.append(_clock - float(_finisher_since[character]))
		_finisher_since.erase(character)


## 三連斬那幾下落地：幾下、幾下有打中人、打死幾個（決勝那一下在分出勝負之後才發，照樣算）。
func _on_finisher_landed(attacker: SlimeCharacter, _center: Vector3, victims: Array, kills_count: int) -> void:
	if _ended or not attacker.slash.last_cast_was_finisher():
		return
	_finisher_landings += 1
	if not victims.is_empty():
		_finisher_hit_landings += 1
	_finisher_kills += kills_count


## MatchManager 比我們早接上 character_died，決勝那一殺會在我們記到之前就發 match_ended；
## 延到這一幀最後再收尾，那一殺（同一下打中的其他人也一樣）才會記進來。
func _on_match_ended(_winner: SlimeCharacter) -> void:
	_finish_match.call_deferred()


# ---------- 量測細節 ----------

## 已經收尾，或比賽已經分出勝負（收尾延到這一幀最後，這段時間的事件不算進這一場）。
func _ignored() -> bool:
	return _ended or _match.state == MatchManager.State.ENDED


## 主動行動（出手、用道具、撿書、撿箱子）：結束上一段「沒事做」。
func _action(character: SlimeCharacter) -> void:
	var i := _chars.find(character)
	assert(i >= 0, "行動的角色不在名單裡")
	if _anchor[i] < 0.0:
		push_error("[sim] %s 死著卻有主動行動" % character.display_name)
		return
	var gap := _clock - _anchor[i]
	(_idle_intervals[i] as Array).append(gap)
	if gap > LONG_IDLE:
		_idle_long_time[i] += gap
	_anchor[i] = _clock


## 這條命結束（死亡或比賽結束）：最後一段沒等到下一個行動的空檔另外記。
func _close_life(i: int) -> void:
	if _anchor[i] < 0.0:
		return
	var gap := _clock - _anchor[i]
	(_idle_censored[i] as Array).append(gap)
	if gap > LONG_IDLE:
		_idle_long_time[i] += gap
	_alive_time[i] += _clock - _life_start[i]
	_anchor[i] = -1.0


## 擊殺數唯一最高的人換了才算換人；同分不算。
func _update_leader() -> void:
	var best := -1
	var best_kills := -1
	var tied := false
	for i in _kills.size():
		if _kills[i] > best_kills:
			best_kills = _kills[i]
			best = i
			tied = false
		elif _kills[i] == best_kills:
			tied = true
	if tied or best == _leader:
		return
	if _leader >= 0:
		_lead_changes += 1
	_leader = best


## 震地剛用掉：數有幾個人這一幀開始時站在地上、在範圍內，現在變成被擊飛。
func _count_quake_pushes(user: int) -> void:
	var center := _prev_pos[user]
	for i in _chars.size():
		if i == user:
			continue
		if _chars[i].state != SlimeCharacter.State.KNOCKBACK:
			continue
		if not (_prev_state[i] in GROUNDED_STATES):
			continue
		var offset := _prev_pos[i] - center
		offset.y = 0.0
		if offset.length() <= _cfg.quake_radius + 0.05:
			_quake_pushed += 1


func _track_stuck(i: int, character: SlimeCharacter, delta: float) -> void:
	var moved := character.global_position - _prev_pos[i]
	moved.y = 0.0
	var free := character.state == SlimeCharacter.State.FREE and not character.controls_locked
	if free and delta > 0.0 and moved.length() / delta < STUCK_SPEED:
		_stuck_run[i] += delta
		return
	_end_stuck_run(i)


func _end_stuck_run(i: int) -> void:
	var run := _stuck_run[i]
	_stuck_run[i] = 0.0
	_stuck_longest[i] = maxf(_stuck_longest[i], run)
	if run >= STUCK_MIN:
		_stuck_long_total[i] += run
		_stuck_long_count[i] += 1


func _track_pickups_on_field() -> void:
	var seen := {}
	for node in get_tree().get_nodes_in_group(BookPickup.GROUP):
		seen[node.get_instance_id()] = "book"
	for node in get_tree().get_nodes_in_group(ItemBox.GROUP):
		seen[node.get_instance_id()] = "box"
	for id: int in seen:
		if not _pickups_on_field.has(id):
			var node := instance_from_id(id) as Node3D
			_pickups_on_field[id] = {"kind": seen[id], "t": _clock, "pos": node.global_position}
	for id: int in _pickups_on_field.keys():
		if seen.has(id):
			continue
		var entry: Dictionary = _pickups_on_field[id]
		var wait: float = _clock - entry["t"]
		if entry["kind"] == "book":
			_book_wait.append(wait)
		else:
			_box_wait.append(wait)
		_pickups_on_field.erase(id)


func _shoot(second: int) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := ProjectSettings.globalize_path(OUT_DIR + "sim_%s_%d.png" % [_mode_name(), second])
	var error := image.save_png(path)
	if error != OK:
		push_error("[sim] 截圖失敗：%s（%s）" % [path, error_string(error)])


# ---------- 一場結束 ----------

func _finish_match() -> void:
	if _ended:
		return
	_ended = true
	_duration = _clock
	for i in _chars.size():
		_close_life(i)
		_end_stuck_run(i)
	# 自己數的擊殺要跟角色身上的一致，不一致代表事件漏聽或重複。
	for i in _chars.size():
		if _kills[i] != _chars[i].kills:
			push_error("[sim] 第 %d 場 %s 擊殺數對不上：事件數 %d，角色身上 %d" % [_index, _chars[i].display_name, _kills[i], _chars[i].kills])
	var record := _build_record()
	_results.append(record)
	print("[sim] 第 %d 場結束：%.1f 秒，冠軍 %s %d 殺，時間到=%s，真實耗時 %.2f 秒" % [
		_index, _duration, record["winner_name"], record["winner_kills"], record["time_up"],
		record["real_seconds"],
	])


func _next_match() -> void:
	if _index < _total:
		get_tree().reload_current_scene()
		return
	_write_results()


func _build_record() -> Dictionary:
	var minutes := _duration / 60.0
	var winner_index := _chars.find(_match.winner) if _match.winner != null else -1
	var final_kills: Array[int] = _kills.duplicate()
	var sorted_kills := final_kills.duplicate()
	sorted_kills.sort()

	# 命中空檔
	var gaps: Array[float] = []
	for i in range(1, _hit_times.size()):
		gaps.append(_hit_times[i] - _hit_times[i - 1])
	var segments: Array[float] = []
	var last := 0.0
	for t in _hit_times:
		segments.append(t - last)
		last = t
	segments.append(_duration - last)
	var long_gap_time := 0.0
	var longest_stretch := 0.0
	for segment in segments:
		longest_stretch = maxf(longest_stretch, segment)
		if segment > LONG_HIT_GAP:
			long_gap_time += segment

	# 半場領先者
	var half_time := minf(HALF_TIME, _duration * 0.5)
	var half_kills: Array[int] = []
	half_kills.resize(_chars.size())
	half_kills.fill(0)
	for entry: Array in _kill_log:
		if entry[0] <= half_time:
			half_kills[entry[1]] += 1
	var half_leader := _unique_top(half_kills)

	# 每隻角色
	var per_character: Array = []
	var all_idle: Array[float] = []
	for i in _chars.size():
		var intervals: Array = _idle_intervals[i]
		for gap in intervals:
			all_idle.append(gap)
		per_character.append({
			"name": _chars[i].display_name,
			"kills": _kills[i],
			"deaths": _deaths[i],
			"alive_time": _alive_time[i],
			"idle_intervals": intervals.size(),
			"idle_mean": _mean(intervals),
			"idle_over_4s_count": _count_over(intervals, LONG_IDLE),
			"idle_censored": _idle_censored[i],
			"idle_long_time": _idle_long_time[i],
			"idle_long_time_ratio": _idle_long_time[i] / maxf(_alive_time[i], 0.001),
			"stuck_longest": _stuck_longest[i],
			"stuck_over_2s_count": _stuck_long_count[i],
			"stuck_over_2s_time": _stuck_long_total[i],
		})
	var alive_total := 0.0
	var idle_long_total := 0.0
	for i in _chars.size():
		alive_total += _alive_time[i]
		idle_long_total += _idle_long_time[i]

	var item_used := {}
	var item_lost := {}
	var item_hold := {}
	for type in PowerItem.all_types():
		var key := _item_key(type)
		item_used[key] = _item_used[type]
		item_lost[key] = _item_lost_on_death[type]
		item_hold[key] = _item_hold_times[type]
	var still_on_field := []
	for id: int in _pickups_on_field:
		var entry: Dictionary = _pickups_on_field[id]
		var pos: Vector3 = entry["pos"]
		still_on_field.append({
			"kind": entry["kind"], "age": _duration - float(entry["t"]),
			"x": pos.x, "z": pos.z, "inside_zone_at_end": _gm.safe_zone.is_inside(pos),
			"zone_radius_at_end": _gm.safe_zone.radius,
		})
	var still_held := 0
	for type in _held_type:
		if type >= 0:
			still_held += 1

	return {
		"index": _index,
		"seed": _index,
		"duration": _duration,
		"frames": _frames,
		"delta_min": _delta_min,
		"delta_max": _delta_max,
		"match_timer_elapsed": _cfg.match_duration - _match.time_left,
		"slowmo_frames": _slowmo_frames,
		"real_seconds": (Time.get_ticks_msec() - _match_started_ms) / 1000.0,
		"aborted": _aborted,
		"time_up": _match.time_left <= 0.0,
		"overtime": _overtime,
		"winner_index": winner_index,
		"winner_name": _chars[winner_index].display_name if winner_index >= 0 else "",
		"winner_kills": _kills[winner_index] if winner_index >= 0 else -1,
		"final_kills": final_kills,
		"kill_spread": sorted_kills[sorted_kills.size() - 1] - sorted_kills[0],
		"slashes": _slashes,
		"hit_landings": _hit_landings,
		"victims": _victims_total,
		"slash_kills": _slash_kills,
		"zone_deaths": _zone_deaths,
		"zone_outs": _zone_outs,
		"ring_out_kills": _ring_out_kills,
		"pit_deaths": _pit_deaths,
		"pit_kills": _pit_kills,
		"slashes_per_min": _slashes / minutes,
		"hits_per_min": _hit_landings / minutes,
		"kills_per_min": _slash_kills / minutes,
		"hit_rate": float(_hit_landings) / maxf(_slashes, 1.0),
		"hit_gap_mean": _mean(gaps),
		"hit_gap_max": _max(gaps),
		"no_hit_longest_incl_edges": longest_stretch,
		"long_gap_time_ratio": long_gap_time / maxf(_duration, 0.001),
		"lead_changes": _lead_changes,
		"half_time": half_time,
		"half_leader": half_leader,
		"comeback": half_leader >= 0 and half_leader != winner_index,
		"idle_mean": _mean(all_idle),
		"idle_over_4s_share": float(_count_over(all_idle, LONG_IDLE)) / maxf(all_idle.size(), 1.0),
		"idle_long_time_ratio": idle_long_total / maxf(alive_total, 0.001),
		"books_picked": _books,
		"boxes_picked": _boxes,
		"items_used": item_used,
		"items_lost_on_death": item_lost,
		"items_still_held_at_end": still_held,
		"item_hold_times": item_hold,
		"shield_blocks": _shield_blocks,
		"mine_triggers": _mine_triggers,
		"quake_uses": _quake_uses,
		"quake_pushed": _quake_pushed,
		"grown_casts": _grown_casts,
		"grown_hit_landings": _grown_hit_landings,
		"grown_victims": _grown_victims,
		"orbs_warned": _orbs_warned,
		"orbs_spawned": _orbs_spawned,
		"orb_hits": _orb_hits,
		"orbs_broken": _orbs_broken,
		"orb_break_times": _orb_break_times,
		"finishers_gained": _finishers_gained,
		"finisher_landings": _finisher_landings,
		"finisher_hit_landings": _finisher_hit_landings,
		"finisher_kills": _finisher_kills,
		"finisher_ended": _finisher_ended,
		"finisher_hold_times": _finisher_hold_times,
		"book_wait": _book_wait,
		"box_wait": _box_wait,
		"pickups_left_on_field": still_on_field,
		"characters": per_character,
	}


func _write_results() -> void:
	var summary := _summarize()
	var data := {
		"mode": _mode_name(),
		"slash_cooldown": _cfg.slash_cooldown,
		"matches_requested": _total,
		"matches_run": _results.size(),
		"windowed": _windowed,
		"total_real_seconds": (Time.get_ticks_msec() - _run_started_ms) / 1000.0,
		"summary": summary,
		"matches": _results,
	}
	var suffix := "_windowed" if _windowed else ""
	var path := ProjectSettings.globalize_path(OUT_DIR + "sim_%s%s%s.json" % [_mode_name(), _cooldown_tag, suffix])
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("[sim] 寫不出結果檔 %s：%s" % [path, error_string(FileAccess.get_open_error())])
		get_tree().quit(FAILED_EXIT_CODE)
		return
	file.store_string(JSON.stringify(data, "  "))
	file.close()
	print("[sim] 完成 %d 場，結果寫到 %s（真實總耗時 %.1f 秒）" % [_results.size(), path, data["total_real_seconds"]])
	get_tree().quit(0)


## 每個數字欄位跨場的平均、中位數、最小、最大；比例類另外算。
func _summarize() -> Dictionary:
	var scalar_keys := [
		"duration", "real_seconds", "winner_kills", "kill_spread",
		"slashes_per_min", "hits_per_min", "kills_per_min", "hit_rate",
		"hit_gap_mean", "hit_gap_max", "no_hit_longest_incl_edges", "long_gap_time_ratio",
		"lead_changes", "idle_mean", "idle_over_4s_share", "idle_long_time_ratio",
		"books_picked", "boxes_picked", "shield_blocks", "mine_triggers", "quake_uses",
		"quake_pushed", "grown_casts", "grown_hit_landings", "slash_kills", "zone_deaths", "zone_outs", "ring_out_kills",
		"pit_deaths", "pit_kills",
		"orbs_spawned", "orbs_broken", "orb_hits", "finishers_gained", "finisher_landings", "finisher_kills",
	]
	var summary := {}
	for key: String in scalar_keys:
		var values: Array[float] = []
		for record in _results:
			values.append(float(record[key]))
		summary[key] = _stats(values)
	var n := float(maxi(_results.size(), 1))
	var time_up := 0
	var overtime := 0
	var aborted := 0
	var half_leader_matches := 0
	var comebacks := 0
	var slash_kills := 0
	var zone_deaths := 0
	var slowmo_frames := 0
	var max_timer_error := 0.0
	var item_totals := {}
	var item_lost := {}
	for type in PowerItem.all_types():
		item_totals[_item_key(type)] = 0
		item_lost[_item_key(type)] = 0
	var book_waits: Array[float] = []
	var box_waits: Array[float] = []
	var pooled_idle: Array[float] = []
	var stuck_runs := 0
	var stuck_longest := 0.0
	for record in _results:
		if record["time_up"]:
			time_up += 1
		if record["overtime"]:
			overtime += 1
		if record["aborted"]:
			aborted += 1
		if record["half_leader"] >= 0:
			half_leader_matches += 1
			if record["comeback"]:
				comebacks += 1
		slash_kills += record["slash_kills"]
		zone_deaths += record["zone_deaths"]
		slowmo_frames += record["slowmo_frames"]
		if not record["overtime"]:
			max_timer_error = maxf(max_timer_error, absf(record["duration"] - record["match_timer_elapsed"]))
		for key: String in item_totals:
			item_totals[key] += record["items_used"][key]
			item_lost[key] += record["items_lost_on_death"][key]
		for wait in record["book_wait"]:
			book_waits.append(wait)
		for wait in record["box_wait"]:
			box_waits.append(wait)
		for character: Dictionary in record["characters"]:
			stuck_runs += character["stuck_over_2s_count"]
			stuck_longest = maxf(stuck_longest, character["stuck_longest"])
	var deaths := maxf(slash_kills + zone_deaths, 1.0)
	summary["matches"] = _results.size()
	summary["time_up_ratio"] = time_up / n
	summary["overtime_ratio"] = overtime / n
	summary["aborted"] = aborted
	summary["half_leader_matches"] = half_leader_matches
	summary["comeback_ratio"] = float(comebacks) / maxf(half_leader_matches, 1.0)
	summary["death_by_slash_ratio"] = slash_kills / deaths
	summary["death_by_zone_ratio"] = zone_deaths / deaths
	summary["slowmo_frames_total"] = slowmo_frames
	summary["max_timer_error_seconds"] = max_timer_error
	summary["items_used_per_match"] = _divide_all(item_totals, n)
	summary["items_lost_on_death_per_match"] = _divide_all(item_lost, n)
	summary["book_wait"] = _stats(book_waits)
	summary["box_wait"] = _stats(box_waits)
	summary["stuck_runs_over_2s_total"] = stuck_runs
	summary["stuck_longest"] = stuck_longest
	return summary


# ---------- 小工具 ----------

func _mode_name() -> String:
	return MODE_NAMES[_cfg.pickup_mode]


func _item_key(type: int) -> String:
	return PowerItem.Type.keys()[type].to_lower()


func _unique_top(values: Array[int]) -> int:
	var best := -1
	var best_value := -1
	var tied := false
	for i in values.size():
		if values[i] > best_value:
			best_value = values[i]
			best = i
			tied = false
		elif values[i] == best_value:
			tied = true
	return -1 if tied else best


func _mean(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var total := 0.0
	for value in values:
		total += float(value)
	return total / values.size()


func _max(values: Array) -> float:
	var best := 0.0
	for value in values:
		best = maxf(best, float(value))
	return best


func _count_over(values: Array, limit: float) -> int:
	var count := 0
	for value in values:
		if float(value) > limit:
			count += 1
	return count


func _stats(values: Array[float]) -> Dictionary:
	if values.is_empty():
		return {"n": 0}
	var sorted := values.duplicate()
	sorted.sort()
	var middle := sorted.size() / 2
	var median: float = sorted[middle]
	if sorted.size() % 2 == 0:
		median = (sorted[middle - 1] + sorted[middle]) * 0.5
	return {
		"n": sorted.size(),
		"mean": _mean(sorted),
		"median": median,
		"min": sorted[0],
		"max": sorted[sorted.size() - 1],
	}


func _divide_all(values: Dictionary, divisor: float) -> Dictionary:
	var result := {}
	for key: String in values:
		result[key] = values[key] / divisor
	return result
