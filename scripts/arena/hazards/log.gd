extends Hazard
## 滾木：每隔幾秒，一根跟場地一樣寬的大木頭從一邊滾到另一邊。先在出發那一邊亮紅帶、全場地上亮紅箭頭（warn 秒），再滾。
## 人在空中（跳斬、被打飛）就過得去；站在地上被掃到扣血、往滾的方向推開。一次每個人最多掃到一下。
## 剛被人打飛、落在木頭前面被掃到的，算打飛他的人的（跟掉出圈外同一個算法）。
## 電腦會算好時間跳（sweep_reaches_in）。數字在 RunData.HAZARDS 的 log。木頭用程式拼（HazardMesh）。

const HazardMesh := preload("res://scripts/arena/hazards/hazard_mesh.gd")
const HazardMarks := preload("res://scripts/arena/hazards/hazard_marks.gd")

enum Phase { WAIT, WARN, ROLL }

## 木頭多粗；順著滾的方向，離木頭中心線這麼近算被掃到。
const LOG_RADIUS := 0.55
const HIT_HALF := 0.5
## 從哪幾邊滾過來（往哪個方向滾）。
const DIRECTIONS: Array[Vector3] = [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]
## 出發那一邊的紅帶多寬；地上的箭頭多大、隔多遠一排、一排幾個。
const BAND_DEPTH := 2.2
const ARROW_SIZE := 1.5
const ARROW_ROW_GAP := 4.0
const ARROW_COLUMNS := 3
## 滾的時候，木頭前面幾公尺內的箭頭才亮。
const ARROW_AHEAD := 7.0
const BARK := Color("6b4428")
const CUT := Color("c49a68")
const PAINT := Color(0.58, 0.14, 0.11, 0.3)
const SEED := 20261228

var phase := Phase.WAIT
## 第幾根（從 1 起算）；掃到幾個人次（測試與量測用）。
var rolls := 0
var strikes := 0

var _data: Dictionary = RunData.hazard(&"log")
## 這一輪過了幾秒（到 every 就滾下一根）。
var _clock := 0.0
var _direction := Vector3.RIGHT
## 木頭中心線現在滾到哪（順著 _direction 離場地中心幾公尺）。
var _along := 0.0
var _struck: Array[SlimeCharacter] = []
var _log: Node3D
var _model: MeshInstance3D
var _marks: MeshInstance3D
var _full_length := 0.0


func _ready() -> void:
	# 角色都動完才看，掃到的那一格才算得準。
	process_priority = 10
	_full_length = maxf(ArenaBounds.half.x, ArenaBounds.half.y) * 2.0
	_build()
	_marks = HazardMarks.new()
	_marks.name = "Marks"
	add_child(_marks)
	_log.hide()


## 還有幾秒掃到 point；現在沒有木頭要來、或已經滾過去了就是 INF。
func sweep_reaches_in(point: Vector3) -> float:
	var speed: float = _data["speed"]
	var ahead := _direction.dot(Vector3(point.x, 0.0, point.z)) - HIT_HALF
	match phase:
		Phase.WARN:
			return float(_data["every"]) - _clock + maxf(ahead - _start(), 0.0) / speed
		Phase.ROLL:
			return (ahead - _along) / speed if ahead > _along else INF
	return INF


func sweep_id() -> int:
	return rolls


func _process(delta: float) -> void:
	if _gm == null:
		return
	var running := _gm.match_manager.is_running() and not SuddenDeath.is_truce(get_tree())
	if phase == Phase.ROLL:
		_roll(delta, running)
	elif running:
		_clock += delta
		if phase == Phase.WAIT and _clock >= float(_data["every"]) - float(_data["warn"]):
			_warn()
		elif phase == Phase.WARN and _clock >= float(_data["every"]):
			_start_rolling()
	elif phase == Phase.WARN:
		# 警示到一半比賽停了：收掉，等一下重來。
		phase = Phase.WAIT
		_clock = 0.0
	_draw_marks(running)


func _warn() -> void:
	phase = Phase.WARN
	rolls += 1
	_direction = DIRECTIONS[randi() % DIRECTIONS.size()]
	Sfx.play(&"deny", -5.0, 0.7)


func _start_rolling() -> void:
	phase = Phase.ROLL
	_clock = 0.0
	_along = _start()
	_struck.clear()
	_log.show()
	_place_log()
	Sfx.play(&"land", -2.0, 0.6)
	_gm.camera_rig.add_shake(Cfg.data.shake_hit * 0.6)


func _roll(delta: float, running: bool) -> void:
	var before := _along
	_along += float(_data["speed"]) * delta
	_place_log()
	_model.rotate_x(-float(_data["speed"]) * delta / LOG_RADIUS)
	if running:
		for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
			var character := node as SlimeCharacter
			if character in _struck or not character.is_alive() or character.is_invulnerable() or not character.is_grounded():
				continue
			var at := _direction.dot(character.global_position)
			if at >= before - HIT_HALF and at <= _along + HIT_HALF:
				_strike(character)
	if _along >= -_start():
		phase = Phase.WAIT
		_log.hide()


func _strike(character: SlimeCharacter) -> void:
	_struck.append(character)
	strikes += 1
	var damage: int = _data["damage"]
	var push: float = _data["push"]
	var attacker := character.ring_out_killer()
	if attacker != null and attacker.is_foe(character):
		character.receive_hit(attacker, damage, _direction, push)
	elif damage >= character.health.hp:
		# 沒有人把他打過來：不算任何人的（手上有「擋下致命一擊」照樣擋）。
		character.take_bomb_hit(damage, _direction)
	else:
		character.health.take_damage(damage)
		character.visual.flash()
		character.visual.hit_wobble(_direction, false)
		GameEvents.zone_burned.emit(character, damage)
		character.push_away(_direction, push)
	Sfx.play(&"heavy_hit", -2.0 if character.is_local_player else -8.0, 0.8)
	SpriteVfx.spawn(self, "dust-puff", to_local(character.global_position + Vector3.UP * 0.4), 2.4)
	if character.is_local_player:
		_gm.camera_rig.add_shake(Cfg.data.shake_hit)


# ---------- 幾何 ----------

## 順著 _direction，場地有多深（中心到牆）。
func _depth() -> float:
	return ArenaBounds.rim(_direction).length()


## 木頭從哪裡開始滾（順著 _direction 的位置，在牆外一點）。
func _start() -> float:
	return -_depth() - LOG_RADIUS


## 木頭滾到 along 的時候，場地在那裡有一半多寬。
func _half_width(along: float) -> float:
	var side := ArenaBounds.rim(_side()).length()
	var share := clampf(along / _depth(), -1.0, 1.0)
	return side * sqrt(1.0 - share * share)


func _side() -> Vector3:
	return Vector3(-_direction.z, 0.0, _direction.x)


func _place_log() -> void:
	var side := _side()
	_log.transform = Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)), _direction * _along + Vector3.UP * LOG_RADIUS)
	# 只留場地裡的那一段：越靠牆越短。
	_log.scale.x = maxf(_half_width(_along) * 2.0 / _full_length, 0.001)


# ---------- 樣子 ----------

func _draw_marks(running: bool) -> void:
	_marks.begin()
	if running and phase != Phase.WAIT:
		var red := HazardMarks.RED
		var side := _side()
		if phase == Phase.WARN:
			# 出發那一邊的紅帶，從牆邊長出來。
			var grown := clampf(1.0 - (float(_data["every"]) - _clock) / float(_data["warn"]), 0.0, 1.0)
			var near := -_depth() + 0.05
			var far := near + BAND_DEPTH
			var band := PackedVector2Array()
			for corner: Vector2 in [Vector2(near, -1.0), Vector2(near, 1.0), Vector2(far, 1.0), Vector2(far, -1.0)]:
				var point := _direction * corner.x + side * (_half_width(corner.x) * corner.y)
				band.append(Vector2(point.x, point.z))
			_marks.area(band, Color(red, 0.3 + 0.25 * grown))
			_marks.border(band, Color(red, 0.95))
		else:
			var half := _half_width(_along)
			var front := _direction * (_along + LOG_RADIUS + 0.15) + Vector3.UP * HazardMarks.HEIGHT
			_marks.line(front - side * half, front + side * half, 0.12, Color(red, 0.95), HazardMarks.BORDER)
		# 全場地上的箭頭：往哪邊滾。滾的時候只亮木頭前面那幾排。
		var blink := 0.55 + 0.4 * absf(sin(Time.get_ticks_msec() * 0.012))
		var row := -_depth() + BAND_DEPTH + ARROW_SIZE + 0.4
		while row < _depth() - 0.6:
			var shown := phase == Phase.WARN or (row > _along + LOG_RADIUS + 0.6 and row < _along + ARROW_AHEAD)
			if shown:
				var half := _half_width(row - ARROW_SIZE * 0.5)
				for column in ARROW_COLUMNS:
					var across := half * 1.5 * (float(column) / (ARROW_COLUMNS - 1) - 0.5)
					_marks.arrow(_direction * row + side * across, _direction, ARROW_SIZE, Color(red, blink))
			row += ARROW_ROW_GAP
	_marks.end()


func _build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var made := HazardMesh.new()
	var half := _full_length * 0.5
	made.trunk(Vector3.LEFT * half, Vector3.RIGHT * half, LOG_RADIUS, LOG_RADIUS, BARK, CUT, 12)
	# 紅漆的箍：看得出在滾，也是「要躲」的顏色。
	for share: float in [-0.8, -0.4, 0.0, 0.4, 0.8]:
		var at := Vector3.RIGHT * half * share
		made.trunk(at + Vector3.LEFT * 0.16, at + Vector3.RIGHT * 0.16, LOG_RADIUS + 0.03, LOG_RADIUS + 0.03, PAINT, PAINT, 12)
	# 削掉的枝節。
	for i in 14:
		var at := Vector3.RIGHT * half * rng.randf_range(-0.92, 0.92)
		var out := Vector3.UP.rotated(Vector3.RIGHT, rng.randf() * TAU)
		made.trunk(at + out * (LOG_RADIUS - 0.05), at + out * (LOG_RADIUS + rng.randf_range(0.1, 0.22)), 0.11, 0.08, BARK.darkened(0.2), CUT, 5)
	_log = Node3D.new()
	_log.name = "Log"
	add_child(_log)
	_model = made.instance("Model")
	_log.add_child(_model)
