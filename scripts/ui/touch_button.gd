class_name TouchButton
extends Button
## 選單與結算用的按鈕，直接認手指，不靠「第一根手指模擬滑鼠」。
## 引擎內建的 Button 只認模擬出來的滑鼠，而那只給第一根手指：左拇指還壓著搖桿時，
## 用右手點「暫停」「繼續」會完全沒反應。這裡每根手指都認（電腦上滑鼠左鍵會模擬成觸控，照樣能點）。
## 按下去變暗縮一點，在按鈕上放開才算點到，滑出去放開就是取消。按到一樣發 pressed，並播一聲點擊。

enum Look {
	## 這一頁最主要的那顆（琥珀石板）。
	PRIMARY,
	## 其他動作（米色石板）。
	NORMAL,
	## 選項沒被選到（米色石板）。
	OPTION,
	## 選項被選到（綠色石板，跟排名板自己那列同一個綠）。
	OPTION_SELECTED,
	## 沒有底（自己畫圖示用）。
	BARE,
}

## 點擊範圍每一邊至少多大（畫布座標）：iPhone 橫拿高約 375～402pt 對到 720，44pt 最多約 85。
const MIN_TOUCH_SIZE := 88.0
const PRESSED_SCALE := 0.95
const PRESSED_TINT := Color(0.82, 0.82, 0.82)
## 點到的時候那一聲（每一顆按鈕都有）。
const CLICK_SOUND := &"ui_click"
const CLICK_VOLUME_DB := -4.0

var _touch_index := -1


## 建一顆：字、長相、大小、字多大。
static func create(label: String, look: Look, button_size: Vector2, font_size: int) -> TouchButton:
	var button := TouchButton.new()
	button.text = label
	button.custom_minimum_size = button_size
	button.add_theme_font_size_override(&"font_size", font_size)
	button.set_look(look)
	return button


func _init() -> void:
	# 滑鼠與鍵盤焦點都不收，只走下面的觸控。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE


func set_look(look: Look) -> void:
	if look == Look.BARE:
		add_theme_stylebox_override(&"normal", StyleBoxEmpty.new())
		return
	# 樣式都從 UiStyle 拿：底、描邊、厚度、字色。
	var kind := UiStyle.Kind.SECONDARY
	match look:
		Look.PRIMARY:
			kind = UiStyle.Kind.PRIMARY
		Look.OPTION_SELECTED:
			kind = UiStyle.Kind.OWN
	add_theme_stylebox_override(&"normal", UiStyle.button(kind))
	add_theme_color_override(&"font_color", UiStyle.button_text(kind))


## 點得到的範圍：按鈕本身，太小的話四邊往外補到 MIN_TOUCH_SIZE。
func touch_rect() -> Rect2:
	# 按住時自己會縮一點，所以用父層的座標換算（父層可能整塊縮小過，例如結算面板）。
	var parent := get_parent_control()
	var area := Rect2(position, size)
	if parent != null:
		area = parent.get_global_transform() * area
	var grow := (Vector2.ONE * MIN_TOUCH_SIZE - area.size).max(Vector2.ZERO) * 0.5
	return area.grow_individual(grow.x, grow.y, grow.x, grow.y)


## 手指正按在上面（還沒放開）。
func is_held() -> bool:
	return _touch_index != -1


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if _touch_index == -1 and not disabled and is_visible_in_tree() and touch_rect().has_point(event.position):
				_touch_index = event.index
				_show_pressed(true)
				get_viewport().set_input_as_handled()
		elif event.index == _touch_index:
			var hit: bool = not event.canceled and is_visible_in_tree() and touch_rect().has_point(event.position)
			_release()
			get_viewport().set_input_as_handled()
			if hit:
				Sfx.play(CLICK_SOUND, CLICK_VOLUME_DB)
				pressed.emit()
	elif event is InputEventScreenDrag and event.index == _touch_index:
		_show_pressed(touch_rect().has_point(event.position))
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	# 收起來或整個遊戲被停住時手指可能還在上面：放掉，下次出現才不會卡在按住的樣子。
	if what == NOTIFICATION_PAUSED or (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		_release()


func _release() -> void:
	_touch_index = -1
	_show_pressed(false)


## 縮一點用縮放、不動大小，排版不會跟著跳。
func _show_pressed(is_down: bool) -> void:
	pivot_offset = size * 0.5
	scale = Vector2.ONE * (PRESSED_SCALE if is_down else 1.0)
	self_modulate = PRESSED_TINT if is_down else Color.WHITE
