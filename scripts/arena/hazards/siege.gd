extends Hazard
## 圍攻：對手全部同一隊，分幾波進場（這一站的 waves：每一波是 kinds 的哪幾格）。第一波開場就在場上。
## 還沒輪到的人照深坑的做法先收起來：不在 SlimeCharacter.GROUP、整個人停住、看不到、放在場外很遠的地方，
## 所以打不到、撞不到、電腦也不會盯他；但是 MatchManager 照開場的名單算，「還剩幾人」會把他們算進去，場上打光了也還沒贏。
## 場上的對手都倒了、或上一波進場後過了 wave_time 秒，下一波就來：先在四邊其中一邊的牆腳亮一塊紅色和一排往場內的箭頭 WARN 秒
## （紅色慢慢填滿＝還有多久），時間到那一波的人站到那塊紅色上，enter_safe 秒打不到（身體會閃）。那裡可能已經在圈外，走進圈裡之前圈不扣他們的血。
## 全部對手的跳斬與招式都只有 damage_scale 成痛。數字在 RunData.HAZARDS 的 siege。
## 不另外立門：石造場的牆比場地邊界厚，立在邊界上的門柱會埋在石牆裡只露出一截（2026-12-28 截圖看過）。

const HazardMarks := preload("res://scripts/arena/hazards/hazard_marks.gd")

enum Phase { WAIT, WARN, DONE }

## 從哪幾邊進場（從場地中心看）。
const GATES: Array[Vector3] = [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]
## 進場前預告幾秒。
const WARN := 2.0
## 進場的人站在離牆多遠、兩個人左右隔多遠。
const ENTER_DEPTH := 1.2
const ENTER_APART := 1.8
## 牆腳那塊紅色多深、多寬；箭頭多大、隔多遠一個、排到離場地中心多近。
const PATCH_DEPTH := 3.5
const PATCH_WIDTH := 4.2
const ARROW_SIZE := 1.4
const ARROW_GAP := 2.6
const ARROWS_STOP := 1.5
## 進場後最多幾秒內，走進圈裡之前圈不扣血。
const WALK_IN_TIME := 4.0
## 還沒進場的人放在場外哪裡（離場地中心很遠，每個人再錯開一點）。
const OFF_FIELD := Vector3(0.0, 0.0, -400.0)
const OFF_FIELD_APART := 6.0

var phase := Phase.WAIT
## 每一波有誰（第一波是開場就在場上的）；已經進場幾波；下一波從哪一邊來（GATES 的第幾個）。
var waves: Array[Array] = []
var entered := 1
var gate := 0

var _data: Dictionary = RunData.hazard(&"siege")
## 上一波進場後過了幾秒；預告還剩幾秒。
var _clock := 0.0
var _warn_left := 0.0
## 還沒進場的人原本的 process_mode。
var _modes: Dictionary[SlimeCharacter, Node.ProcessMode] = {}
## 開打第一幀才藏起來的人（帶隊的人：開打前的介紹要拍得到他）。
var _hide_late: Array[SlimeCharacter] = []
## 剛進場、還沒走進圈裡的人還剩幾秒不被圈扣血。
var _walking: Dictionary[SlimeCharacter, float] = {}
var _marks: MeshInstance3D


func _ready() -> void:
	_marks = HazardMarks.new()
	_marks.name = "Marks"
	add_child(_marks)


func setup(gm: GameManager) -> void:
	super(gm)
	var foes := gm.characters.slice(1)
	var listed: Array = gm.station.get("waves", [])
	assert(not listed.is_empty(), "圍攻：這一站沒有寫 waves")
	var seen: Array[SlimeCharacter] = []
	for indexes: Array in listed:
		var wave: Array[SlimeCharacter] = []
		for index: int in indexes:
			assert(index >= 0 and index < foes.size(), "圍攻：waves 寫了第 %d 格，這一站沒有這個對手" % index)
			assert(foes[index] not in seen, "圍攻：第 %d 格的對手排了兩波" % index)
			wave.append(foes[index])
			seen.append(foes[index])
		assert(not wave.is_empty(), "圍攻：有一波是空的")
		waves.append(wave)
	assert(seen.size() == foes.size(), "圍攻：有對手沒排進任何一波")
	# 全部的波都要在時間到（突然死亡會把活著的人重新站位）之前進場。
	assert(float(_data["wave_time"]) * (waves.size() - 1) < Cfg.data.match_duration, "圍攻：wave_time 太長，時間到之前進不完")
	var scale: float = _data["damage_scale"]
	for foe in foes:
		assert(foe.team != 0 and foe.team != gm.player.team, "圍攻：對手要同一隊（這一站的 allied 要是 true）")
		foe.stats.slash_damage = roundi(foe.stats.slash_damage * scale)
		if foe.signature != null:
			foe.signature.data = foe.signature.data.duplicate()
			foe.signature.data["damage"] = roundi(foe.signature.data["damage"] * scale)
	for wave in waves.slice(1):
		for foe: SlimeCharacter in wave:
			_stash(foe)
			if foe.elite_id.is_empty():
				_hide(foe)
			else:
				_hide_late.append(foe)


## 這個人進場了沒（還在等的人打不到、看不到）。
func is_waiting(character: SlimeCharacter) -> bool:
	return _modes.has(character)


## 還沒進場的有幾個人。
func waiting_count() -> int:
	return _modes.size()


func _process(delta: float) -> void:
	if _gm == null:
		return
	for foe in _hide_late:
		_hide(foe)
	_hide_late.clear()
	var running := _gm.match_manager.is_running() and not SuddenDeath.is_truce(get_tree())
	if running:
		_keep_from_zone(delta)
		if phase == Phase.WAIT:
			_clock += delta
			if _clock >= float(_data["wave_time"]) - WARN or _field_is_clear():
				_warn()
		elif phase == Phase.WARN:
			_warn_left -= delta
			if _warn_left <= 0.0:
				_let_in()
	_draw_marks(running)


## 已經進場的對手是不是都倒了。
func _field_is_clear() -> bool:
	for wave in waves.slice(0, entered):
		for foe: SlimeCharacter in wave:
			if foe.is_alive():
				return false
	return true


func _warn() -> void:
	phase = Phase.WARN
	_warn_left = WARN
	gate = randi() % GATES.size()
	Sfx.play(&"deny", -5.0, 0.6)


func _let_in() -> void:
	var wave := waves[entered]
	var way := GATES[gate]
	var side := Vector3(-way.z, 0.0, way.x)
	var middle := ArenaBounds.rim(way, ENTER_DEPTH)
	for i in wave.size():
		var foe: SlimeCharacter = wave[i]
		var across := (i - (wave.size() - 1) * 0.5) * ENTER_APART
		_enter(foe, ArenaBounds.clamp_point(middle + side * across, foe.solid_radius()))
	entered += 1
	_clock = 0.0
	phase = Phase.WAIT if entered < waves.size() else Phase.DONE
	Sfx.play(&"whoosh", -1.0, 0.7)


# ---------- 收起來、放進場 ----------

## 停住、退出名單：打不到、撞不到，電腦不盯他，同隊輪流出手（TeamTurns）也不會排到他。
func _stash(foe: SlimeCharacter) -> void:
	_modes[foe] = foe.process_mode
	foe.process_mode = Node.PROCESS_MODE_DISABLED
	foe.remove_from_group(SlimeCharacter.GROUP)
	_ai_of(foe).remove_from_group(AIController.GROUP)


## 身體藏起來、搬到場外（照開場名單的順序排開，不會疊在一起）。
func _hide(foe: SlimeCharacter) -> void:
	foe.visual.hide()
	foe.global_position = OFF_FIELD + Vector3.RIGHT * OFF_FIELD_APART * _gm.characters.find(foe)


func _enter(foe: SlimeCharacter, at: Vector3) -> void:
	foe.process_mode = _modes[foe]
	_modes.erase(foe)
	foe.add_to_group(SlimeCharacter.GROUP)
	_ai_of(foe).add_to_group(AIController.GROUP)
	foe.visual.show()
	foe.stand_at(at, Vector3.ZERO)
	foe.invuln_left = _data["enter_safe"]
	_walking[foe] = WALK_IN_TIME


## 剛進場的人走進圈裡之前，圈外扣血的時間不累積（SafeZone 每幀在算，這裡每幀歸零）。
func _keep_from_zone(delta: float) -> void:
	for foe: SlimeCharacter in _walking.keys():
		_walking[foe] -= delta
		if _walking[foe] <= 0.0 or not foe.is_alive() or _gm.safe_zone.is_inside(foe.global_position):
			_walking.erase(foe)
		else:
			foe.leave_zone_burn()


func _ai_of(foe: SlimeCharacter) -> AIController:
	for child in foe.get_children():
		if child is AIController:
			return child
	assert(false, "圍攻：對手 %s 底下沒有 AIController" % foe.display_name)
	return null


# ---------- 樣子 ----------

func _draw_marks(running: bool) -> void:
	_marks.begin()
	if running and phase == Phase.WARN:
		var red := HazardMarks.RED
		var way := GATES[gate]
		var from := ArenaBounds.rim(way)
		var patch := MoveArea.lane(from, -way, PATCH_DEPTH, PATCH_WIDTH)
		_marks.area(patch.outline(), Color(red, 0.3))
		_marks.area(patch.outline(clampf(1.0 - _warn_left / WARN, 0.0, 1.0)), Color(red, 0.35))
		_marks.border(patch.outline(), Color(red, 0.95))
		var blink := 0.55 + 0.4 * absf(sin(Time.get_ticks_msec() * 0.012))
		var at := ARROW_SIZE + 0.6
		while at < from.length() - ARROWS_STOP:
			_marks.arrow(from - way * at, -way, ARROW_SIZE, Color(red, blink))
			at += ARROW_GAP
	_marks.end()

