class_name JellyBit
extends Node3D
## 地上的一塊果凍（搶果凍玩法）。噴出來的先沿拋物線飛到落點，落地後才撿得到。
## 誰撿得到、撿了加幾顆都由 JellySystem 決定，這裡只管自己在哪、長什麼樣。

const GROUP := &"jelly_bits"
const ARC_HEIGHT := 1.6

## 這一塊算幾顆。
var value := 1
var color := Color.WHITE

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _flight_time := 0.0
var _flown := 0.0
var _visual: JellyBitVisual


## 加進場景前呼叫。from 跟 to 一樣、flight_time 是 0 代表直接長在地上。
func setup(amount: int, tint: Color, from: Vector3, to: Vector3, flight_time: float) -> void:
	assert(amount >= 1, "一塊果凍至少算一顆：%d" % amount)
	value = amount
	color = tint
	_from = Vector3(from.x, 0.0, from.z)
	_to = Vector3(to.x, 0.0, to.z)
	_flight_time = flight_time
	position = _from if flight_time > 0.0 else _to


func _ready() -> void:
	add_to_group(GROUP)
	_visual = JellyBitVisual.new()
	_visual.name = "Visual"
	_visual.setup(value, color)
	add_child(_visual)


func _process(delta: float) -> void:
	if is_landed():
		return
	_flown = minf(_flown + delta, _flight_time)
	var ratio := _flown / _flight_time
	position = _from.lerp(_to, ratio)
	_visual.position.y = 4.0 * ratio * (1.0 - ratio) * ARC_HEIGHT
	if is_landed():
		_visual.on_land()


## 落地了沒（飛在空中時撿不到）。
func is_landed() -> bool:
	return _flown >= _flight_time


## 會落在哪（電腦對手看得到它往哪飛）。
func landing_point() -> Vector3:
	return _to
