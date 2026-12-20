extends Node
## 安全區（autoload 名稱：SafeArea）：iPhone 橫拿時左右有瀏海與圓角、下面有 Home 橫條，這裡算出四邊各要讓開多少。
## 單位是畫布座標（專案的畫布高固定 720、寬跟著螢幕比例變），直接拿來擺 Control。
## 用法：擺東西時用 margin_*(平常離邊多遠)，並接 changed 重擺一次。
## 轉向（瀏海換邊）不一定會發視窗大小改變的訊號，所以每 POLL_TIME 秒自己再量一次；暫停中也照量。
##
## 電腦上沒有安全區，四邊都是 0。要模擬瀏海：godot --path . -- --safe-area=左,上,右,下（畫布座標）。
## iPhone 15（左右 59pt、下 21pt）大約是 --safe-area=108,0,108,38，視窗配 --resolution 1559x720。

signal changed

const FLAG := "--safe-area"
## 有瀏海那一邊，東西離安全區邊緣再留多遠。
const GAP := 12.0
const POLL_TIME := 0.25
## 命令列參數不合法時的結束代碼（跟 Cfg 一樣）。
const BAD_ARGUMENT_EXIT_CODE := 2

var left := 0.0
var top := 0.0
var right := 0.0
var bottom := 0.0
## 整張畫布多大。
var canvas_size := Vector2.ZERO

## 模擬的四邊（左、上、右、下）；沒在模擬是 null。
var _simulated: Variant = null
## 模擬的虛擬鍵盤高度（畫布座標）；負的是沒在模擬。
var _simulated_keyboard := -1.0
var _next_poll_msec := 0


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_argument()
	get_viewport().size_changed.connect(refresh)
	refresh()


func _process(_delta: float) -> void:
	if Time.get_ticks_msec() < _next_poll_msec:
		return
	_next_poll_msec = Time.get_ticks_msec() + int(POLL_TIME * 1000.0)
	refresh()


## 平常離邊 base 的東西，現在該離邊多遠（沒有瀏海的那一邊就是 base）。
func margin_left(base: float) -> float:
	return _margin(left, base)


func margin_top(base: float) -> float:
	return _margin(top, base)


func margin_right(base: float) -> float:
	return _margin(right, base)


func margin_bottom(base: float) -> float:
	return _margin(bottom, base)


## 畫布上不會被擋到的範圍。
func rect() -> Rect2:
	return Rect2(Vector2(left, top), canvas_size - Vector2(left + right, top + bottom))


## 把鋪滿全畫面的 control 四邊往內縮：每一邊平常留 base，有瀏海的那一邊讓開瀏海。
func inset(control: Control, base: Vector2) -> void:
	control.set_anchors_preset(Control.PRESET_FULL_RECT)
	control.offset_left = margin_left(base.x)
	control.offset_top = margin_top(base.y)
	control.offset_right = -margin_right(base.x)
	control.offset_bottom = -margin_bottom(base.y)


## 半徑 radius 的圓想放在 center：整個圓推回安全範圍裡（本來就在裡面就不動）。
func keep_circle_inside(center: Vector2, radius: float) -> Vector2:
	var area := rect().grow(-radius)
	return center.clamp(area.position, area.end)


## 換一組模擬的四邊（測試翻面用）。
func simulate(margins: Vector4) -> void:
	_simulated = margins
	refresh()


## 虛擬鍵盤現在蓋住畫面底部多高（畫布座標），沒跳出來是 0。電腦上沒有虛擬鍵盤，一律 0。
func keyboard_height() -> float:
	if _simulated_keyboard >= 0.0:
		return _simulated_keyboard
	var window_height := float(DisplayServer.window_get_size().y)
	if not DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD) or window_height <= 0.0:
		return 0.0
	return maxf(DisplayServer.virtual_keyboard_get_height(), 0.0) * canvas_size.y / window_height


## 假裝鍵盤跳出來這麼高（測試用，畫布座標）；給負的就不模擬。
func simulate_keyboard(height: float) -> void:
	_simulated_keyboard = height


## 重量一次，有變才發 changed。
func refresh() -> void:
	var canvas := get_viewport().get_visible_rect().size
	var margins := _measure(canvas)
	if canvas == canvas_size and margins == Vector4(left, top, right, bottom):
		return
	canvas_size = canvas
	left = margins.x
	top = margins.y
	right = margins.z
	bottom = margins.w
	changed.emit()


func _margin(inset_size: float, base: float) -> float:
	return maxf(base, inset_size + GAP) if inset_size > 0.0 else base


func _measure(canvas: Vector2) -> Vector4:
	if _simulated != null:
		return _simulated
	# 電腦的「安全區」是扣掉工作列的桌面範圍，跟遊戲視窗無關，不能拿來用。
	if not OS.has_feature("mobile"):
		return Vector4.ZERO
	var window_size := Vector2(DisplayServer.window_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if window_size.x <= 0.0 or window_size.y <= 0.0 or not safe.has_area():
		push_error("[SafeArea] 量不到安全區（視窗 %s、安全區 %s），先當作沒有瀏海" % [window_size, safe])
		return Vector4.ZERO
	# 螢幕像素 → 畫布座標（canvas_items + expand：畫布鋪滿整個視窗，直接照比例換）。
	safe.position -= Vector2(DisplayServer.window_get_position())
	var to_canvas := canvas / window_size
	return Vector4(
		maxf(safe.position.x, 0.0) * to_canvas.x,
		maxf(safe.position.y, 0.0) * to_canvas.y,
		maxf(window_size.x - safe.end.x, 0.0) * to_canvas.x,
		maxf(window_size.y - safe.end.y, 0.0) * to_canvas.y,
	)


## 找命令列的 --safe-area=左,上,右,下。值不合法就報錯並結束程式。
func _apply_argument() -> void:
	for argument in OS.get_cmdline_user_args():
		if not argument.begins_with(FLAG):
			continue
		var parts := argument.trim_prefix(FLAG + "=").split(",")
		var valid := argument.begins_with(FLAG + "=") and parts.size() == 4
		for part in parts:
			valid = valid and part.is_valid_float() and part.to_float() >= 0.0
		if not valid:
			push_error("命令列參數不合法：%s（要寫成 %s=左,上,右,下，例如 %s=108,0,108,38）" % [argument, FLAG, FLAG])
			get_tree().quit(BAD_ARGUMENT_EXIT_CODE)
			return
		_simulated = Vector4(parts[0].to_float(), parts[1].to_float(), parts[2].to_float(), parts[3].to_float())
		print("[SafeArea] 模擬瀏海：左 %s、上 %s、右 %s、下 %s" % [parts[0], parts[1], parts[2], parts[3]])
