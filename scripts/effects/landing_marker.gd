class_name LandingMarker
extends Node3D
## 放開跳斬後鎖定的落點圈：從起跳顯示到落地，裡面的填色越來越滿代表快砸下來了。
## 跳斬被打斷或落地後自己消失。

const MARKER_HEIGHT := 0.07
## 自己的落點圈跟瞄準時的落點圈同色（AimIndicator.ready_color()），放開前後才接得上。
const ENEMY_COLOR := Color(1.0, 0.25, 0.2)

var _character: SlimeCharacter
var _ring: GroundRing


func setup(character: SlimeCharacter, center: Vector3) -> void:
	_character = character
	position = Vector3(center.x, MARKER_HEIGHT, center.z)


func _ready() -> void:
	assert(_character != null, "LandingMarker 要先呼叫 setup() 再加進場景")
	var color := AimIndicator.ready_color() if _character.is_local_player else ENEMY_COLOR
	_ring = GroundRing.new()
	_ring.set_radius(_character.slash.cast_radius())
	_ring.set_ring_width(0.08)
	# 平塗：手繪圈線，跟瞄準時的落點圈（AimIndicator）同一張圖。
	_ring.use_sketch()
	_ring.set_colors(Color(color, 0.95), Color(color, 0.35))
	_ring.set_fill_ratio(0.0)
	_ring.material.render_priority = 2
	add_child(_ring)


func _process(_delta: float) -> void:
	if not is_instance_valid(_character) or not _character.slash.is_casting():
		queue_free()
		return
	_ring.set_fill_ratio(_character.slash.cast_progress())
