class_name Knockback
extends Node
## 擊飛：沿著指定方向滑出去（先快後慢），同時彈起一個拋物線高度。
## 時間、高度在 GameConfig 的「擊飛與眩暈」；距離由呼叫的人給（跳斬用 knockback_distance，
## 震地、撞到果凍護盾彈回來用「道具」那組的距離）。
## 受傷越重飛越遠：每一種擊飛都在這裡乘上受傷倍率（照被打之後剩下的血算），呼叫的人不用自己乘。

var _character: SlimeCharacter
var _cfg: GameConfig
var _direction := Vector3.ZERO
var _time := 0.0
var _start_height := 0.0
var _distance := 0.0
## 這次擊飛總共飛幾秒（受傷倍率會把它拉長一點）。
var _duration := 0.0


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "Knockback 必須掛在 SlimeCharacter 底下")
	_cfg = Cfg.data


## start_height：被打當下如果人在空中，從那個高度開始掉。distance：這次滑出去幾公尺（還沒乘受傷倍率）。
## 一定要在扣完血之後才呼叫，倍率才會照「被打之後剩下的血」算。
func start(direction: Vector3, start_height: float, distance: float) -> void:
	assert(distance >= 0.0, "擊飛距離不能是負的：%.2f" % distance)
	assert(_cfg.knockback_time > 0.0, "knockback_time 要大於 0：%.2f" % _cfg.knockback_time)
	var multiplier := hurt_multiplier(_character.health.ratio())
	_direction = Vector3(direction.x, 0.0, direction.z).normalized()
	_distance = distance * multiplier
	_duration = _cfg.knockback_time * pow(multiplier, _cfg.knockback_hurt_time_share)
	_time = 0.0
	_start_height = start_height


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
	_character.visual_height = _cfg.knockback_height * arc + _start_height * (1.0 - ratio)
	return ratio >= 1.0
