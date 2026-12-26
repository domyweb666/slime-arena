class_name Knockback
extends Node
## 擊飛：沿著指定方向滑出去（先快後慢），同時彈起一個拋物線高度。
## 時間、高度在 GameConfig 的「擊飛與眩暈」；距離由呼叫的人給（跳斬用 knockback_distance，
## 震地、撞到果凍護盾彈回來用「道具」那組的距離）。
## 受傷越重飛越遠（開始縮圈後就不加了，見 zone_shrinking）：每一種擊飛都在這裡乘上受傷倍率（照被打之後剩下的血算），呼叫的人不用自己乘。

## 撞牆反彈：離牆不到這麼近算貼到牆；往牆那個方向的分量要超過這個值才彈（幾乎平行擦過去的不彈）。
const WALL_TOUCH_MARGIN := 0.02
const WALL_MIN_HEADING := 0.15
## 連鎖碰撞：被撞的人飛的方向 = 我飛的方向 + 「從我指向他」× 這個比例（撞偏一點就會往旁邊開）。
const CRASH_SIDE_SHARE := 0.6
## 距離以每秒 60 格飛出來的為準，手機慢、格數少也飛一樣遠（_travelled）。
const REFERENCE_STEP := 1.0 / 60.0

## 開始縮圈後是 true（SafeZone 每幀寫）：不再照受傷程度加遠，一律飛平常的距離（多米 2026-12-26）。
static var zone_shrinking := false

var _character: SlimeCharacter
var _cfg: GameConfig
var _direction := Vector3.ZERO
var _time := 0.0
var _start_height := 0.0
var _distance := 0.0
## 這次擊飛總共飛幾秒（受傷倍率會把它拉長一點）。
var _duration := 0.0
## 這次彈多高。
var _height := 0.0
## 這次先快後慢的曲線次方（2 = 原本：速度直線降到 0）。
var _power := 2.0
## 連鎖碰撞（實驗規則 exp_crash）：這次擊飛會不會撞人、撞牆反彈（只有被跳斬打飛、被別人撞飛才會，arm_crash 打開）。
var _crash_armed := false
## 最一開始出手的人（被我撞到的人，擊殺算他的）、這次不能再撞的人、我是第幾層（0 = 直接被跳斬打飛）。
var _crash_attacker: SlimeCharacter
var _crash_skip: Array[SlimeCharacter] = []
var _crash_depth := 0
## 第幾次擊飛：每次被打飛加一，用來分「同一次」（尖刺一次擊飛只扣一次血）。
var flight := 0
## 這次擊飛撞了幾次牆。
var wall_hits := 0


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "Knockback 必須掛在 SlimeCharacter 底下")
	_cfg = Cfg.data


## start_height：被打當下如果人在空中，從那個高度開始掉。distance：這次滑出去幾公尺（還沒乘受傷倍率）。
## 一定要在扣完血之後才呼叫，倍率才會照「被打之後剩下的血」算。
## duration、height：被矛拉過去的自己給；負的就用 GameConfig 的擊飛時間與高度。
func start(direction: Vector3, start_height: float, distance: float, duration := -1.0, height := -1.0) -> void:
	assert(distance >= 0.0, "擊飛距離不能是負的：%.2f" % distance)
	assert(_cfg.knockback_time > 0.0, "knockback_time 要大於 0：%.2f" % _cfg.knockback_time)
	var multiplier := hurt_multiplier(_character.health.ratio())
	_direction = Vector3(direction.x, 0.0, direction.z).normalized()
	_distance = distance * multiplier
	# 有的對手很重、有的很輕。自己給高度的（被拉過去）要剛好拉到那一點，不乘。
	if _character.kind != null and height < 0.0:
		_distance *= _character.kind.knock_taken()
	# 樣張「裂地」：一開始衝得更猛、後面更慢，彈得高一點；距離與時間不變，所以落點一樣。自己給高度的（被拉過去）不套。
	_power = SlashStyle.KNOCK_POWER if SlashStyle.cracking() and height < 0.0 else 2.0
	_height = (SlashStyle.KNOCK_HEIGHT if _power > 2.0 else _cfg.knockback_height) if height < 0.0 else height
	_duration = (_cfg.knockback_time if duration < 0.0 else duration) * pow(multiplier, _cfg.knockback_hurt_time_share)
	_time = 0.0
	_start_height = start_height
	_crash_armed = false
	_crash_attacker = null
	_crash_skip.clear()
	flight += 1
	wall_hits = 0
	_character.visual.launched(_direction, _height)


## 連鎖碰撞（實驗規則）：這次擊飛路上會撞人、撞牆會反彈。要在 start() 之後呼叫。
## attacker 是最一開始出手的人（不會被撞）；from 是把我撞飛的人（不會撞回去），直接被跳斬打飛就是 null。
func arm_crash(attacker: SlimeCharacter, from: SlimeCharacter, depth: int) -> void:
	_crash_armed = true
	_crash_attacker = attacker
	_crash_depth = depth
	_crash_skip.append(attacker)
	if from != null:
		_crash_skip.append(from)


## 這次擊飛最一開始是誰出手的（擊殺算他的）；不是被人打飛的是 null。
func launcher() -> SlimeCharacter:
	return _crash_attacker if _crash_armed and is_instance_valid(_crash_attacker) else null


## 飛到一半再多飛 meters 公尺（牌用）。快停下來才加的話加不多，不會突然瞬移。
func fly_further(meters: float) -> void:
	_distance += meters / maxf(1.0 - _travelled(progress()), 0.25)


## 飛到一半轉向（牌用）：往 direction 繼續飛，距離不變。
func steer(direction: Vector3) -> void:
	_direction = Vector3(direction.x, 0.0, direction.z).normalized()


## 現在往哪飛（水平、長度 1）。
func heading() -> Vector3:
	return _direction


## 受傷倍率：1 + 加成 ×（1 − 剩血比例）。滿血 1 倍；加成 1.0 時半血 1.5 倍、沒血 2 倍。
static func hurt_multiplier(hp_ratio: float) -> float:
	var bonus := Cfg.data.knockback_hurt_bonus
	assert(bonus >= 0.0, "knockback_hurt_bonus 不能是負的：%.2f" % bonus)
	if zone_shrinking:
		return 1.0
	return 1.0 + bonus * (1.0 - clampf(hp_ratio, 0.0, 1.0))


## 這次擊飛實際要飛幾公尺（已乘受傷倍率）。
func distance() -> float:
	return _distance


func progress() -> float:
	if _duration <= 0.0:
		return 1.0
	return clampf(_time / _duration, 0.0, 1.0)


## 每幀呼叫。回傳 true 代表擊飛結束。
func update(delta: float) -> bool:
	var this_flight := flight
	var before := _travelled(progress())
	var from := _character.global_position
	_time += delta
	var ratio := progress()
	# 這一格走「曲線上這一格的起點到終點」那麼長。拿這一格最後的速度乘時間的話，格子越長走得越短。
	_character.velocity = _direction * (_distance * maxf(_travelled(ratio) - before, 0.0) / maxf(delta, 0.0001))
	# 現在飛多快（連鎖碰撞用）：一開始最快，線性降到 0。
	var speed := _speed_at(ratio)
	# 撞到圍牆、木箱、石頭只會被擋住（沿著滑），不扣血。
	_character.move_and_slide()
	_character.keep_in_arena()
	var arc := 4.0 * ratio * (1.0 - ratio)
	_character.visual_height = _height * arc + _start_height * (1.0 - ratio)
	_crash_on_the_way(from, delta)
	if _crash_armed and speed >= _cfg.exp_crash_min_speed:
		_bounce_off_walls(speed)
		if _still_flying(this_flight):
			_crash_into_others(_character.global_position)
	elif not _crash_armed and wall_hits == 0:
		_touch_wall(speed)
	# 撞牆、撞人那一下可能把他打倒、打暈或重新打飛：那就不是這次擊飛結束。
	return ratio >= 1.0 and _still_flying(this_flight)


func _still_flying(this_flight: int) -> bool:
	return flight == this_flight and _character.state == SlimeCharacter.State.KNOCKBACK


## 格數少的時候一格會飛過兩公尺多，只看落點會從人身上跳過去：這一格每 1/60 秒的地方都補看一次。
## 每秒 60 格以上中間沒有點要補，跟只看落點一樣。
func _crash_on_the_way(from: Vector3, delta: float) -> void:
	if not _crash_armed or _duration <= 0.0:
		return
	var to := _character.global_position
	var steps := roundi(delta / REFERENCE_STEP)
	for step in range(1, steps):
		var share := float(step) / steps
		var ratio := clampf((_time - delta * (1.0 - share)) / _duration, 0.0, 1.0)
		if _speed_at(ratio) >= _cfg.exp_crash_min_speed:
			_crash_into_others(from.lerp(to, share))


## 飛到 ratio 的時候走了全程的幾成：先快後慢。每秒 60 格一格一格加起來剛好就是這條，
## 所以飛完會比全程少一格的份（1 - REFERENCE_STEP / 飛幾秒），數值都是照這樣調的，不要補回去。
func _travelled(ratio: float) -> float:
	if _power > 2.0:
		return (1.0 - pow(1.0 - ratio, _power)) * (1.0 - REFERENCE_STEP / _duration)
	return ratio * (2.0 - ratio - REFERENCE_STEP / _duration)


## 飛到 ratio 的時候多快（公尺／秒）：原本的曲線是 2 ×（1 − ratio）× 距離 ÷ 時間。
func _speed_at(ratio: float) -> float:
	return _distance * _power * pow(1.0 - ratio, _power - 1.0) / _duration


## 貼到牆或場內的石頭、而且還在往裡面撞：回傳那一面的法線（往場內）；沒撞到是零向量。
func _wall_ahead() -> Vector3:
	var at := _character.global_position
	var touch := _character.solid_radius() + WALL_TOUCH_MARGIN
	var normal := ArenaObstacles.normal_at(at, touch)
	if normal == Vector3.ZERO or _direction.dot(normal) > -WALL_MIN_HEADING:
		if ArenaBounds.contains(at, touch):
			return Vector3.ZERO
		normal = ArenaBounds.inward(at)
	return Vector3.ZERO if _direction.dot(normal) > -WALL_MIN_HEADING else normal


## 撞牆反彈：照那一面的法線彈開，剩下的距離打折。speed 是撞上那一刻多快。
func _bounce_off_walls(speed: float) -> void:
	var normal := _wall_ahead()
	if normal == Vector3.ZERO:
		return
	var attacker := launcher()
	_direction = ArenaBounds.reflect(_direction, normal)
	if attacker != null:
		_direction = attacker.perks.wall_bounce_direction(_character, _direction, normal)
	_distance *= attacker.perks.wall_bounce_keep(_cfg.exp_wall_bounce_keep) if attacker != null else _cfg.exp_wall_bounce_keep
	_character.visual.hit_wobble(_direction, false)
	GameEvents.wall_bounced.emit(_character)
	var this_flight := flight
	_report_wall(normal, speed)
	if attacker != null and wall_hits <= attacker.perks.wall_bounce_limit() and _still_flying(this_flight):
		attacker.perks.on_wall_bounce(_character, _wall_point(normal), normal)


## 不會反彈的擊飛（被盾彈開、被推開、被炸彈炸飛）撞上牆：只告訴機關，一次擊飛說一次。
func _touch_wall(speed: float) -> void:
	var normal := _wall_ahead()
	if normal != Vector3.ZERO:
		_report_wall(normal, speed)


func _report_wall(normal: Vector3, speed: float) -> void:
	wall_hits += 1
	Hazard.wall_hit(_character, _wall_point(normal), normal, speed)


func _wall_point(normal: Vector3) -> Vector3:
	return _character.global_position - normal * _character.solid_radius()


## 飛到 at 的時候碰到別人：把他撞飛（大致順著我飛的方向），我自己剩下的距離打折。一個人一趟只撞一次。
func _crash_into_others(at: Vector3) -> void:
	# 最一開始出手的人已經不在（理論上不會，角色死了也還在場景裡）：算我撞的。
	var attacker := _crash_attacker if is_instance_valid(_crash_attacker) else _character
	if _crash_depth >= _cfg.exp_crash_max_depth + attacker.perks.crash_depth_bonus():
		return
	var this_flight := flight
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		# 看的是出手的人跟他是不是對手：被玩家砸飛的敵人撞得到自己的同伴，也算玩家的。
		if other == _character or other in _crash_skip or not attacker.is_foe(other):
			continue
		if not other.is_alive() or other.is_invulnerable() or other.items.has_shield() or other.guards_from(at):
			continue
		if other.state == SlimeCharacter.State.KNOCKBACK:
			continue
		var offset := other.global_position - at
		offset.y = 0.0
		if offset.length() >= _character.current_body_radius() + other.current_body_radius():
			continue
		_crash_skip.append(other)
		var push := _direction
		if offset.length() > 0.05:
			push = (_direction + offset.normalized() * CRASH_SIDE_SHARE).normalized()
		push = attacker.perks.crash_push(_character, other, push)
		other.receive_crash(attacker, _character, push, _crash_depth + 1)
		_distance *= attacker.perks.crash_keep(_cfg.exp_crash_keep)
		_direction = attacker.perks.crash_direction(_character, _direction, _crash_skip)
		attacker.perks.on_crash(_character, other, _crash_depth + 1)
		if not _still_flying(this_flight):
			return
