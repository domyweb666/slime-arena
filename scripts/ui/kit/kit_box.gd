class_name KitBox
extends StyleBox
## 新介面的色塊：圓角的面、一圈深色粗描邊、面下緣一條深色、最下面露出一截厚度。
## 是 StyleBox，Label 的 normal、PanelContainer 的 panel、Button 的 normal、draw_style_box() 都能用。平常用 Kit.box() 建。
## 整塊都畫在給它的方框裡：最下面 depth 那一截是厚度，面只到「方框高 − depth」。
## 字會自動讓開描邊、下緣與厚度（content margin 在 Kit.box() 設好了）。

var fill := KitColors.WHITE
## 面下緣那條的顏色。
var shade := KitColors.WHITE
var outline := KitColors.OUTLINE
var radius := 16.0
var border := 4.0
## 底下露出的厚度。
var depth := 5.5
## 面下緣那條深色多高。
var lip := 7.0
## 壓下去多少（面往下移，厚度跟著變薄）。
var sink := 0.0
## 上緣往外多畫多少（從畫面上緣垂下來的牌子用，上面那一截在畫面外）。
var grow_top := 0.0
## 上面兩個角、下面兩個角要不要圓。
var round_top := true
var round_bottom := true
## 外面再套一圈亮邊（選到的牌）：亮邊多粗、亮邊外面的深色邊多粗。0 就沒有。
var ring := 0.0
var ring_edge := 0.0
var ring_color := KitColors.PIP

var _flat := StyleBoxFlat.new()


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	# 沒壓下去時面與描邊占的那一塊。
	var box := Rect2(rect.position.x, rect.position.y - grow_top, rect.size.x, rect.size.y + grow_top - depth)
	var pressed := Rect2(box.position + Vector2(0.0, sink), box.size)
	var bottom := rect.end.y
	if ring > 0.0:
		var outer := box.grow(ring + ring_edge)
		outer.size.y = bottom + ring + ring_edge - outer.position.y
		_paint(to_canvas_item, outer, outline, radius + ring + ring_edge)
		_paint(to_canvas_item, box.grow(ring), ring_color, radius + ring)
	# 描邊連同厚度：從面的上緣一路到方框的下緣。
	_paint(to_canvas_item, Rect2(pressed.position, Vector2(pressed.size.x, bottom - pressed.position.y)), outline, radius)
	var inner := pressed.grow(-border)
	var inner_radius := maxf(radius - border, 0.0)
	if lip > 0.0:
		_paint(to_canvas_item, inner, shade, inner_radius)
	_paint(to_canvas_item, Rect2(inner.position, inner.size - Vector2(0.0, lip)), fill, inner_radius)


func _get_draw_rect(rect: Rect2) -> Rect2:
	var grow := ring + ring_edge
	return rect.grow_individual(grow, grow + grow_top, grow, grow)


## 現在的面（描邊以內、下緣那條以上）在方框裡的哪一塊：自己在面上畫圖示時用。
func face_rect(rect: Rect2) -> Rect2:
	var top := rect.position.y - grow_top + sink + border
	return Rect2(rect.position.x + border, top, rect.size.x - border * 2.0, rect.end.y - depth + sink - border - lip - top)


func _paint(to_canvas_item: RID, rect: Rect2, color: Color, corner: float) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var top := roundi(corner) if round_top else 0
	var low := roundi(corner) if round_bottom else 0
	_flat.bg_color = color
	_flat.corner_radius_top_left = top
	_flat.corner_radius_top_right = top
	_flat.corner_radius_bottom_left = low
	_flat.corner_radius_bottom_right = low
	_flat.corner_detail = 12
	_flat.draw(to_canvas_item, rect)
