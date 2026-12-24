class_name LandingMarker
extends Node3D
## 放開跳斬後鎖定的落點，從起跳顯示到落地，跳斬被打斷或落地後自己消失。
## 自己的：跟瞄準時同一個圈。
## 敵人的（2026-12-22 多米選「影子先到」）：會被砸到的範圍整片紅，中間一塊影子越來越大，長到最大就是砸下來。

const MARKER_HEIGHT := 0.07
const SHADOW_HEIGHT := 0.075
## 卡通模式敵人的紅（平塗模式用 FlatPalette.FX_RED）。
const ENEMY_COLOR := Color(1.0, 0.25, 0.2)
const ENEMY_ALPHA := 0.55
const SHADOW_ALPHA := 0.6
## 影子的半徑占攻擊圈的幾成：剛起跳、落地前。
const SHADOW_FROM := 0.17
const SHADOW_TO := 0.73

var _character: SlimeCharacter
## 敵人落點中間那塊影子；自己的落點沒有。
var _shadow: GroundRing


func setup(character: SlimeCharacter, center: Vector3) -> void:
	_character = character
	position = Vector3(center.x, 0.0, center.z)


func _ready() -> void:
	assert(_character != null, "LandingMarker 要先呼叫 setup() 再加進場景")
	var ring := _add_disc("Area", MARKER_HEIGHT, 2)
	ring.set_radius(_character.slash.cast_radius())
	if _character.is_local_player:
		AimIndicator.style_ring(ring, true)
		return
	var look := LookFx.current()
	if look != null:
		look.style_danger(ring)
		_shadow = _add_disc("Shadow", SHADOW_HEIGHT, 3)
		look.style_danger_shadow(_shadow)
		_grow_shadow()
		return
	var red := FlatPalette.FX_RED if Art.is_flat() else ENEMY_COLOR
	ring.set_ring_width(0.0)
	ring.set_colors(Color(red, 0.0), Color(red, ENEMY_ALPHA))
	_shadow = _add_disc("Shadow", SHADOW_HEIGHT, 3)
	_shadow.set_ring_width(0.0)
	_shadow.set_colors(Color(FlatPalette.INK, 0.0), Color(FlatPalette.INK, SHADOW_ALPHA))
	_grow_shadow()


func _process(_delta: float) -> void:
	if not is_instance_valid(_character) or not _character.slash.is_casting():
		queue_free()
		return
	if _shadow != null:
		_grow_shadow()


func _grow_shadow() -> void:
	var slash := _character.slash
	_shadow.set_radius(slash.cast_radius() * lerpf(SHADOW_FROM, SHADOW_TO, slash.cast_progress()))


func _add_disc(disc_name: String, height: float, priority: int) -> GroundRing:
	var disc := GroundRing.new()
	disc.name = disc_name
	disc.position.y = height
	disc.material.render_priority = priority
	add_child(disc)
	return disc
