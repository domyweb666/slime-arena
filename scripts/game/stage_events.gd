class_name StageEvents
extends Node3D
## 場地事件：每場隨機來一次（地板塌陷／強風／草叢起火三選一），時間與數字在 GameConfig 的「場地事件」。
## 流程：開場排好「哪一種、第幾秒開始」→ 開始前 stage_event_announce_time 秒發預告（HUD 跳事件名稱與一句說明）
## → 事件開始 → 結束。時間會盡量避開縮圈正在縮的那幾秒（整段連同預告都不跟縮圈重疊，排不開才不管）。
## 對戰計時停住時（自動試玩的單項測試會把 MatchManager 關掉）不自動排事件；測試直接呼叫 announce() 或 start_*() 指定事件。
##  - 地板塌陷：安全區內隨機幾小塊地板（場地格子，相連 1～pit_max_cells 格）先裂開閃警告，再變成坑（StagePit），過一陣子長回來。
##    不挑草叢、木箱、出生點、靠牆那一圈、地上有技能書或問號箱的格子，所有坑加起來不超過安全區面積的 pit_max_zone_ratio。
##    坑在地上走不過去（碰撞層 StagePit.LAYER：走路、暈眩、蓄勢、落地硬直時撞得到；被擊飛時撞不到，會飛進去），
##    身體中心進到坑裡、又離地夠低（被擊飛落進去、跳斬落進去、坑開在腳下）：扣 pit_fall_damage、從最近的坑邊彈出來。
##  - 強風：全場往同一個隨機方向推（站著、走路、暈眩時推 wind_walk_speed，被擊飛時推 wind_knockback_speed）。
##    推的時候會撞牆、撞木箱、撞坑（撞牆照舊不扣血）。跳斬在空中不受影響（落點照瞄的地方）。
##  - 草叢起火：隨機一到兩叢草先冒煙、再燒（GrassFire）。燒的時候藏不了人、站在裡面的人每隔一段時間扣血；燒完草沒了，過一陣子長回來。
## 坑（裂開中也算）、冒煙或燒著的草叢都算「危險區」（hazard_at）：AI 會繞開、離開；
## 復活點、技能書、問號箱（含地雷）落在坑上（含裂開中）就挪到最近的坑邊（這裡每幀檢查，不改 SafeZone 的挑點）；
## 掉坑彈出來的落點以安全區裡為優先。
## 掉坑、燒傷走自己的扣血（SlimeCharacter.take_stage_damage）：沒有攻擊者、不算任何人的擊殺、復活無敵中不扣。

enum Kind { PIT, WIND, FIRE }

## 預告的那一刻（HUD 跳提示）；seconds 是還有幾秒開始。
signal announced(kind: Kind, seconds: float)
## 事件開始。
signal started(kind: Kind)
## 事件主要的那段結束（坑開始長回來、風停、火燒完）。燒光的草、正在收的坑之後自己收尾。
signal finished(kind: Kind)
## 有人掉進坑（已經扣完血、正在彈出來）。
signal pit_fallen(character: SlimeCharacter)

const GROUP := &"stage_events"
const ALL_KINDS: Array[Kind] = [Kind.PIT, Kind.WIND, Kind.FIRE]
## 排時間時隨機試幾次（找不到不跟縮圈重疊的時間就隨便挑一個）。
const SCHEDULE_TRIES := 40
## 離地超過這個高度（跳斬在空中、被擊飛彈在半空）就不會掉進坑。
const PIT_FALL_MAX_HEIGHT := 0.5
## 掉坑後多久內不會再掉一次（正在彈出來）。
const PIT_FALL_COOLDOWN := 1.0
## 彈出來的落點離坑邊多遠（身體半徑之外再多留這麼多，公尺）。
const PIT_EXIT_CLEARANCE := 0.15
## 挑坑的格子：離出生點至少這麼遠、離地上的技能書／問號箱／地雷至少這麼遠（公尺，從格子中心算）。
const PIT_SPAWN_CLEARANCE := 1.6
const PIT_PICKUP_CLEARANCE := 1.0
## 不同的坑之間至少隔幾格（Chebyshev 距離，3 = 中間至少空兩格），彈出來才不會又落進隔壁的坑。
const PIT_MIN_GAP_CELLS := 3
## 掉坑時噴的煙（assets/vfx 底下的資料夾名）與寬度（公尺）。
const PIT_FALL_VFX := "dust-puff"
const PIT_FALL_VFX_WIDTH := 1.8
## 坑塌下去那一下的聲音（沿用落地重擊，低一點）。
const PIT_OPEN_SOUND := &"land"
const PIT_OPEN_PITCH := 0.6
## 起風的聲音（沿用空中風切，低一點長一點）。
const WIND_SOUND := &"whoosh"
const WIND_PITCH := 0.6
## 預告的提示音（沿用介面拒絕音，低一點、小聲一點，聽起來像警告）。
const ANNOUNCE_SOUND := &"deny"
const ANNOUNCE_VOLUME_DB := -4.0
const ANNOUNCE_PITCH := 0.75
## 自己掉坑、被火燒的受擊音（跟圈外扣血一樣小聲一點）。
const HURT_SOUND := &"hurt"
const HURT_VOLUME_DB := -4.0

## 強風的方向（水平、長度 1）。預告強風時就決定好（HUD 預告要畫箭頭），開始時照這個吹；測試可以在開始前改。
var wind_direction := Vector3.RIGHT

var _cfg: GameConfig
var _match: MatchManager
var _zone: SafeZone
var _arena: Arena
var _characters: Array[SlimeCharacter] = []
## 這場排好的事件。
var _scheduled_kind := Kind.PIT
var _scheduled_start := 0.0
var _schedule_used := false
## 預告中的事件：還有幾秒開始（< 0 代表沒在預告）。
var _announce_left := -1.0
var _announce_kind := Kind.PIT
## 正在進行的事件主段還剩幾秒（< 0 代表沒有）。
var _active_kind := Kind.PIT
var _active_left := -1.0
var _active_elapsed := 0.0
var _pit_sound_played := false
var _wind_left := 0.0
var _wind_lines: WindLines
var _pits: Array[StagePit] = []
var _fires: Array[GrassFire] = []
var _fire_clock := 0.0
## 角色 → 掉坑冷卻還剩幾秒。
var _fall_cooldown: Dictionary = {}


## 這個點（只看 XZ）離危險區（坑、冒煙或燒著的草）不到 margin 公尺（在裡面也算）。
## 隨機挑點的地方與 AI 用它避開。場上沒有 StageEvents（例如其他場景）就一律不算。
static func hazard_at(tree: SceneTree, point: Vector3, margin: float) -> bool:
	var events := tree.get_first_node_in_group(GROUP) as StageEvents
	if events == null:
		return false
	return events.is_hazard(point, margin)


func setup(match_manager: MatchManager, safe_zone: SafeZone, arena: Arena, characters: Array[SlimeCharacter]) -> void:
	_match = match_manager
	_zone = safe_zone
	_arena = arena
	_characters = characters


func _ready() -> void:
	assert(_match != null and _zone != null and _arena != null and not _characters.is_empty(), "StageEvents 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data
	_validate_config()
	add_to_group(GROUP)
	# 角色移動完（優先序 0）才算掉坑、吹風、燒傷。
	process_priority = 10
	GameEvents.character_respawned.connect(_on_character_respawned)
	_schedule()


func _process(delta: float) -> void:
	_update_schedule()
	if _announce_left >= 0.0:
		_announce_left -= delta
		if _announce_left < 0.0:
			_begin(_announce_kind)
	if _active_left >= 0.0:
		_update_active(delta)
	_tick_fall_cooldowns(delta)
	_drop_finished()
	_move_off_pits()
	if _match.is_running():
		_check_pit_falls()
		_apply_wind(delta)
		_apply_fire(delta)
	_update_collision_masks()


# ---------- 給別人問的 ----------

## 這場排好的事件種類與開始時間（對戰開始後第幾秒）。
func scheduled_kind() -> Kind:
	return _scheduled_kind


func scheduled_start() -> float:
	return _scheduled_start


## 事件的名稱與一句說明（HUD 用）。
func title_of(kind: Kind) -> String:
	match kind:
		Kind.PIT:
			return "地板塌陷"
		Kind.WIND:
			return "強風"
		Kind.FIRE:
			return "草叢起火"
	assert(false, "不認得的場地事件：%d" % kind)
	return ""


func hint_of(kind: Kind) -> String:
	match kind:
		Kind.PIT:
			return "閃紅的地板快塌了，掉進坑扣 %d 血" % _cfg.pit_fall_damage
		Kind.WIND:
			return "全場往箭頭方向吹 %d 秒" % roundi(_cfg.wind_duration)
		Kind.FIRE:
			return "冒煙的草叢快燒起來了，待在裡面會一直扣血"
	assert(false, "不認得的場地事件：%d" % kind)
	return ""


## 事件進行中的說明（HUD 用）。
func active_hint_of(kind: Kind) -> String:
	match kind:
		Kind.PIT:
			return "坑走不過去，被打飛進去會扣血"
		Kind.WIND:
			return "順風走變快、逆風走變慢，被打飛會被吹偏"
		Kind.FIRE:
			return "燒著的草藏不了人，待在裡面一直扣血"
	assert(false, "不認得的場地事件：%d" % kind)
	return ""


## 正在預告嗎；預告的是哪一種、還有幾秒開始。
func is_announcing() -> bool:
	return _announce_left >= 0.0


func announcing_kind() -> Kind:
	return _announce_kind


func announce_time_left() -> float:
	return maxf(_announce_left, 0.0)


## 事件主段正在進行嗎；是哪一種、還剩幾秒。
func is_active() -> bool:
	return _active_left >= 0.0


func active_kind() -> Kind:
	return _active_kind


func active_time_left() -> float:
	return maxf(_active_left, 0.0)


func is_wind_blowing() -> bool:
	return _wind_left > 0.0


func get_pits() -> Array[StagePit]:
	return _pits


func get_fires() -> Array[GrassFire]:
	return _fires


## 這個點（只看 XZ）離危險區不到 margin 公尺（在裡面也算）。
func is_hazard(point: Vector3, margin: float) -> bool:
	for pit in _pits:
		if is_instance_valid(pit) and pit.is_hazard() and pit.distance_to_point(point) <= margin:
			return true
	for fire in _fires:
		if is_instance_valid(fire) and fire.is_hazard() and fire.distance_to_point(point) <= margin:
			return true
	return false


## 現在開著的坑裡，包含這個點（只看 XZ）的那一格；沒有就回傳 null。
func open_pit_at(point: Vector3) -> StagePit:
	for pit in _pits:
		if is_instance_valid(pit) and pit.is_open() and pit.contains(point):
			return pit
	return null


# ---------- 發事件 ----------

## 預告一個事件：HUD 跳提示，stage_event_announce_time 秒後開始（地點、方向這些照隨機挑；強風的方向現在就決定）。
## 已經有事件在預告或進行中就大聲報錯、不發（一場只該有一個）。
func announce(kind: Kind) -> void:
	if is_announcing() or is_active():
		push_error("[場地事件] 已經有事件在預告或進行中，不能再發：%s" % title_of(kind))
		return
	_announce_kind = kind
	_announce_left = _cfg.stage_event_announce_time
	if kind == Kind.WIND:
		wind_direction = _random_wind_direction()
	print("[場地事件] 預告：%s（%.0f 秒後開始，對戰第 %.1f 秒）" % [title_of(kind), _cfg.stage_event_announce_time, _elapsed()])
	Sfx.play(ANNOUNCE_SOUND, ANNOUNCE_VOLUME_DB, ANNOUNCE_PITCH)
	announced.emit(kind, _cfg.stage_event_announce_time)


## 地板塌陷：在這些場地格子開坑（測試直接指定；空的就照規則隨機挑）。
func start_pits(cells: Array[Vector2i] = []) -> void:
	if cells.is_empty():
		cells = _pick_pit_cells()
	if cells.is_empty():
		push_error("[場地事件] 地板塌陷：安全區裡挑不到可以塌的格子，這次不塌")
	for cell in cells:
		assert(
			cell.x >= 0 and cell.x < Arena.GRID_CELLS and cell.y >= 0 and cell.y < Arena.GRID_CELLS,
			"坑的格子超出場地：%s" % cell,
		)
		var pit := StagePit.new()
		pit.name = "StagePit"
		pit.setup(_arena.cell_size(), _cfg.pit_crack_time, _cfg.pit_open_time, _arena, cell)
		pit.position = _arena.cell_center(cell)
		add_child(pit)
		_pits.append(pit)
	_pit_sound_played = false
	_start_active(Kind.PIT, _cfg.pit_crack_time + _cfg.pit_open_time)
	print("[場地事件] 地板塌陷：%d 格 %s" % [cells.size(), cells])


## 強風：往 direction 吹（零向量就用 wind_direction）。
func start_wind(direction := Vector3.ZERO) -> void:
	if direction.length() > 0.001:
		wind_direction = Vector3(direction.x, 0.0, direction.z).normalized()
	if is_instance_valid(_wind_lines):
		_wind_lines.queue_free()
	_wind_lines = WindLines.new()
	_wind_lines.name = "WindLines"
	_wind_lines.setup(wind_direction, _cfg.arena_half_size)
	add_child(_wind_lines)
	_wind_left = _cfg.wind_duration
	Sfx.play(WIND_SOUND, 0.0, WIND_PITCH)
	_start_active(Kind.WIND, _cfg.wind_duration)
	print("[場地事件] 強風：往 (%.2f, %.2f) 吹" % [wind_direction.x, wind_direction.z])


## 草叢起火：燒這些草叢（測試直接指定；空的就照規則隨機挑一到兩叢）。
func start_fire(patches: Array[GrassPatch] = []) -> void:
	if patches.is_empty():
		patches = _pick_fire_patches()
	for patch in patches:
		assert(patch != null, "草叢起火：給了空的草叢")
		if _fire_of(patch) != null:
			push_error("[場地事件] 草叢起火：這叢已經在燒了，跳過")
			continue
		var fire := GrassFire.new()
		fire.name = "GrassFire"
		fire.setup(patch, _cfg.fire_smoke_time, _cfg.fire_burn_time, _cfg.fire_regrow_time)
		patch.add_child(fire)
		_fires.append(fire)
	_fire_clock = 0.0
	_start_active(Kind.FIRE, _cfg.fire_smoke_time + _cfg.fire_burn_time)
	print("[場地事件] 草叢起火：%d 叢" % patches.size())


## 照種類開始（地點、方向照隨機挑）。
func start(kind: Kind) -> void:
	match kind:
		Kind.PIT:
			start_pits()
		Kind.WIND:
			start_wind()
		Kind.FIRE:
			start_fire()


## 全部馬上收掉（坑、風、火，草長回原樣），預告也取消（測試清場用）。這場排好的自動事件不受影響。
func clear_all() -> void:
	_announce_left = -1.0
	_active_left = -1.0
	_wind_left = 0.0
	if is_instance_valid(_wind_lines):
		_wind_lines.queue_free()
	for pit in _pits:
		if is_instance_valid(pit):
			pit.remove_now()
	for fire in _fires:
		if is_instance_valid(fire):
			fire.remove_now()
	_pits.clear()
	_fires.clear()
	_fall_cooldown.clear()
	_update_collision_masks()


# ---------- 排程 ----------

## 開場排一次：三選一，開始時間在 [time_min, time_max] 裡隨機，盡量讓「預告～主段結束」不碰到縮圈正在縮的時段。
func _schedule() -> void:
	_scheduled_kind = ALL_KINDS[randi() % ALL_KINDS.size()]
	var span := _cfg.stage_event_announce_time + _main_duration(_scheduled_kind)
	_scheduled_start = randf_range(_cfg.stage_event_time_min, _cfg.stage_event_time_max)
	for i in SCHEDULE_TRIES:
		var candidate := randf_range(_cfg.stage_event_time_min, _cfg.stage_event_time_max)
		if not _overlaps_shrink(candidate - _cfg.stage_event_announce_time, candidate - _cfg.stage_event_announce_time + span):
			_scheduled_start = candidate
			break
	print("[場地事件] 這場排好：%s，第 %.1f 秒開始" % [title_of(_scheduled_kind), _scheduled_start])


## [from, to] 有沒有碰到任何一圈「開始縮～縮完」。
func _overlaps_shrink(from: float, to: float) -> bool:
	for k in _cfg.zone_round_shrink_at.size():
		if from < _cfg.zone_round_shrink_end_at[k] and to > _cfg.zone_round_shrink_at[k]:
			return true
	return false


func _main_duration(kind: Kind) -> float:
	match kind:
		Kind.PIT:
			return _cfg.pit_crack_time + _cfg.pit_open_time
		Kind.WIND:
			return _cfg.wind_duration
		Kind.FIRE:
			return _cfg.fire_smoke_time + _cfg.fire_burn_time
	return 0.0


## 對戰計時在走、到了預告時間，就發這場的事件（一場一次）。
func _update_schedule() -> void:
	# 突然死亡期間不觸發（時間停在終點、照理也排不到，這裡明寫擋住）。
	if _schedule_used or not _match.is_running() or not _match.can_process() or _match.is_sudden_death():
		return
	if _elapsed() < _scheduled_start - _cfg.stage_event_announce_time:
		return
	_schedule_used = true
	if is_announcing() or is_active():
		return
	announce(_scheduled_kind)


func _elapsed() -> float:
	return _cfg.match_duration - _match.time_left


func _begin(kind: Kind) -> void:
	_announce_left = -1.0
	start(kind)


func _start_active(kind: Kind, duration: float) -> void:
	_active_kind = kind
	_active_left = duration
	_active_elapsed = 0.0
	started.emit(kind)


func _update_active(delta: float) -> void:
	_active_elapsed += delta
	_active_left -= delta
	if _active_kind == Kind.PIT and not _pit_sound_played and _active_elapsed >= _cfg.pit_crack_time:
		_pit_sound_played = true
		Sfx.play(PIT_OPEN_SOUND, 0.0, PIT_OPEN_PITCH)
	if _active_left >= 0.0:
		return
	_active_left = -1.0
	print("[場地事件] %s 結束" % title_of(_active_kind))
	finished.emit(_active_kind)


# ---------- 地板塌陷 ----------

## 照規則挑坑的格子：pit_count 個坑，每個 1～pit_max_cells 格相連；全部落在事件結束時的安全區裡，
## 總面積不超過那時安全區的 pit_max_zone_ratio。
func _pick_pit_cells() -> Array[Vector2i]:
	var end_elapsed := _elapsed() + _cfg.stage_event_announce_time + _main_duration(Kind.PIT)
	var zone_center := _zone.center_at(end_elapsed)
	var zone_radius := minf(_zone.radius_at(end_elapsed), _zone.radius)
	var cell_area := _arena.cell_size() * _arena.cell_size()
	var max_cells := floori(_cfg.pit_max_zone_ratio * PI * zone_radius * zone_radius / cell_area)
	var candidates: Array[Vector2i] = []
	for x in range(1, Arena.GRID_CELLS - 1):
		for y in range(1, Arena.GRID_CELLS - 1):
			var cell := Vector2i(x, y)
			if _pit_cell_ok(cell, zone_center, zone_radius):
				candidates.append(cell)
	candidates.shuffle()
	var chosen: Array[Vector2i] = []
	var pits_made := 0
	for first in candidates:
		if pits_made >= _cfg.pit_count or chosen.size() >= max_cells:
			break
		if not _far_from_other_pits(first, chosen):
			continue
		var group: Array[Vector2i] = [first]
		var want := randi_range(1, _cfg.pit_max_cells)
		var neighbors: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		while group.size() < want and chosen.size() + group.size() < max_cells:
			neighbors.shuffle()
			var grown := false
			for base in group.duplicate():
				for step in neighbors:
					var next: Vector2i = base + step
					if group.has(next) or not candidates.has(next) or not _far_from_other_pits(next, chosen):
						continue
					group.append(next)
					grown = true
					break
				if grown:
					break
			if not grown:
				break
		chosen.append_array(group)
		pits_made += 1
	return chosen


## 這格能不能塌：整格在安全區裡、不在草叢／木箱格上、離出生點與地上的撿取物夠遠。（靠牆一圈在呼叫前已經排除。）
func _pit_cell_ok(cell: Vector2i, zone_center: Vector3, zone_radius: float) -> bool:
	var center := _arena.cell_center(cell)
	var flat_offset := Vector2(center.x - zone_center.x, center.z - zone_center.z)
	if flat_offset.length() > zone_radius - _arena.cell_size() * 0.75:
		return false
	if Arena.CRATE_CELLS.has(cell):
		return false
	# 草叢：格子中心與四個角有任何一點在草叢裡就不挑（草叢是圓的還是一格一格的都適用）。
	var half := _arena.cell_size() * 0.5
	for patch in _arena.get_grass_patches():
		for corner: Vector3 in [Vector3.ZERO, Vector3(half, 0, half), Vector3(-half, 0, half), Vector3(half, 0, -half), Vector3(-half, 0, -half)]:
			if patch.contains(center + corner):
				return false
	for spawn in _arena.get_spawn_points():
		if spawn.distance_to(center) < PIT_SPAWN_CLEARANCE:
			return false
	for group: StringName in [BookPickup.GROUP, ItemBox.GROUP, SlimeMine.GROUP]:
		for node in get_tree().get_nodes_in_group(group):
			var pickup := node as Node3D
			var offset := pickup.global_position - center
			offset.y = 0.0
			if offset.length() < PIT_PICKUP_CLEARANCE:
				return false
	return true


func _far_from_other_pits(cell: Vector2i, chosen: Array[Vector2i]) -> bool:
	for other in chosen:
		if maxi(absi(cell.x - other.x), absi(cell.y - other.y)) < PIT_MIN_GAP_CELLS:
			return false
	return true


## 身體中心進到開著的坑裡、又離地夠低（不是跳斬在空中、不是彈在半空）：掉坑。
func _check_pit_falls() -> void:
	if _pits.is_empty():
		return
	for character in _characters:
		if not character.is_alive() or character.state == SlimeCharacter.State.AIRBORNE:
			continue
		if character.hit_stop.is_active() or character.visual_height > PIT_FALL_MAX_HEIGHT:
			continue
		if _fall_cooldown.get(character, 0.0) > 0.0:
			continue
		if open_pit_at(character.global_position) == null:
			continue
		_fall_into_pit(character)


## 掉坑：原地噴一團煙、扣血、往最近的坑邊彈出來（走擊飛那一套，這段時間撞不到坑）。
func _fall_into_pit(character: SlimeCharacter) -> void:
	var from := character.global_position
	var exit := _pit_exit_point(from)
	var outward := exit - from
	outward.y = 0.0
	if outward.length() < 0.01:
		outward = Vector3.RIGHT
	SpriteVfx.spawn(get_parent(), PIT_FALL_VFX, from, PIT_FALL_VFX_WIDTH)
	_fall_cooldown[character] = PIT_FALL_COOLDOWN
	character.take_stage_damage(_cfg.pit_fall_damage)
	if character.is_local_player:
		Sfx.play(HURT_SOUND, HURT_VOLUME_DB)
	if character.is_alive():
		character.push_away(outward.normalized(), outward.length() + _cfg.pit_eject_distance)
	pit_fallen.emit(character)


## 從 from 出發最近的坑外落點：每個坑的四邊（照 from 投影過去）與四角，
## 離每個坑都至少身體半徑＋一點、不在木箱上、在場地裡；在安全區裡的優先。都不行就在安全區裡隨機挑一點。
func _pit_exit_point(from: Vector3) -> Vector3:
	var clearance := _cfg.body_radius + PIT_EXIT_CLEARANCE
	var limit := _cfg.arena_half_size - _cfg.body_radius
	var best := Vector3.ZERO
	var best_score := INF
	for pit in _pits:
		if not is_instance_valid(pit) or not pit.is_hazard():
			continue
		var c := pit.global_position
		var reach := pit.half_extent() + clearance
		var along_x := clampf(from.x, c.x - pit.half_extent(), c.x + pit.half_extent())
		var along_z := clampf(from.z, c.z - pit.half_extent(), c.z + pit.half_extent())
		var candidates: Array[Vector3] = [
			Vector3(c.x + reach, 0.0, along_z), Vector3(c.x - reach, 0.0, along_z),
			Vector3(along_x, 0.0, c.z + reach), Vector3(along_x, 0.0, c.z - reach),
			Vector3(c.x + reach, 0.0, c.z + reach), Vector3(c.x - reach, 0.0, c.z + reach),
			Vector3(c.x + reach, 0.0, c.z - reach), Vector3(c.x - reach, 0.0, c.z - reach),
		]
		for candidate in candidates:
			if absf(candidate.x) > limit or absf(candidate.z) > limit:
				continue
			if _near_any_pit(candidate, clearance - 0.01) or Crate.blocks(get_tree(), candidate, _cfg.body_radius):
				continue
			var score := Vector2(candidate.x - from.x, candidate.z - from.z).length()
			if not _zone.is_inside(candidate):
				score += 100.0
			if score < best_score:
				best_score = score
				best = candidate
	if best_score < INF:
		return best
	push_error("[場地事件] 掉坑：附近找不到坑外的落點，改在安全區裡隨機挑一點")
	return _zone.random_point_inside(1.0)


func _near_any_pit(point: Vector3, margin: float) -> bool:
	for pit in _pits:
		if is_instance_valid(pit) and pit.is_hazard() and pit.distance_to_point(point) < margin:
			return true
	return false


## 地上的技能書／問號箱／地雷落在坑上（含裂開中）：挪到最近的坑邊。
## 隨機挑點的地方（SafeZone.random_point_inside）不認得坑，所以在這裡補。
func _move_off_pits() -> void:
	if _pits.is_empty():
		return
	for group: StringName in [BookPickup.GROUP, ItemBox.GROUP, SlimeMine.GROUP]:
		for node in get_tree().get_nodes_in_group(group):
			var pickup := node as Node3D
			if _near_any_pit(pickup.global_position, PIT_PICKUP_CLEARANCE * 0.5):
				var spot := _pit_exit_point(pickup.global_position)
				pickup.global_position = Vector3(spot.x, 0.0, spot.z)


## 復活點落在坑上或坑邊（含裂開中）：挪到最近的坑邊。
func _on_character_respawned(character: SlimeCharacter) -> void:
	if _pits.is_empty() or not _near_any_pit(character.global_position, _cfg.body_radius):
		return
	var spot := _pit_exit_point(character.global_position)
	character.global_position = Vector3(spot.x, 0.0, spot.z)


## 自己走完消失的坑與火從清單拿掉。
func _drop_finished() -> void:
	var pits: Array[StagePit] = []
	for pit in _pits:
		if is_instance_valid(pit) and not pit.is_queued_for_deletion():
			pits.append(pit)
	_pits = pits
	var fires: Array[GrassFire] = []
	for fire in _fires:
		if is_instance_valid(fire) and not fire.is_queued_for_deletion():
			fires.append(fire)
	_fires = fires


func _tick_fall_cooldowns(delta: float) -> void:
	for character: SlimeCharacter in _fall_cooldown.keys():
		_fall_cooldown[character] = _fall_cooldown[character] - delta
		if _fall_cooldown[character] <= 0.0:
			_fall_cooldown.erase(character)


## 坑的碰撞：走路、暈眩、蓄勢、落地硬直的人撞得到（擋路）；被擊飛、跳斬在空中、死掉的人撞不到（會飛進坑）。
## 只動 StagePit.LAYER 那一個位元，其他碰撞層照角色自己的設定。
func _update_collision_masks() -> void:
	for character in _characters:
		var walking := character.state in [
			SlimeCharacter.State.FREE, SlimeCharacter.State.STUNNED,
			SlimeCharacter.State.WINDUP, SlimeCharacter.State.RECOVERY,
		]
		if walking and not _pits.is_empty():
			character.collision_mask |= StagePit.LAYER
		else:
			character.collision_mask &= ~StagePit.LAYER


# ---------- 強風 ----------

## 每幀把場上的人往風向推一點（撞牆、木箱、坑會停）。被定格（命中停頓）、跳斬中、死掉的人不推。
func _apply_wind(delta: float) -> void:
	if _wind_left <= 0.0:
		return
	_wind_left -= delta
	for character in _characters:
		if not character.is_alive() or character.hit_stop.is_active():
			continue
		var speed := 0.0
		match character.state:
			SlimeCharacter.State.FREE, SlimeCharacter.State.STUNNED, SlimeCharacter.State.RECOVERY:
				speed = _cfg.wind_walk_speed
			SlimeCharacter.State.KNOCKBACK:
				speed = _cfg.wind_knockback_speed
		if speed <= 0.0:
			continue
		character.move_and_collide(wind_direction * speed * delta)
		character.keep_in_arena()
	if _wind_left <= 0.0 and is_instance_valid(_wind_lines):
		_wind_lines.fade_out()
		_wind_lines = null


## 隨機一個水平方向（八個方向之一，畫面上箭頭比較好認）。
func _random_wind_direction() -> Vector3:
	var angle := (randi() % 8) * TAU / 8.0
	return Vector3(cos(angle), 0.0, sin(angle))


# ---------- 草叢起火 ----------

## 隨機一到兩叢：優先挑中心在安全區裡、沒在燒的。
func _pick_fire_patches() -> Array[GrassPatch]:
	var inside: Array[GrassPatch] = []
	var others: Array[GrassPatch] = []
	for patch in _arena.get_grass_patches():
		if _fire_of(patch) != null:
			continue
		if _zone.is_inside(patch.global_position):
			inside.append(patch)
		else:
			others.append(patch)
	inside.shuffle()
	others.shuffle()
	inside.append_array(others)
	var want := randi_range(_cfg.fire_patch_min, _cfg.fire_patch_max)
	var picked: Array[GrassPatch] = []
	for patch in inside:
		if picked.size() >= want:
			break
		picked.append(patch)
	return picked


func _fire_of(patch: GrassPatch) -> GrassFire:
	for fire in _fires:
		if is_instance_valid(fire) and fire.patch == patch:
			return fire
	return null


## 每隔 fire_damage_interval 秒，站在燒著的草裡（在地上）的人扣一次血。沒有在燒的草就把計時歸零。
func _apply_fire(delta: float) -> void:
	var burning: Array[GrassFire] = []
	for fire in _fires:
		if fire.is_burning():
			burning.append(fire)
	if burning.is_empty():
		_fire_clock = 0.0
		return
	_fire_clock += delta
	if _fire_clock < _cfg.fire_damage_interval:
		return
	_fire_clock -= _cfg.fire_damage_interval
	for character in _characters:
		if not character.is_alive() or not character.is_grounded():
			continue
		for fire in burning:
			if fire.patch.contains(character.global_position):
				character.take_stage_damage(_cfg.fire_damage)
				if character.is_local_player:
					Sfx.play(HURT_SOUND, HURT_VOLUME_DB)
				break


## 設定填錯就直接停下來報錯。
func _validate_config() -> void:
	assert(_cfg.stage_event_time_min <= _cfg.stage_event_time_max, "場地事件：time_min 不能比 time_max 晚")
	assert(_cfg.stage_event_announce_time >= 0.0, "場地事件：預告秒數不能是負的")
	assert(_cfg.pit_count >= 1 and _cfg.pit_max_cells >= 1, "地板塌陷：坑數與每坑格數至少 1")
	assert(_cfg.pit_open_time > 0.0 and _cfg.pit_crack_time >= 0.0, "地板塌陷：時間不合法")
	assert(_cfg.wind_duration > 0.0, "強風：秒數要大於 0")
	assert(_cfg.fire_patch_min >= 1 and _cfg.fire_patch_min <= _cfg.fire_patch_max, "草叢起火：叢數範圍不合法")
	assert(_cfg.fire_burn_time > 0.0 and _cfg.fire_damage_interval > 0.0, "草叢起火：時間不合法")
