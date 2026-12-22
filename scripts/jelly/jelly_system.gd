class_name JellySystem
extends Node3D
## 搶果凍玩法的規則：地上長果凍、走過去吃掉、被打中噴出來、湊滿戴王冠撐時間。
## 身上幾顆記在 SlimeCharacter.jelly；體型、攻擊圈、走路速度由角色自己照顆數算。
## 一次只有一個人戴王冠：先湊滿的人戴著，掉到目標以下才輪到別人（倒數從頭算）。數值在 GameConfig 的「搶果凍」。

## 自然長出來的果凍離牆至少幾公尺、離任何史萊姆至少幾公尺，找位置最多試幾次。
const EDGE_MARGIN := 1.0
const MIN_SLIME_DISTANCE := 2.0
const PLACE_TRIES := 16
## 噴出來的往擊飛方向灑：左右各幾度以內，最近落在最遠距離的幾成。
const SPILL_SPREAD_DEGREES := 70.0
const SPILL_NEAR_RATIO := 0.35
const SPILL_TRIES := 8
## 人在空中高過這裡就吃不到地上的。
const EAT_MAX_HEIGHT := 0.5

## 現在戴王冠的人（沒有就是 null）與還要撐幾秒。
var crown_holder: SlimeCharacter
var crown_left := 0.0

var _cfg: GameConfig
var _match: MatchManager
var _zone: SafeZone
var _characters: Array[SlimeCharacter] = []
var _spawn_left := 0.0


func setup(match_manager: MatchManager, safe_zone: SafeZone, characters: Array[SlimeCharacter]) -> void:
	_match = match_manager
	_zone = safe_zone
	_characters = characters


func _ready() -> void:
	assert(_match != null and _zone != null, "JellySystem 要先呼叫 setup() 再加進場景")
	_cfg = Cfg.data
	assert(_cfg.jelly_full >= 1 and _cfg.jelly_crown_target >= 1, "搶果凍：jelly_full 與 jelly_crown_target 至少要 1")
	assert(_cfg.jelly_spill_pieces >= 1, "搶果凍：jelly_spill_pieces 至少要 1")
	_spawn_left = _cfg.jelly_spawn_interval
	GameEvents.character_hit.connect(_on_character_hit)
	GameEvents.character_died.connect(_on_character_died)
	GameEvents.crate_smashed.connect(_on_crate_smashed)
	for i in _cfg.jelly_start_count:
		_grow_one()


func _process(delta: float) -> void:
	if not _match.is_running():
		return
	_spawn_left -= delta
	if _spawn_left <= 0.0:
		_spawn_left = _cfg.jelly_spawn_interval
		if field_total() < _cfg.jelly_field_cap:
			_grow_one()
	_feed()
	_update_crown(delta)


## 地上現在一共幾顆。
func field_total() -> int:
	var total := 0
	for node in get_tree().get_nodes_in_group(JellyBit.GROUP):
		if not node.is_queued_for_deletion():
			total += (node as JellyBit).value
	return total


## 王冠撐了幾成 0～1（畫倒數用）。沒人戴就是 0。
func crown_progress() -> float:
	if crown_holder == null:
		return 0.0
	return clampf(1.0 - crown_left / _cfg.jelly_crown_hold, 0.0, 1.0)


## 從 from 往 direction 灑出 amount 顆。direction 是零向量就往四面八方灑。
func spill(from: Vector3, direction: Vector3, amount: int, color: Color) -> void:
	if amount <= 0:
		return
	var pieces := mini(amount, _cfg.jelly_spill_pieces)
	for i in pieces:
		# 除不盡的先分給前面幾塊，加起來剛好是 amount。
		var value := amount / pieces + (1 if i < amount % pieces else 0)
		_add_bit(value, color, from, _spill_point(from, direction), _cfg.jelly_spill_time)


func _grow_one() -> void:
	var point := _zone.random_point_inside(EDGE_MARGIN)
	for i in PLACE_TRIES:
		if _nearest_slime_distance(point) >= MIN_SLIME_DISTANCE:
			break
		point = _zone.random_point_inside(EDGE_MARGIN)
	_add_bit(1, FlatPalette.JELLY, point, point, 0.0)


func _add_bit(value: int, color: Color, from: Vector3, to: Vector3, flight_time: float) -> void:
	var bit := JellyBit.new()
	bit.setup(value, color, from, to, flight_time)
	add_child(bit)


func _nearest_slime_distance(point: Vector3) -> float:
	var nearest := INF
	for character in _characters:
		if character.is_alive():
			nearest = minf(nearest, character.flat_distance_to(point))
	return nearest


## 噴出來的一塊落在哪：場地內、不在木箱裡。
func _spill_point(from: Vector3, direction: Vector3) -> Vector3:
	var limit := _cfg.arena_half_size - _cfg.body_radius
	var point := from
	for i in SPILL_TRIES:
		var angle := randf() * TAU
		if direction != Vector3.ZERO:
			var spread := deg_to_rad(SPILL_SPREAD_DEGREES)
			angle = atan2(direction.x, direction.z) + randf_range(-spread, spread)
		var distance := _cfg.jelly_spill_distance * randf_range(SPILL_NEAR_RATIO, 1.0)
		point = from + Vector3(sin(angle), 0.0, cos(angle)) * distance
		point = Vector3(clampf(point.x, -limit, limit), 0.0, clampf(point.z, -limit, limit))
		if not Crate.blocks(get_tree(), point, _cfg.body_radius * 0.5):
			break
	return point


## 每塊落地的果凍：給搆得到的人裡最近的那個吃。
func _feed() -> void:
	for node in get_tree().get_nodes_in_group(JellyBit.GROUP):
		var bit := node as JellyBit
		if bit.is_queued_for_deletion() or not bit.is_landed():
			continue
		var eater: SlimeCharacter = null
		var best := INF
		for character in _characters:
			if not _can_eat(character):
				continue
			var distance := character.flat_distance_to(bit.global_position) - character.current_body_radius()
			if distance <= _cfg.jelly_eat_reach and distance < best:
				best = distance
				eater = character
		if eater == null:
			continue
		eater.jelly += bit.value
		GameEvents.jelly_eaten.emit(eater, bit.value, bit.global_position)
		bit.queue_free()


func _can_eat(character: SlimeCharacter) -> bool:
	return (
		character.is_alive() and character.state != SlimeCharacter.State.KNOCKBACK
		and character.visual_height <= EAT_MAX_HEIGHT
	)


func _update_crown(delta: float) -> void:
	if crown_holder != null and crown_holder.jelly < _cfg.jelly_crown_target:
		_give_crown(null)
	if crown_holder == null:
		var best: SlimeCharacter = null
		for character in _characters:
			if character.is_alive() and character.jelly >= _cfg.jelly_crown_target:
				if best == null or character.jelly > best.jelly:
					best = character
		if best != null:
			_give_crown(best)
		return
	crown_left = maxf(crown_left - delta, 0.0)
	if crown_left <= 0.0:
		_match.win_by_crown(crown_holder)


func _give_crown(character: SlimeCharacter) -> void:
	crown_holder = character
	crown_left = _cfg.jelly_crown_hold if character != null else 0.0
	GameEvents.crown_changed.emit(character)


func _on_character_hit(victim: SlimeCharacter, attacker: SlimeCharacter, damage: int, lethal: bool) -> void:
	# 打死的那一下由 _on_character_died 全部噴掉。
	if lethal or not _match.is_running():
		return
	var share := _cfg.jelly_hit_share * minf(float(damage) / float(_cfg.slash_damage), 1.0)
	var lost := mini(ceili(victim.jelly * share), victim.jelly)
	_burst(victim, attacker, lost, maxi(lost, _cfg.jelly_hit_min))


func _on_character_died(victim: SlimeCharacter, killer: SlimeCharacter) -> void:
	if _match.is_running():
		_burst(victim, killer, victim.jelly, maxi(victim.jelly, _cfg.jelly_death_min))


## 身上扣 lost 顆、地上灑 dropped 顆（身上不夠最低顆數時，多的是憑空給的，打小隻也有東西撿）。
func _burst(victim: SlimeCharacter, attacker: SlimeCharacter, lost: int, dropped: int) -> void:
	var direction := Vector3.ZERO
	if attacker != null:
		direction = victim.global_position - attacker.global_position
		direction.y = 0.0
		direction = direction.normalized()
	victim.jelly -= lost
	spill(victim.global_position, direction, dropped, victim.body_color)
	GameEvents.jelly_spilled.emit(victim, dropped, direction)


func _on_crate_smashed(_attacker: SlimeCharacter, at: Vector3) -> void:
	if _match.is_running():
		spill(at, Vector3.ZERO, _cfg.jelly_crate_count, FlatPalette.JELLY)
