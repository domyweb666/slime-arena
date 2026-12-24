class_name Knockback
extends Node
## 擊飛：沿著指定方向滑出去（先快後慢），同時彈起一個拋物線高度。
## 時間、高度在 GameConfig 的「擊飛與眩暈」；距離由呼叫的人給（跳斬用 knockback_distance，
## 震地、撞到果凍護盾彈回來用「道具」那組的距離）。
## 受傷越重飛越遠：每一種擊飛都在這裡乘上受傷倍率（照被打之後剩下的血算），呼叫的人不用自己乘。

## 撞牆反彈：離牆不到這麼近算貼到牆；往牆那個方向的分量要超過這個值才彈（幾乎平行擦過去的不彈）。
const WALL_TOUCH_MARGIN := 0.02
const WALL_MIN_HEADING := 0.15
## 連鎖碰撞：被撞的人飛的方向 = 我飛的方向 + 「從我指向他」× 這個比例（撞偏一點就會往旁邊開）。
const CRASH_SIDE_SHARE := 0.6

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
## 連鎖碰撞（實驗規則 exp_crash）：這次擊飛會不會撞人、撞牆反彈（只有被跳斬打飛、被別人撞飛才會，arm_crash 打開）。
var _crash_armed := false
## 最一開始出手的人（被我撞到的人，擊殺算他的）、這次不能再撞的人、我是第幾層（0 = 直接被跳斬打飛）。
var _crash_attacker: SlimeCharacter
var _crash_skip: Array[SlimeCharacter] = []
var _crash_depth := 0


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "Knockback 必須掛在 SlimeCharacter 底下")
	_cfg = Cfg.data


## start_height：被打當下如果人在空中，從那個高度開始掉。distance：這次滑出去幾公尺（還沒乘受傷倍率）。
## 一定要在扣完血之後才呼叫，倍率才會照「被打之後剩下的血」算。
## duration、height：普攻那種輕輕推一下的自己給；負的就用 GameConfig 的擊飛時間與高度。
func start(direction: Vector3, start_height: float, distance: float, duration := -1.0, height := -1.0) -> void:
	assert(distance >= 0.0, "擊飛距離不能是負的：%.2f" % distance)
	assert(_cfg.knockback_time > 0.0, "knockback_time 要大於 0：%.2f" % _cfg.knockback_time)
	var multiplier := hurt_multiplier(_character.health.ratio())
	_direction = Vector3(direction.x, 0.0, direction.z).normalized()
	_distance = distance * multiplier
	_height = _cfg.knockback_height if height < 0.0 else height
	_duration = (_cfg.knockback_time if duration < 0.0 else duration) * pow(multiplier, _cfg.knockback_hurt_time_share)
	_time = 0.0
	_start_height = start_height
	_crash_armed = false
	_crash_attacker = null
	_crash_skip.clear()


## 連鎖碰撞（實驗規則）：這次擊飛路上會撞人、撞牆會反彈。要在 start() 之後呼叫。
## attacker 是最一開始出手的人（不會被撞）；from 是把我撞飛的人（不會撞回去），直接被跳斬打飛就是 null。
func arm_crash(attacker: SlimeCharacter, from: SlimeCharacter, depth: int) -> void:
	_crash_armed = true
	_crash_attacker = attacker
	_crash_depth = depth
	_crash_skip.append(attacker)
	if from != null:
		_crash_skip.append(from)


## 受傷倍率：1 + 加成 ×（1 − 剩血比例）。滿血 1 倍；加成 1.0 時半血 1.5 倍、沒血 2 倍。
static func hurt_multiplier(hp_ratio: float) -> float:
	var bonus := Cfg.data.knockback_hurt_bonus
	assert(bonus >= 0.0, "knockback_hurt_bonus 不能是負的：%.2f" % bonus)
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
	_time += delta
	var ratio := progress()
	# 位移曲線是 1-(1-u)²，所以速度是它的微分：一開始最快，線性降到 0。
	var speed := _distance * 2.0 * (1.0 - ratio) / _duration
	_character.velocity = _direction * speed
	# 撞到方塊圍牆或木箱只會被擋住（沿著滑），不扣血。
	_character.move_and_slide()
	_character.keep_in_arena()
	var arc := 4.0 * ratio * (1.0 - ratio)
	_character.visual_height = _height * arc + _start_height * (1.0 - ratio)
	if _crash_armed and speed >= _cfg.exp_crash_min_speed:
		_bounce_off_walls()
		_crash_into_others()
	return ratio >= 1.0


## 撞牆反彈：貼到圓牆、而且還在往外飛，就照那一點的法線彈開，剩下的距離打折。
func _bounce_off_walls() -> void:
	var limit := _cfg.arena_half_size - _cfg.body_radius - WALL_TOUCH_MARGIN
	var at := _character.global_position
	var bounced := false
	if absf(at.x) >= limit and _direction.x * at.x > 0.0 and absf(_direction.x) > WALL_MIN_HEADING:
		_direction.x = -_direction.x
		bounced = true
	if absf(at.z) >= limit and _direction.z * at.z > 0.0 and absf(_direction.z) > WALL_MIN_HEADING:
		_direction.z = -_direction.z
		bounced = true
	if not bounced:
		return
	_distance *= _cfg.exp_wall_bounce_keep
	_character.visual.hit_wobble(_direction, false)
	GameEvents.wall_bounced.emit(_character)


## 飛的路上碰到別人：把他撞飛（大致順著我飛的方向），我自己剩下的距離打折。一個人一趟只撞一次。
func _crash_into_others() -> void:
	if _crash_depth >= _cfg.exp_crash_max_depth:
		return
	for node in get_tree().get_nodes_in_group(SlimeCharacter.GROUP):
		var other := node as SlimeCharacter
		if other == _character or other in _crash_skip:
			continue
		if not other.is_alive() or other.is_invulnerable() or other.items.has_shield():
			continue
		if other.state == SlimeCharacter.State.KNOCKBACK:
			continue
		var offset := other.global_position - _character.global_position
		offset.y = 0.0
		if offset.length() >= _character.current_body_radius() + other.current_body_radius():
			continue
		_crash_skip.append(other)
		var push := _direction
		if offset.length() > 0.05:
			push = (_direction + offset.normalized() * CRASH_SIDE_SHARE).normalized()
		# 最一開始出手的人已經不在（理論上不會，角色死了也還在場景裡）：算我撞的。
		var attacker := _crash_attacker if is_instance_valid(_crash_attacker) else _character
		other.receive_crash(attacker, _character, push, _crash_depth + 1)
		_distance *= _cfg.exp_crash_keep
