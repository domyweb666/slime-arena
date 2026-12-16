class_name Shockwave
extends Node3D
## 落地震波：一圈往外擴散、變細、淡出的環，加上一塊瞬間閃一下的圓（就是實際的攻擊範圍）。
## 也可以反過來播（往內收），復活時用。

const WAVE_HEIGHT := 0.09
const FLASH_HEIGHT := 0.08
const START_RATIO := 0.3
const END_RATIO := 1.3
const STRONG_END_RATIO := 1.55

var _radius := 2.0
var _color := Color.WHITE
var _strong := false
var _reverse := false
var _duration := 0.4
var _elapsed := 0.0
var _wave: GroundRing
var _flash: GroundRing


## strong：有打中人時環更粗、擴得更遠。reverse：往內收（復活用）。
func setup(center: Vector3, radius: float, color: Color, strong: bool, reverse := false) -> void:
	position = Vector3(center.x, 0.0, center.z)
	_radius = radius
	_color = color
	_strong = strong
	_reverse = reverse
	_duration = Cfg.data.shockwave_time


func _ready() -> void:
	_wave = GroundRing.new()
	_wave.position.y = WAVE_HEIGHT
	_wave.material.render_priority = 4
	var ring_color := _color.lerp(Color.WHITE, 0.6)
	_wave.set_colors(Color(ring_color, 1.0), Color(ring_color, 0.0))
	add_child(_wave)

	_flash = GroundRing.new()
	_flash.position.y = FLASH_HEIGHT
	_flash.material.render_priority = 3
	_flash.set_radius(_radius)
	_flash.set_ring_width(0.0)
	_flash.set_colors(Color(1, 1, 1, 0), Color(1, 1, 1, 0.7 if _strong else 0.45))
	_flash.visible = not _reverse
	add_child(_flash)
	_apply(0.0)


func _process(delta: float) -> void:
	_elapsed += delta
	var ratio := _elapsed / _duration
	if ratio >= 1.0:
		queue_free()
		return
	_apply(ratio)


func _apply(ratio: float) -> void:
	var eased := 1.0 - pow(1.0 - ratio, 3.0)
	var end_ratio := STRONG_END_RATIO if _strong else END_RATIO
	var spread := lerpf(START_RATIO, end_ratio, eased)
	if _reverse:
		spread = lerpf(end_ratio, START_RATIO, eased)
	_wave.set_radius(_radius * spread)
	var thick := 0.42 if _strong else 0.28
	_wave.set_ring_width(lerpf(thick, 0.04, eased))
	_wave.set_opacity(pow(1.0 - ratio, 1.5))
	_flash.set_opacity(clampf(1.0 - ratio * 3.5, 0.0, 1.0))
