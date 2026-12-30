class_name CrowdDirector
extends Node3D
## 觀眾：玩家打得漂亮就加歡呼，滿了看台上的人跳起來，過一下往他附近丟一樣東西（CrowdDrop）。
## 只有玩家的表現算。電腦搶東西、拿木桶炸人也在這裡管（_guide_ais）：排在 AIController 之後、角色移動之前。

signal cheer_changed(value: float)
## 滿了的那一刻（接著馬上歸零）。
signal filled
signal dropped(item: CrowdDrop)

## 每種表現加多少。規格原本是 0.25、0.25、0.2、0.3、0.3；一場只打十幾秒，那樣一場平均不到半樣，
## 照同樣的比例加到一場 1～2 樣（量法：CrowdTest 的 --crowd-measure）。
const CHEER_WALL := 0.5
const CHEER_EXTRA_VICTIM := 0.5
const CHEER_CRASH := 0.4
const CHEER_KILL := 0.6
const CHEER_COMEBACK := 0.6
## 從圈外回來幾秒內砸中人才算。
const COMEBACK_TIME := 3.0

## 歡呼滿了之後幾秒才丟；丟在離玩家多近到多遠的地方；離牆、圈邊、洞、別人、別的東西至少多遠。
const DROP_DELAY := 2.0
const DROP_NEAR := 3.0
const DROP_FAR := 6.0
const DROP_MARGIN := 1.0
const PEOPLE_MARGIN := 1.3
const DROPS_APART := 2.2
const PLACE_TRIES := 60
## 從牆外幾公尺的看台丟；往鏡頭那邊（+Z）的看台看不到，至少要偏遠側這麼多。
const THROW_BEHIND_WALL := 2.0
const THROW_FAR_SHARE := 0.45

## 電腦會走去撿多遠以內的；落地幾秒後才動。
const AI_SEEK := 6.0
const AI_REACT := 0.7
## 東西離玩家這麼近時：只有這麼多機率去搶，走得也慢一點。
const NEAR_PLAYER := 5.0
const NEAR_PLAYER_CHANCE := 0.35
const NEAR_PLAYER_SPEED := 0.75
## 雞腿：血剩這個比例以下才特地去撿（路過照樣撿）。
const AI_HUNGRY := 0.8
## 別人的落點、紅區離自己多近就先閃，不去撿。
const AI_DANGER_MARGIN := 0.8
## 對手站在木桶旁邊：每隔幾秒想一次、這麼多機率去砸桶子；砸在離桶子中心多遠的地方。
const BARREL_THINK := 1.0
const BARREL_CHANCE := 0.25
const BARREL_LANDING := 1.2
## 這幾種對手有自己一套走法，不去撿也不砸桶子。
const BUSY_KINDS: Array[StringName] = [&"bomber", &"bull"]

## 0～1。
var cheer := 0.0
var stands: CrowdStands

var _gm: GameManager
var _pending: Array[float] = []
## 離上一次在圈外過了幾秒。
var _since_outside := INF
var _ais: Array[AIController] = []
## 每個東西的編號 → {電腦: 玩家在旁邊時敢不敢搶}。
var _bold: Dictionary[int, Dictionary] = {}
var _barrel_wait: Dictionary[AIController, float] = {}


func setup(gm: GameManager) -> void:
	_gm = gm


func _ready() -> void:
	process_priority = -5
	stands = CrowdStands.new()
	stands.name = "CrowdStands"
	stands.setup(_gm.arena)
	add_child(stands)
	for character in _gm.characters:
		for child in character.get_children():
			if child is AIController:
				_ais.append(child)
	GameEvents.wall_bounced.connect(_on_wall_bounced)
	GameEvents.slash_landed.connect(_on_slash_landed)
	GameEvents.crash_hit.connect(_on_crash_hit)
	GameEvents.character_died.connect(_on_character_died)
	# 先把模型讀好，第一次丟才不會卡一下。
	load(CrowdDrop.MODELS)


func _process(delta: float) -> void:
	_watch_zone(delta)
	for i in range(_pending.size() - 1, -1, -1):
		_pending[i] -= delta
		if _pending[i] > 0.0:
			continue
		_pending.remove_at(i)
		if _is_open():
			drop(RunData.DROPS.pick_random()["id"], pick_point())
	if _is_open():
		_guide_ais(delta)


## 還在打、不是突然死亡（一擊就倒那段不丟東西，也不加歡呼）。
func _is_open() -> bool:
	return _gm.match_manager.is_running() and not _gm.match_manager.is_sudden_death()


# ---------- 歡呼 ----------

## 加歡呼（只有玩家的表現才算，由呼叫的人判斷）。滿了就歸零，DROP_DELAY 秒後丟東西。
func add_cheer(amount: float) -> void:
	if not _is_open() or amount <= 0.0:
		return
	cheer += amount
	# 差一點點小數也算滿。
	if cheer >= 0.9999:
		cheer = 0.0
		_pending.append(DROP_DELAY)
		stands.cheer()
		Sfx.play(&"crowd_cheer", -3.0)
		filled.emit()
	cheer_changed.emit(cheer)


func _watch_zone(delta: float) -> void:
	var player := _gm.player
	# 自己跳出去再落回來之前在空中的那段不算。
	if player.is_alive() and player.state != SlimeCharacter.State.AIRBORNE and not _gm.safe_zone.is_inside(player.global_position):
		_since_outside = 0.0
	else:
		_since_outside += delta


## 被玩家砸飛的人撞上牆：一次擊飛只算第一下。
func _on_wall_bounced(character: SlimeCharacter) -> void:
	if character.state == SlimeCharacter.State.KNOCKBACK and character.knockback.wall_hits == 0 and character.knockback.launcher() == _gm.player:
		add_cheer(CHEER_WALL)


func _on_slash_landed(attacker: SlimeCharacter, center: Vector3, victims: Array, _kills: int) -> void:
	if attacker != _gm.player or victims.is_empty():
		return
	add_cheer(CHEER_EXTRA_VICTIM * (victims.size() - 1))
	if _since_outside <= COMEBACK_TIME and _gm.safe_zone.is_inside(center):
		_since_outside = INF
		add_cheer(CHEER_COMEBACK)


func _on_crash_hit(_flyer: SlimeCharacter, _victim: SlimeCharacter, attacker: SlimeCharacter, _lethal: bool) -> void:
	if attacker == _gm.player:
		add_cheer(CHEER_CRASH)


func _on_character_died(victim: SlimeCharacter, killer: SlimeCharacter) -> void:
	if killer == _gm.player and victim != killer:
		add_cheer(CHEER_KILL)


# ---------- 丟東西 ----------

## 從看台丟一樣東西到 at。
func drop(id: StringName, at: Vector3) -> CrowdDrop:
	var item := CrowdDrop.create(id, _gm, _stand_behind(at))
	item.position = Vector3(at.x, 0.0, at.z)
	_gm.add_child(item)
	var number := item.get_instance_id()
	item.tree_exited.connect(func() -> void: _bold.erase(number))
	dropped.emit(item)
	return item


## 落點那一側的看台上一點；靠鏡頭那側的看台在畫面外，改從左右兩邊或遠側丟。
func _stand_behind(at: Vector3) -> Vector3:
	var way := Vector3(at.x, 0.0, at.z).normalized() if Vector2(at.x, at.z).length() > 0.5 else Vector3.FORWARD
	way = Vector3(way.x, 0.0, minf(way.z, -THROW_FAR_SHARE)).normalized()
	return ArenaBounds.rim(way) + way * THROW_BEHIND_WALL + Vector3.UP * CrowdDrop.THROW_HEIGHT


## 玩家附近、圈內、牆內，不在石頭、洞、別人、別的東西上的一點。都找不到就在安全區裡隨便挑。
func pick_point() -> Vector3:
	for i in PLACE_TRIES:
		var offset := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * randf_range(DROP_NEAR, DROP_FAR)
		var point := _gm.player.global_position + offset
		point.y = 0.0
		if _is_clear(point):
			return point
	return _gm.safe_zone.random_point_inside(DROP_MARGIN)


func _is_clear(point: Vector3) -> bool:
	var zone := _gm.safe_zone
	if not ArenaBounds.contains(point, DROP_MARGIN) or not ArenaBounds.oval_contains(zone.center, zone.radius, point, DROP_MARGIN):
		return false
	if Crate.blocks(get_tree(), point, DROP_MARGIN) or Hazard.deadly_at(get_tree(), point, DROP_MARGIN) != null:
		return false
	for character in _gm.characters:
		if character.is_alive() and character.flat_distance_to(point) < PEOPLE_MARGIN:
			return false
	for node in get_tree().get_nodes_in_group(CrowdDrop.GROUP):
		if (node as CrowdDrop).global_position.distance_to(point) < DROPS_APART:
			return false
	return true


# ---------- 電腦 ----------

func _guide_ais(delta: float) -> void:
	var items: Array[CrowdDrop] = []
	for node in get_tree().get_nodes_in_group(CrowdDrop.GROUP):
		var item := node as CrowdDrop
		if item.is_ready_to_use():
			items.append(item)
	if items.is_empty():
		return
	for ai in _ais:
		var me := ai.get_parent() as SlimeCharacter
		if not ai.can_process() or not me.can_act() or (me.kind != null and me.kind.id in BUSY_KINDS):
			continue
		if _use_barrel(ai, me, items, delta) or me.slash.is_aiming or _in_danger(me):
			continue
		_fetch(ai, me, items)


## 走去撿最近一個用得到的。
func _fetch(ai: AIController, me: SlimeCharacter, items: Array[CrowdDrop]) -> void:
	var best: CrowdDrop = null
	var nearest := AI_SEEK
	for item in items:
		if item._age < AI_REACT or not item.is_wanted_by(me) or (item.id == &"chicken" and me.health.ratio() > AI_HUNGRY):
			continue
		var distance := me.flat_distance_to(item.global_position)
		if distance < nearest and (not _is_near_player(item, me) or _dares(ai, item)):
			nearest = distance
			best = item
	if best == null:
		return
	var way := best.global_position - me.global_position
	way.y = 0.0
	if way.length() > 0.05:
		ai.go(way.normalized() * (NEAR_PLAYER_SPEED if _is_near_player(best, me) else 1.0))


func _is_near_player(item: CrowdDrop, me: SlimeCharacter) -> bool:
	var player := _gm.player
	return me != player and player.is_alive() and player.flat_distance_to(item.global_position) < NEAR_PLAYER


## 玩家就在旁邊的東西敢不敢搶：每個電腦對每個東西只擲一次骰子。
func _dares(ai: AIController, item: CrowdDrop) -> bool:
	var asked: Dictionary = _bold.get_or_add(item.get_instance_id(), {})
	if not asked.has(ai):
		asked[ai] = randf() < NEAR_PLAYER_CHANCE
	return asked[ai]


## 對手站在木桶旁邊、自己又跳得到：偶爾去砸桶子。
func _use_barrel(ai: AIController, me: SlimeCharacter, items: Array[CrowdDrop], delta: float) -> bool:
	_barrel_wait[ai] = float(_barrel_wait.get(ai, BARREL_THINK)) - delta
	if _barrel_wait[ai] > 0.0 or not me.can_slash():
		return false
	for item in items:
		if not item.is_barrel() or not _has_foe_beside(me, item):
			continue
		var back := me.global_position - item.global_position
		back.y = 0.0
		var landing := item.global_position + back.limit_length(BARREL_LANDING)
		if back.length() < BARREL_LANDING or me.flat_distance_to(landing) > me.stats.slash_range:
			continue
		if not ArenaBounds.oval_contains(_gm.safe_zone.center, _gm.safe_zone.radius, landing, DROP_MARGIN) or Hazard.deadly_at(get_tree(), landing, me.solid_radius()) != null:
			continue
		_barrel_wait[ai] = BARREL_THINK
		if randf() >= BARREL_CHANCE:
			return false
		me.slash.cancel_aim()
		return me.slash.release_toward(landing - me.global_position)
	return false


func _has_foe_beside(me: SlimeCharacter, item: CrowdDrop) -> bool:
	var reach: float = RunData.drop(item.id)["radius"]
	return _gm.characters.any(func(other: SlimeCharacter) -> bool:
		return me.is_foe(other) and other.is_alive() and not other.is_invulnerable() and other.is_grounded() and other.flat_distance_to(item.global_position) < reach
	)


## 有人的落點或紅區罩到自己：先讓電腦自己閃。
func _in_danger(me: SlimeCharacter) -> bool:
	for other in _gm.characters:
		if other.is_foe(me) and other.slash.is_casting() and me.flat_distance_to(other.slash.cast_target) < other.slash.cast_radius() + AI_DANGER_MARGIN:
			return true
	for node in get_tree().get_nodes_in_group(SignatureMove.GROUP):
		var move := node as SignatureMove
		if move != me.signature and move.is_threatening() and move.area != null and move.area.contains(me.global_position, AI_DANGER_MARGIN):
			return true
	return false
