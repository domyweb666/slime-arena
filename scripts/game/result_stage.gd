class_name ResultStage
extends Node3D
## 結算「場上慶祝」的舞台：四隻史萊姆停掉原本的邏輯，由這裡讓牠們跳到定位、換表情、換大小，鏡頭從現在的位置順順推近。
## 贏：自己放大站中間、戴王冠、開心地跳，果凍一直掉下來，另外三隻在旁邊難過。輸：自己在前面難過，贏家戴王冠在後面開心。
## 只在分出勝負之後才建（GameResult 建），不動任何規則與分數。全部用真實時間。
## 位置與大小照設計稿 .uiux/風格與結算-2026-12-24/results.py 的 stage()，單位是公尺，舞台在場地正中央。

## 設計稿的畫面高涵蓋幾公尺、看著哪一點；那一點在畫面上離右欄多遠、離上緣多少（畫布高 720）。
const VIEW_HEIGHT := 8.4
const LOOK_AT := Vector3(-0.2, 0.0, -0.4)
const FOCUS_FROM_COLUMN := 440.0
const FOCUS_Y := 400.0
## 16:9 這種窄螢幕，王冠會碰到左上的大字，整組往下放一點。
const FOCUS_Y_NARROW := 424.0
## 四隻站開來一共要幾像素寬；放不下就把鏡頭拉遠一點。
const NEEDED_WIDTH := 880.0
const CAMERA_TIME := 0.9
## 設計稿的倍數是「0 顆 0.8 倍」，換成身體幾倍大。「原本」的圓球比設計稿的饅頭小一點，再放大一點補回來。
const DESIGN_UNIT := 0.8
const CLASSIC_BOOST := 1.19
const OWN_SPOT := Vector3(-0.3, 0.0, 1.25)
const OWN_WIN_SCALE := 2.0
const OWN_LOSE_SCALE := 1.75
const WINNER_SPOT := Vector3(2.75, 0.0, -1.9)
const WINNER_SCALE := 1.3
## 旁邊的人：站哪、表情、歪幾度。
const WIN_OTHERS: Array[Array] = [
	[Vector3(-3.75, 0.0, -0.1), &"hurt", 8.0], [Vector3(2.8, 0.0, -2.5), &"sad", 0.0], [Vector3(3.45, 0.0, 0.9), &"sad", -6.0],
]
const LOSE_OTHERS: Array[Array] = [
	[Vector3(-3.75, 0.0, -0.1), &"normal", 0.0], [Vector3(3.45, 0.0, 1.3), &"sad", -8.0],
]
## 自己腳下那圈的寬度剩幾成。
const RING_THIN := 0.4
## 跳到定位：晚多久起跳（一隻一隻錯開）、飛多久、跳多高。
const JUMP_DELAY := 0.12
const JUMP_STAGGER := 0.08
const JUMP_TIME := 0.55
const JUMP_HEIGHT := 1.7
## 開心的那隻一直小跳：多久一下、多高、跳起來占幾成時間。
const HOP_PERIOD := 0.85
const HOP_HEIGHT := 0.3
const HOP_SHARE := 0.55
## 掉下來的果凍：落點（設計稿地上那幾塊）、從多高掉、多重、第一塊幾秒掉、隔多久一塊；之後的隔久一點，落地躺一下就縮掉。
const WIN_BITS: Array[Vector2] = [
	Vector2(-4.6, 2.3), Vector2(1.7, 2.6), Vector2(-2.4, -1.7), Vector2(4.6, 2.6), Vector2(-2.7, 2.7), Vector2(4.5, -1.2),
]
const RAIN_BITS: Array[Vector2] = [
	Vector2(-1.75, -2.6), Vector2(0.95, -2.9), Vector2(4.4, -2.7), Vector2(-4.6, -2.2), Vector2(-3.0, 2.0), Vector2(2.6, 2.4),
]
const LOSE_BITS: Array[Vector2] = [Vector2(-4.4, 2.2), Vector2(2.0, 2.7)]
const DROP_HEIGHT := 7.0
const DROP_GRAVITY := 17.0
const DROP_FIRST := 0.55
const DROP_EVERY := 0.14
const RAIN_EVERY := 0.55
const RAIN_STAY := 1.5
const RAIN_SHRINK := 0.3
## 果凍多大塊（JellyBitVisual 的顆數）。
const BIT_AMOUNT := 2

## 台上的人，自己排第一個。每個是 {"character", "from", "to", "delay", "landed", "scale", "face", "tilt"}。
var cast: Array[Dictionary] = []

var _game: GameManager
var _clock := 0.0
var _won := false
var _bits: Array[Dictionary] = []
var _rain_left := 0.0
var _rain_index := 0


## column_x 是右欄左緣在畫布上的位置（鏡頭要讓開它）。ranking 第一個是贏家。
func begin(game: GameManager, winner: SlimeCharacter, ranking: Array[SlimeCharacter], column_x: float) -> void:
	_game = game
	_won = winner == game.player
	_stop_match()
	frame_camera(column_x, CAMERA_TIME)
	if _won:
		_add_actor(winner, OWN_SPOT, OWN_WIN_SCALE, &"happy", 0.0, true)
	else:
		_add_actor(game.player, OWN_SPOT, OWN_LOSE_SCALE, &"sad", 0.0, false)
		_add_actor(winner, WINNER_SPOT, WINNER_SCALE, &"happy", 0.0, true)
	var spots := WIN_OTHERS if _won else LOSE_OTHERS
	var next := 0
	for character in ranking:
		if character == winner or character == game.player:
			continue
		if next >= spots.size():
			character.visual.hide()
			continue
		_add_actor(character, spots[next][0], 1.0, spots[next][1], spots[next][2], false)
		next += 1
	var bits := WIN_BITS if _won else LOSE_BITS
	for i in bits.size():
		_drop_bit(bits[i], DROP_FIRST + DROP_EVERY * i, false)
	_rain_left = DROP_FIRST + DROP_EVERY * bits.size()


## 鏡頭擺到看得到四隻、又讓開右欄的位置（time 秒內推過去，0 是直接到）。
func frame_camera(column_x: float, time: float) -> void:
	var room := column_x - SafeArea.left
	var focus_y := FOCUS_Y_NARROW if GameResult.is_narrow() else FOCUS_Y
	_game.camera_rig.enter_stage(
		LOOK_AT, VIEW_HEIGHT * maxf(NEEDED_WIDTH / maxf(room, 1.0), 1.0), Vector2(column_x - FOCUS_FROM_COLUMN, focus_y), time
	)


## 直接跳到大家都站好的樣子。
func skip() -> void:
	_game.camera_rig.finish_stage_move()
	for bit in _bits:
		if not bit["rain"] and not bit["landed"]:
			_land_bit(bit)
	_clock = maxf(_clock, _settle_time())


## 四隻都落地站好了。
func is_settled() -> bool:
	return _clock >= _settle_time()


## 身體在畫面上最低的地方對到地上的哪一點（名牌貼在這下面，不跟著小跳上下）。
## 饅頭形的就是腳底；「原本」的圓球肚子會蓋過腳底，要再往鏡頭這邊挪。
func foot_of(index: int) -> Vector3:
	var character: SlimeCharacter = cast[index]["character"]
	if not Art.skin().is_classic():
		return character.global_position
	var pitch := deg_to_rad(Cfg.data.camera_pitch_deg)
	var radius := Cfg.data.body_radius * character.visual.stage_scale
	return character.global_position + Vector3.BACK * radius * (1.0 - cos(pitch)) / sin(pitch)


func _settle_time() -> float:
	return JUMP_DELAY + JUMP_STAGGER * (cast.size() - 1) + JUMP_TIME


## 自己腳下的圈跟著身體放大會變很粗，圈的寬度改回細的。
func _thin_ring(ring: GroundRing) -> void:
	var band := SlimeVisual.OWN_MARK_RING_WIDTH * RING_THIN
	ring.set_ring_width(band)
	var outline := ring.get_node_or_null(^"Outline") as GroundRing
	if outline != null:
		var edge := SlimeVisual.OWN_MARK_OUTLINE * RING_THIN
		outline.set_radius(1.0 + edge)
		outline.set_ring_width((band + edge * 2.0) / (1.0 + edge))
	# 有些整體風格把圈換成自己的畫法，寬度是另外幾個數。
	for part: StringName in [&"ring_half", &"edge_half", &"glow_half"]:
		var width: Variant = ring.material.get_shader_parameter(part)
		if width != null:
			ring.material.set_shader_parameter(part, float(width) * RING_THIN)


## 停掉比賽的東西：規則、事件、撿的東西都不再動，場上只留場地與四隻。
func _stop_match() -> void:
	_game.stage_events.clear_all()
	for child in _game.get_children():
		if child is SlimeCharacter:
			child.process_mode = Node.PROCESS_MODE_DISABLED
			continue
		if child == self or child == _game.arena or child == _game.camera_rig or child == _game.feedback or child is CanvasLayer:
			continue
		if child is Node3D:
			child.hide()
	for system: Node in [_game.stealth, _game.respawn_manager, _game.stage_events, _game.safe_zone, _game.jelly, _game.sudden_death]:
		if system != null:
			system.process_mode = Node.PROCESS_MODE_DISABLED
	for crate in _game.arena.get_crates():
		crate.hide()


func _add_actor(character: SlimeCharacter, spot: Vector3, size: float, face: StringName, tilt: float, crowned: bool) -> void:
	var visual := character.visual
	character.invuln_left = 0.0
	character.velocity = Vector3.ZERO
	character.items.clear()
	character.items.shield_left = 0.0
	visual.set_concealed(false)
	visual.set_ghost(false)
	var from := character.global_position
	if not character.is_alive() or visual.is_pit_falling():
		# 倒下的人直接在定位冒出來。
		visual.play_respawn()
		from = spot
	character.state = SlimeCharacter.State.FREE
	character.facing = Vector3(-spot.x * 0.12, 0.0, 1.0).normalized()
	visual.stage_scale = size / DESIGN_UNIT * (CLASSIC_BOOST if Art.skin().is_classic() else 1.0)
	visual.stage_face = face
	visual.stage_crown = crowned
	if character == _game.player:
		_thin_ring(visual.foot_ring())
	cast.append({
		"character": character, "from": Vector3(from.x, 0.0, from.z), "to": spot, "delay": JUMP_DELAY + JUMP_STAGGER * cast.size(),
		"landed": false, "happy": face == &"happy", "tilt": tilt,
	})


func _process(delta: float) -> void:
	if _game == null:
		return
	var real_delta := delta / maxf(Engine.time_scale, 0.001)
	_clock += real_delta
	for actor in cast:
		_step_actor(actor, real_delta)
	_step_bits(real_delta)


func _step_actor(actor: Dictionary, delta: float) -> void:
	var character: SlimeCharacter = actor["character"]
	var since: float = _clock - actor["delay"]
	var at := clampf(since / JUMP_TIME, 0.0, 1.0)
	character.global_position = (actor["from"] as Vector3).lerp(actor["to"], at)
	var height := 4.0 * JUMP_HEIGHT * at * (1.0 - at)
	character.visual.rotation.z = deg_to_rad(actor["tilt"]) * at
	if at >= 1.0:
		if not actor["landed"]:
			actor["landed"] = true
			character.visual.on_land(0.8)
			Sfx.play(&"land", -4.0)
		if actor["happy"]:
			var beat := fmod(since - JUMP_TIME, HOP_PERIOD) / HOP_PERIOD / HOP_SHARE
			height = 4.0 * HOP_HEIGHT * beat * (1.0 - beat) if beat < 1.0 else 0.0
			if beat >= 1.0 and actor.get("up", false):
				character.visual.on_land(0.35)
			actor["up"] = beat < 1.0
	character.visual_height = height
	character.visual.update_visual(delta)


func _drop_bit(spot: Vector2, delay: float, rain: bool) -> void:
	var visual := JellyBitVisual.new()
	visual.name = "StageJelly"
	add_child(visual)
	visual.setup(BIT_AMOUNT, FlatPalette.JELLY)
	visual.position = Vector3(spot.x, DROP_HEIGHT, spot.y)
	visual.hide()
	_bits.append({"visual": visual, "delay": delay, "speed": 0.0, "landed": false, "rain": rain, "rest": 0.0})


func _step_bits(delta: float) -> void:
	if _won:
		_rain_left -= delta
		if _rain_left <= 0.0:
			_rain_left += RAIN_EVERY
			_drop_bit(RAIN_BITS[_rain_index % RAIN_BITS.size()], 0.0, true)
			_rain_index += 1
	for i in range(_bits.size() - 1, -1, -1):
		var bit := _bits[i]
		var visual: JellyBitVisual = bit["visual"]
		if bit["delay"] > 0.0:
			bit["delay"] -= delta
			continue
		visual.show()
		if not bit["landed"]:
			bit["speed"] += DROP_GRAVITY * delta
			visual.position.y -= bit["speed"] * delta
			if visual.position.y <= 0.0:
				_land_bit(bit)
			continue
		if not bit["rain"]:
			continue
		bit["rest"] += delta
		visual.scale = Vector3.ONE * clampf(1.0 - (bit["rest"] - RAIN_STAY) / RAIN_SHRINK, 0.01, 1.0)
		if bit["rest"] >= RAIN_STAY + RAIN_SHRINK:
			visual.queue_free()
			_bits.remove_at(i)


func _land_bit(bit: Dictionary) -> void:
	bit["landed"] = true
	bit["delay"] = 0.0
	(bit["visual"] as JellyBitVisual).position.y = 0.0
	bit["visual"].show()
	bit["visual"].on_land()
