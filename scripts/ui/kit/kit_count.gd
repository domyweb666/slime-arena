class_name KitCount
extends Control
## 新介面的數字牌：一塊色塊，前後小字、中間一個大的亮色數字（「還剩 4 人」）。用 Kit.count_plate() 建，set_parts() 換字。
## 寬度跟著字變，高度固定（含最下面那截厚度）。

## 整塊多高、字離左右描邊多遠、三段字中間隔多少、字的中心比面的中心低多少。
const HEIGHT := 67.0
const PAD := 28.0
const GAP := 7.0
const TEXT_DROP := 1.5

var tone := KitColors.Tone.RED:
	set(value):
		tone = value
		_box = null
		queue_redraw()
var small_size := 23
var big_size := 42
var number_color := KitColors.NUMBER

var _prefix := ""
var _number := ""
var _suffix := ""
var _box: KitBox


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 換字：前面的小字、中間的大數字、後面的小字。
func set_parts(prefix: String, number: String, suffix: String) -> void:
	if prefix == _prefix and number == _number and suffix == _suffix:
		return
	_prefix = prefix
	_number = number
	_suffix = suffix
	update_minimum_size()
	queue_redraw()


func _get_minimum_size() -> Vector2:
	return Vector2(_text_width() + (PAD + Kit.BORDER) * 2.0, HEIGHT)


func _parts() -> Array[Array]:
	var parts: Array[Array] = []
	for part: Array in [[_prefix, small_size, KitColors.ink(tone)], [_number, big_size, number_color], [_suffix, small_size, KitColors.ink(tone)]]:
		if not (part[0] as String).is_empty():
			parts.append(part)
	return parts


func _text_width() -> float:
	var font := get_theme_default_font()
	var width := 0.0
	for part in _parts():
		width += font.get_string_size(part[0], HORIZONTAL_ALIGNMENT_LEFT, -1.0, part[1]).x + GAP
	return maxf(width - GAP, 0.0)


func _draw() -> void:
	if _box == null:
		_box = Kit.box(tone)
	var area := Rect2(Vector2.ZERO, size)
	draw_style_box(_box, area)
	var font := get_theme_default_font()
	var face := _box.face_rect(area)
	var x := face.get_center().x - _text_width() * 0.5
	var y := face.get_center().y + TEXT_DROP
	for part in _parts():
		var width := font.get_string_size(part[0], HORIZONTAL_ALIGNMENT_LEFT, -1.0, part[1]).x
		Kit.draw_text(self, font, Vector2(x + width * 0.5, y), part[0], part[1], part[2])
		x += width + GAP
