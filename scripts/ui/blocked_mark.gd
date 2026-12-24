class_name BlockedMark
extends Control
## 按鈕暫時不能按的樣子：把 button 整顆變灰，右上角加一個小圖示說明原因（被網住、暈眩）。掛在那顆按鈕底下。

enum Reason { NONE, NET, STUN }

const GRAY_SHADER := preload("res://shaders/ui_blocked.gdshader")
## 小圖示的圓多大、描邊多粗；放在按鈕圓心往右上「按鈕面半徑 × 這個比例」。
const BADGE_RADIUS := 17.0
const BADGE_EDGE := 3.0
const BADGE_AT := Vector2(0.72, -0.72)
const LINE := 2.5
## 漩渦轉幾圈、一秒轉幾圈。
const SWIRL_TURNS := 2.0
const SWIRL_SPEED := 0.8

var reason := Reason.NONE

var _face_radius := 0.0
var _gray := ShaderMaterial.new()
var _clock := 0.0


## face_radius 是按鈕面的半徑。
static func attach(button: Control, face_radius: float) -> BlockedMark:
	var mark := BlockedMark.new()
	mark.name = "BlockedMark"
	mark._face_radius = face_radius
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mark._gray.shader = GRAY_SHADER
	mark.hide()
	button.add_child(mark)
	return mark


func set_reason(value: Reason) -> void:
	if value == reason:
		return
	reason = value
	visible = reason != Reason.NONE
	(get_parent() as Control).material = _gray if visible else null
	queue_redraw()


func _process(delta: float) -> void:
	if reason == Reason.STUN:
		_clock += delta
		queue_redraw()


func _draw() -> void:
	var look := UiStyle.skin()
	var at := size * 0.5 + BADGE_AT * _face_radius
	draw_circle(at, BADGE_RADIUS + BADGE_EDGE, look.field_text, true, -1.0, true)
	draw_circle(at, BADGE_RADIUS, look.chip_fill, true, -1.0, true)
	if reason == Reason.NET:
		_draw_net(at, look.field_text)
	elif reason == Reason.STUN:
		_draw_swirl(at, look.field_text)


## 網子：斜的格線，剪在圓裡。
func _draw_net(at: Vector2, color: Color) -> void:
	var reach := BADGE_RADIUS - 3.0
	for side: float in [-1.0, 1.0]:
		var along := Vector2(1.0, side).normalized()
		for step in [-1, 0, 1]:
			var off := along.orthogonal() * float(step) * reach * 0.55
			var half := along * sqrt(reach * reach - off.length_squared())
			draw_line(at + off - half, at + off + half, color, LINE, true)


func _draw_swirl(at: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 33:
		var ratio := float(i) / 32.0
		points.append(at + Vector2.from_angle(TAU * (ratio * SWIRL_TURNS + _clock * SWIRL_SPEED)) * ratio * (BADGE_RADIUS - 4.0))
	draw_polyline(points, color, LINE, true)
