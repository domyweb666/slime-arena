class_name SuddenDeath
extends Node3D
## 突然死亡（取代加時賽）：時間到、擊殺最多的有好幾個人同分，MatchManager 讓這幾個人留下、其他人出局，
## 發 sudden_death_started。接著這裡接手：
## 1. 預告：大家停手 sudden_death_announce_time 秒（HUD 蓋大字「突然死亡！」，聽 announced）。
##    這段誰都不會受傷、出局：留下的人全部無敵（預告前就出手的跳斬、招式、炸彈、撞擊都打不到），
##    安全區也先不扣人（SafeZone 問 is_truce）；預告結束還在圈外的人，那一刻才開始扣血。
##    預告一開始就把留下的人移到圈內站成一圈、面向圈中央（_line_up），開打時不會擠在一起、也沒有人在圈外。
## 2. 開打：留下的人血都變成 sudden_death_hp（一擊就倒，HealthComponent.set_one_hit），放開操作，發 armed。
## 3. 掉炸彈：每隔一段時間丟一顆 SuddenDeathBomb（地上紅色預告圈 → 炸彈掉下來爆炸），間隔隨時間縮短。
## 勝負照 MatchManager：先打死人的人贏（放決勝特寫）；被炸死不算擊殺，只剩一個人就是他贏。
## 比賽一結束（ENDED），還沒爆的炸彈全部收掉，不會在特寫或頒獎時炸到人。數字在 GameConfig「突然死亡」。

## 預告開始（fighters 是留下來的人）、開打（血已經變 1）。
signal announced(fighters: Array[SlimeCharacter])
signal armed

const GROUP := &"sudden_death"
## 隨機丟的點離安全區邊緣與牆至少幾公尺。
const DROP_MARGIN := 0.5
## 收掉沒爆的炸彈時冒的煙（寬幾公尺）。
const FIZZLE_VFX := "dust-puff"
const FIZZLE_VFX_WIDTH := 1.6

## 預告時站成一圈：身體離圈邊至少幾公尺、離木箱與地雷至少幾公尺；被擋住時整圈最多試轉幾個角度。
const STAND_EDGE_GAP := 0.5
const STAND_CLEARANCE := 0.2
const STAND_TURNS := 24
## 場內有石頭時的備用空位：往裡面幾圈、一圈幾個。
const STAND_INNER_RINGS := 4
const STAND_INNER_SPOTS := 48
## 擋得太多、怎麼轉都不行時，被擋的那個位置每次往圈中央挪幾公尺。
const STAND_PULL_STEP := 0.25

## 解鎖後幾秒內電腦只走位，不出跳斬也不出招（玩家不受限）。
const OPENING_WALK_TIME := 0.7

## 停手時大家的無敵秒數（一定比預告長，開打那一刻收掉）。
const TRUCE_INVULN := 1000.0

enum Phase { IDLE, ANNOUNCE, BOMBS, DONE }

var phase := Phase.IDLE
## 留下來的人。
var fighters: Array[SlimeCharacter] = []
## 這場丟過幾顆炸彈。
var bombs_dropped := 0

var _cfg: GameConfig
var _match: MatchManager
var _zone: SafeZone
var _camera_rig: CameraRig
var _announce_left := 0.0
## 預告開始時每個人本來還剩幾秒無敵（照 fighters 的順序）：開打後照樣走完。
var _invuln_before: Array[float] = []
## 開始掉炸彈之後過了幾秒（算間隔用）、離下一顆還有幾秒。
var _bomb_elapsed := 0.0
var _next_bomb_left := 0.0


## 現在是不是在突然死亡（木箱用來決定打碎掉不掉問號箱）。
static func is_on(tree: SceneTree) -> bool:
	for node in tree.get_nodes_in_group(GROUP):
		var sudden_death := node as SuddenDeath
		if sudden_death._match != null and sudden_death._match.is_sudden_death():
			return true
	return false


## 現在是不是突然死亡的預告（大家停手，誰都不會受傷）。
static func is_truce(tree: SceneTree) -> bool:
	for node in tree.get_nodes_in_group(GROUP):
		if (node as SuddenDeath).phase == Phase.ANNOUNCE:
			return true
	return false


## 突然死亡剛解鎖的那一小段（AIController 用）。
static func is_opening(tree: SceneTree) -> bool:
	for node in tree.get_nodes_in_group(GROUP):
		var sudden_death := node as SuddenDeath
		if sudden_death.phase == Phase.BOMBS and sudden_death._bomb_elapsed < OPENING_WALK_TIME:
			return true
	return false


func setup(match_manager: MatchManager, safe_zone: SafeZone, camera_rig: CameraRig) -> void:
	_match = match_manager
	_zone = safe_zone
	_camera_rig = camera_rig


func _ready() -> void:
	assert(_match != null and _zone != null and _camera_rig != null, "SuddenDeath 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data
	assert(_cfg.sudden_death_hp >= 1 and _cfg.sudden_death_hp <= _cfg.max_hp, "sudden_death_hp 要在 1～max_hp 之間")
	assert(_cfg.bomb_interval_min > 0.0 and _cfg.bomb_interval_start >= _cfg.bomb_interval_min, "炸彈間隔要大於 0，起始不能比最短還短")
	assert(_cfg.bomb_radius > 0.0, "bomb_radius 要大於 0")
	add_to_group(GROUP)
	_match.sudden_death_started.connect(_on_sudden_death_started)


func _process(delta: float) -> void:
	if phase == Phase.IDLE or phase == Phase.DONE:
		return
	if not _match.is_sudden_death():
		_stop()
		return
	if phase == Phase.ANNOUNCE:
		_announce_left -= delta
		if _announce_left <= 0.0:
			_arm()
		return
	_bomb_elapsed += delta
	_next_bomb_left -= delta
	if _next_bomb_left <= 0.0:
		drop_bomb_at(_pick_drop_point())
		_next_bomb_left = interval_at(_bomb_elapsed)


## 開始掉炸彈後過了 seconds 秒，兩顆炸彈之間隔幾秒（從起始慢慢縮到最短）。
func interval_at(seconds: float) -> float:
	var ramp := clampf(seconds / maxf(_cfg.bomb_interval_ramp_time, 0.001), 0.0, 1.0)
	return lerpf(_cfg.bomb_interval_start, _cfg.bomb_interval_min, ramp)


## 在 point 丟一顆炸彈（測試也直接叫這個）。
func drop_bomb_at(point: Vector3) -> SuddenDeathBomb:
	bombs_dropped += 1
	return SuddenDeathBomb.spawn(self, point)


## 還沒爆的炸彈。
func pending_bombs() -> Array[SuddenDeathBomb]:
	var list: Array[SuddenDeathBomb] = []
	for child in get_children():
		var bomb := child as SuddenDeathBomb
		if bomb != null and bomb.is_pending() and not bomb.is_queued_for_deletion():
			list.append(bomb)
	return list


## 炸彈爆開的畫面與聲音（SuddenDeathBomb 呼叫；特效掛在這裡，炸彈自己消失了也播得完）。
func play_blast(center: Vector3, blast_radius: float) -> void:
	var ground := Vector3(center.x, 0.0, center.z)
	var outer := ImpactRing.Spec.new()
	outer.radius_from = blast_radius * 0.3
	outer.radius_to = blast_radius * 1.25
	outer.width_from = 0.6
	outer.width_to = 0.08
	outer.life = 0.38
	outer.color = FlatPalette.AMBER
	outer.fill_alpha = 0.35
	outer.fill_color = FlatPalette.FX_RED
	ImpactRing.spawn(self, ground, outer)
	var inner := ImpactRing.Spec.new()
	inner.radius_from = 0.2
	inner.radius_to = blast_radius * 0.8
	inner.width_from = 0.35
	inner.width_to = 0.05
	inner.life = 0.26
	inner.color = FlatPalette.CREAM
	ImpactRing.spawn(self, ground, inner)
	# 平塗（手繪特效風）有專門畫的爆炸（火球被黑煙蓋過去）；卡通沒有這張，照舊用爆擊星。
	var blast_vfx := "bomb-blast" if Art.is_flat() else "crit-hit"
	SpriteVfx.spawn(self, blast_vfx, ground + Vector3.UP * 0.6, SuddenDeathBomb.BLAST_FLASH_WIDTH)
	SpriteVfx.spawn(self, FIZZLE_VFX, ground + Vector3.UP * 0.3, SuddenDeathBomb.BLAST_SMOKE_WIDTH)
	for color: Color in [FlatPalette.INK, FlatPalette.AMBER, FlatPalette.FX_RED]:
		var chips := ParticleBurst.Spec.new()
		chips.color = color
		chips.amount = maxi(int(SuddenDeathBomb.BLAST_CHIPS / 3.0), 1)
		chips.lifetime = 0.55
		chips.speed_min = 5.0
		chips.speed_max = 10.0
		chips.direction = Vector3.UP
		chips.spread = 70.0
		chips.size = 0.2
		ParticleBurst.spawn(self, ground + Vector3.UP * 0.3, chips)
	Sfx.play(SuddenDeathBomb.BLAST_SOUND, 0.0, 0.7)
	Sfx.play(SuddenDeathBomb.BLAST_BASS_SOUND, 0.0, 0.55, 0.0)
	_camera_rig.add_shake(_cfg.bomb_shake)


func _on_sudden_death_started(sudden_fighters: Array[SlimeCharacter]) -> void:
	assert(phase == Phase.IDLE, "一場只會進一次突然死亡")
	fighters = sudden_fighters.duplicate()
	phase = Phase.ANNOUNCE
	_announce_left = _cfg.sudden_death_announce_time
	# 預告期間大家停手：放開瞄準、不能動（已經在空中的跳斬照樣落地）。
	for character in fighters:
		character.controls_locked = true
		_invuln_before.append(character.invuln_left)
		character.invuln_left = TRUCE_INVULN
		character.slash.cancel_aim()
		character.move_input = Vector2.ZERO
	_line_up()
	var names := PackedStringArray()
	for character in fighters:
		names.append(character.display_name)
	print("[突然死亡] 開始：%s" % "、".join(names))
	announced.emit(fighters)


## 還活著的人平均站成一圈，面向圈中央。玩家（沒有就第一個人）留在他原本那個方向，其他人照原本的方位依序排，鏡頭與大家都移最少。
func _line_up() -> void:
	var standing: Array[SlimeCharacter] = []
	var body := 0.0
	for character in fighters:
		if character.is_alive():
			standing.append(character)
			body = maxf(body, character.solid_radius())
	if standing.is_empty():
		return
	var lead := standing[0]
	for character in standing:
		if character.is_local_player:
			lead = character
	var start := _bearing(lead)
	standing.sort_custom(func(a: SlimeCharacter, b: SlimeCharacter) -> bool:
		return a != b and (a == lead or (b != lead and fposmod(_bearing(a) - start, TAU) < fposmod(_bearing(b) - start, TAU))))
	var spots := _stand_spots(standing.size(), start, body)
	for i in standing.size():
		SpriteVfx.spawn(self, FIZZLE_VFX, standing[i].global_position + Vector3.UP * 0.3, FIZZLE_VFX_WIDTH)
		standing[i].stand_at(spots[i], _zone.center)
		SpriteVfx.spawn(self, FIZZLE_VFX, spots[i] + Vector3.UP * 0.3, FIZZLE_VFX_WIDTH)


## 從圈中央看，這個人在哪個方向（弧度；橢圓的圈先壓成圓再看）。
func _bearing(character: SlimeCharacter) -> float:
	var offset := ArenaBounds.to_round(character.global_position - _zone.center)
	return atan2(offset.z, offset.x)


## 圈內平均分開的 count 個位置，第一個在 start 方向。有位置被擋住就整圈轉一點再試；都不行才把被擋的往圈中央挪。
func _stand_spots(count: int, start: float, body: float) -> Array[Vector3]:
	var axes := ArenaBounds.axes_of(_zone.radius)
	var gap := body + STAND_EDGE_GAP
	var reach := Vector2(maxf(axes.x - gap, 0.0), maxf(axes.y - gap, 0.0))
	var spots: Array[Vector3] = []
	for turn in STAND_TURNS:
		spots = _ring_of(count, start + TAU / count * turn / STAND_TURNS, reach)
		if spots.all(_can_stand.bind(body)):
			return spots
	spots = _ring_of(count, start, reach)
	# 有洞的場地：往圈中央挪可能反而掉進去，改挪到洞邊。
	if not get_tree().get_nodes_in_group(Hazard.GROUP).is_empty():
		for i in count:
			spots[i] = Hazard.safe_point(get_tree(), spots[i], body + STAND_CLEARANCE)
		return spots
	if not ArenaObstacles.blocks.is_empty():
		return _shift_blocked(spots, reach, body)
	for i in count:
		while not _can_stand(spots[i], body) and spots[i].distance_to(_zone.center) > STAND_PULL_STEP:
			spots[i] = spots[i].move_toward(_zone.center, STAND_PULL_STEP)
	return spots


## 場內有石頭：被擋到的人找最近的空位，離其他人至少一個身位。先找同一圈，再找裡面幾圈。
func _shift_blocked(spots: Array[Vector3], reach: Vector2, body: float) -> Array[Vector3]:
	var spare: Array[Vector3] = []
	for ring in STAND_INNER_RINGS:
		for spot in _ring_of(STAND_INNER_SPOTS, 0.0, (reach - Vector2.ONE * body * ring).max(Vector2.ZERO)):
			if _can_stand(spot, body):
				spare.append(spot)
	for i in spots.size():
		if _can_stand(spots[i], body):
			continue
		var nearest := INF
		var wanted := spots[i]
		for spot in spare:
			var free := true
			for j in spots.size():
				free = free and (j == i or spots[j].distance_to(spot) >= body * 2.0 + STAND_EDGE_GAP)
			if free and spot.distance_to(wanted) < nearest:
				nearest = spot.distance_to(wanted)
				spots[i] = spot
	return spots


func _ring_of(count: int, start: float, reach: Vector2) -> Array[Vector3]:
	var spots: Array[Vector3] = []
	if not ArenaBounds.is_round():
		# 橢圓照走一圈的長度平分，尖的兩端才不會擠在一起。walk_rim 走的方向跟角度變大的方向相反。
		var ring := ArenaBounds.walk_rim(reach, Vector3(cos(start), 0.0, sin(start)))
		for i in count:
			spots.append(_zone.center + ArenaBounds.point_on_rim(ring, -float(ring["length"]) * i / count))
		return spots
	for i in count:
		var angle := start + TAU * i / count
		spots.append(_zone.center + Vector3(cos(angle) * reach.x, 0.0, sin(angle) * reach.y))
	return spots


## 這裡站得下：在牆內、不在木箱或石頭上、不在洞裡、不在地雷圈裡。
func _can_stand(point: Vector3, body: float) -> bool:
	if not ArenaBounds.contains(point, body) or Crate.blocks(get_tree(), point, body + STAND_CLEARANCE) or Hazard.deadly_at(get_tree(), point, body + STAND_CLEARANCE) != null:
		return false
	for mine in get_tree().get_nodes_in_group(SlimeMine.GROUP):
		if ((mine as SlimeMine).global_position - point).length() < _cfg.mine_trigger_radius + STAND_CLEARANCE:
			return false
	return true


func _arm() -> void:
	phase = Phase.BOMBS
	_bomb_elapsed = 0.0
	_next_bomb_left = interval_at(0.0)
	for i in fighters.size():
		var character := fighters[i]
		character.invuln_left = maxf(_invuln_before[i] - _cfg.sudden_death_announce_time, 0.0)
		if not character.is_alive():
			continue
		character.health.set_one_hit(_cfg.sudden_death_hp)
		character.controls_locked = false
	armed.emit()


## 比賽結束了：沒爆的炸彈冒煙收掉。
func _stop() -> void:
	phase = Phase.DONE
	for bomb in pending_bombs():
		SpriteVfx.spawn(self, FIZZLE_VFX, bomb.position + Vector3.UP * 0.3, FIZZLE_VFX_WIDTH)
		bomb.queue_free()


## 下一顆丟哪：有機率瞄著某個留下來還活著的人（落在他附近），其他時候在安全區裡隨機挑。
## 都要落在安全區 ∩ 場地裡（瞄人那顆偏出圈就拉回圈裡）。
func _pick_drop_point() -> Vector3:
	var alive: Array[SlimeCharacter] = []
	for character in fighters:
		if character.is_alive():
			alive.append(character)
	if alive.is_empty() or randf() >= _cfg.bomb_target_chance:
		return _zone.random_point_inside(DROP_MARGIN)
	var target: SlimeCharacter = alive.pick_random()
	var angle := randf() * TAU
	var spread := sqrt(randf()) * _cfg.bomb_target_spread
	var point := target.global_position + Vector3(cos(angle), 0.0, sin(angle)) * spread
	point.y = 0.0
	point = ArenaBounds.oval_clamp(_zone.center, _zone.radius, point, DROP_MARGIN)
	return ArenaBounds.clamp_point(point, DROP_MARGIN)
