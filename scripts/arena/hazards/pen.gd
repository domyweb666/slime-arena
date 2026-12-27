extends Hazard
## 牛欄：牆上四道門。每隔幾秒其中一道門前亮一條貫穿全場的紅色長條（warn 秒），然後一頭牛從這道門直直衝到對面的門。
## 人在空中（跳斬、被打飛）就過得去；站在長條裡被撞到扣血、撞飛。一趟每個人最多撞到一下，電腦對手也一樣。
## 剛被人打飛、落在長條裡被撞到的，算打飛他的人的（跟掉出圈外同一個算法）。
## 電腦會算好時間跳（sweep_reaches_in）。數字在 RunData.HAZARDS 的 pen。
## 牛用瘋牛的模型（assets/foes/bull.glb）在這裡整頭蓋一層深色，不動造型檔；腳下的影子跟角色同一種（DropShadow）；門用程式拼（HazardMesh）。

const HazardMesh := preload("res://scripts/arena/hazards/hazard_mesh.gd")
const HazardMarks := preload("res://scripts/arena/hazards/hazard_marks.gd")
const BULL_MODEL := "res://assets/foes/bull.glb"

enum Phase { WAIT, WARN, RUN }

## 四道門在哪幾邊（從場地中心看）。
const GATES: Array[Vector3] = [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]
## 順著衝的方向，離牛這麼近算被撞到；被撞飛的方向往旁邊偏多少。
const HIT_HALF := 0.8
const SIDE_SHARE := 0.7
## 電腦站得離長條邊這麼近也當成會被撞到。
const AI_MARGIN := 0.3
const ARROW_SIZE := 1.4
const ARROW_GAP := 3.6
## 牛的模型站直、連牛角頭盔多高（公尺）。衝的時候整個人往前壓低，看起來矮很多：4.4 大約是一般對手的 1.3 倍大（比瘋牛的 1.22 倍再大一點）。
const BULL_HEIGHT := 4.4
const BULL_COLOR := Color("2b1d18")
## 整頭牛再蓋一層這麼濃的 BULL_COLOR：隊伍色只染得到布料那幾塊，身體還是瘋牛原本的顏色，跟對手瘋牛分不出來。
const BULL_SHADE := 0.8
## 牛腳下的影子是一般角色的幾倍大（跟身高一樣）。
const BULL_SHADOW := 1.3
const POST := Color("5a3a26")
const POST_CUT := Color("c49a68")
const PAINT := Color(0.58, 0.14, 0.11, 0.3)
const GATE_HALF_WIDTH := 1.4
const GATE_HEIGHT := 2.7

var phase := Phase.WAIT
## 第幾趟（從 1 起算）、這一趟從哪道門出來；撞到幾個人次（測試與量測用）。
var runs := 0
var gate := 0
var strikes := 0

var _data: Dictionary = RunData.hazard(&"pen")
var _clock := 0.0
## 這一趟的長條；牛跑到離門幾公尺。
var _lane: MoveArea
var _along := 0.0
var _struck: Array[SlimeCharacter] = []
var _bull: Node3D
## 牛的模型（跟著衝的方向轉；_bull 自己不轉，底下的影子才不會跟著轉）。
var _bull_model: Node3D
var _marks: MeshInstance3D


func _ready() -> void:
	# 角色都動完才看，撞到的那一格才算得準。
	process_priority = 10
	_build_gates()
	_build_bull()
	_marks = HazardMarks.new()
	_marks.name = "Marks"
	add_child(_marks)


## 還有幾秒撞到 point；不在長條裡、沒有牛要來、或已經跑過去了就是 INF。
func sweep_reaches_in(point: Vector3) -> float:
	if phase == Phase.WAIT or not _lane.contains(point, AI_MARGIN):
		return INF
	var speed: float = _data["speed"]
	var ahead := _lane.direction.dot(point - _lane.origin) - HIT_HALF
	if phase == Phase.WARN:
		return float(_data["every"]) - _clock + maxf(ahead, 0.0) / speed
	return (ahead - _along) / speed if ahead > _along else INF


func sweep_id() -> int:
	return runs


func _process(delta: float) -> void:
	if _gm == null:
		return
	var running := _gm.match_manager.is_running() and not SuddenDeath.is_truce(get_tree())
	if phase == Phase.RUN:
		_charge(delta, running)
	elif running:
		_clock += delta
		if phase == Phase.WAIT and _clock >= float(_data["every"]) - float(_data["warn"]):
			_warn()
		elif phase == Phase.WARN and _clock >= float(_data["every"]):
			_let_out()
	elif phase == Phase.WARN:
		# 警示到一半比賽停了：收掉，等一下重來。
		phase = Phase.WAIT
		_clock = 0.0
	_draw_marks(running)


func _warn() -> void:
	phase = Phase.WARN
	runs += 1
	gate = randi() % GATES.size()
	var from := ArenaBounds.rim(GATES[gate])
	_lane = MoveArea.lane(from, -GATES[gate], from.length() * 2.0, _data["width"])
	Sfx.play(&"deny", -5.0, 0.6)


func _let_out() -> void:
	phase = Phase.RUN
	_clock = 0.0
	_along = 0.0
	_struck.clear()
	_bull.show()
	_place_bull()
	Sfx.play(&"whoosh", -1.0, 0.5)
	_gm.camera_rig.add_shake(Cfg.data.shake_hit * 0.6)


func _charge(delta: float, running: bool) -> void:
	var before := _along
	_along += float(_data["speed"]) * delta
	_place_bull()
	if running:
		for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
			var character := node as SlimeCharacter
			if character in _struck or not character.is_alive() or character.is_invulnerable() or not character.is_grounded():
				continue
			var at := _lane.direction.dot(character.global_position - _lane.origin)
			if at >= before - HIT_HALF and at <= _along + HIT_HALF and _lane.contains(character.global_position):
				_strike(character)
	if _along >= _lane.length:
		phase = Phase.WAIT
		_bull.hide()


func _strike(character: SlimeCharacter) -> void:
	_struck.append(character)
	strikes += 1
	var damage: int = _data["damage"]
	var push: float = _data["push"]
	# 往旁邊撞開：他在長條的哪一側就往哪一側飛。
	var away := _lane.way_out(character.global_position)
	var direction := (_lane.direction + away * SIDE_SHARE).normalized()
	var attacker := character.ring_out_killer()
	if attacker != null and attacker.is_foe(character):
		character.receive_hit(attacker, damage, direction, push)
	elif damage >= character.health.hp:
		# 沒有人把他打過來：不算任何人的（手上有「擋下致命一擊」照樣擋）。
		character.take_bomb_hit(damage, direction)
	else:
		character.health.take_damage(damage)
		character.visual.flash()
		character.visual.hit_wobble(direction, false)
		GameEvents.zone_burned.emit(character, damage)
		character.push_away(direction, push)
	Sfx.play(&"heavy_hit", -1.0 if character.is_local_player else -8.0, 0.9)
	SpriteVfx.spawn(self, "dust-puff", to_local(character.global_position + Vector3.UP * 0.4), 2.6)
	if character.is_local_player:
		_gm.camera_rig.add_shake(Cfg.data.shake_hit)


func _place_bull() -> void:
	var way := _lane.direction
	_bull.position = to_local(_lane.origin + way * _along)
	_bull_model.rotation.y = atan2(way.x, way.z)


# ---------- 樣子 ----------

func _draw_marks(running: bool) -> void:
	_marks.begin()
	if running and phase != Phase.WAIT:
		var red := HazardMarks.RED
		var grown := 1.0 if phase == Phase.RUN else clampf(1.0 - (float(_data["every"]) - _clock) / float(_data["warn"]), 0.0, 1.0)
		_marks.area(_lane.outline(), Color(red, 0.3))
		if phase == Phase.WARN:
			_marks.area(_lane.outline(grown), Color(red, 0.35))
		_marks.border(_lane.outline(), Color(red, 0.95))
		var blink := 0.55 + 0.4 * absf(sin(Time.get_ticks_msec() * 0.012))
		var at := ARROW_SIZE + 0.8
		while at < _lane.length - 0.5:
			if phase == Phase.WARN or at > _along + 1.5:
				_marks.arrow(_lane.origin + _lane.direction * at, _lane.direction, ARROW_SIZE, Color(red, blink))
			at += ARROW_GAP
	_marks.end()


func _build_gates() -> void:
	var made := HazardMesh.new()
	for way in GATES:
		var at := ArenaBounds.rim(way) + way * 0.25
		var side := Vector3(-way.z, 0.0, way.x)
		for hand: float in [-1.0, 1.0]:
			var foot := at + side * GATE_HALF_WIDTH * hand
			made.trunk(foot, foot + Vector3.UP * GATE_HEIGHT, 0.24, 0.2, POST, POST_CUT, 8)
			made.trunk(foot + Vector3.UP * 0.9, foot + Vector3.UP * 1.2, 0.27, 0.27, PAINT, PAINT, 8)
		var top := at + Vector3.UP * (GATE_HEIGHT - 0.25)
		made.trunk(top - side * (GATE_HALF_WIDTH + 0.4), top + side * (GATE_HALF_WIDTH + 0.4), 0.2, 0.2, POST, POST_CUT, 8)
	add_child(made.instance("Gates"))


## 牛：瘋牛的模型整頭蓋深、腳下加影子，照衝刺的動作一直跑。只是外觀，不是角色。
func _build_bull() -> void:
	_bull = Node3D.new()
	_bull.name = "Bull"
	add_child(_bull)
	_bull.hide()
	var scene := load(BULL_MODEL) as PackedScene
	assert(scene != null, "牛欄：讀不到牛的模型 %s" % BULL_MODEL)
	var model := scene.instantiate() as Node3D
	_bull.add_child(model)
	_bull_model = model
	var radius := Cfg.data.body_radius * BULL_SHADOW
	_bull.add_child(DropShadow.create(radius * GladiatorVisual.SHADOW_SCALE, radius * GladiatorVisual.SHADOW_REACH_RATIO))
	var material := GladiatorVisual.elite_material(BULL_COLOR)
	var shade := StandardMaterial3D.new()
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.cull_mode = BaseMaterial3D.CULL_DISABLED
	shade.albedo_color = Color(BULL_COLOR, BULL_SHADE)
	var box := AABB()
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		part.material_override = material
		part.material_overlay = shade
		part.layers = FighterLight.LAYER
		box = part.get_aabb() if box.size == Vector3.ZERO else box.merge(part.get_aabb())
	# 不管模型本來多大，一律縮放成 BULL_HEIGHT 公尺高。
	assert(box.size.y > 0.01, "牛欄：牛的模型沒有網格")
	model.scale = Vector3.ONE * (BULL_HEIGHT / box.size.y)
	var player := model.get_node_or_null(GladiatorVisual.ANIMATION_PLAYER_PATH) as AnimationPlayer
	assert(player != null, "牛欄：牛的模型沒有 AnimationPlayer")
	var clip: StringName = &"bull_charge" if player.has_animation(&"bull_charge") else &"run"
	player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	player.play(clip)
