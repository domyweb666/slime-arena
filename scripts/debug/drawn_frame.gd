extends RefCounted
## 截圖前等畫面真的畫完一格。視窗被縮到最小時引擎不畫靜止的畫面，直接等 frame_post_draw 會永遠等不到，這時自己畫一格。
## 用法：const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")，截圖前 await DrawnFrame.wait(get_tree())。

signal _finished(drawn: bool)

const TIMEOUT_MSEC := 10000


## 回傳有沒有等到。跟直接等 frame_post_draw 一樣，畫完當下就往下走；等太久就大聲報錯，不要整組卡住。
static func wait(tree: SceneTree) -> bool:
	var waiter := new()
	var deadline := Time.get_ticks_msec() + TIMEOUT_MSEC
	var on_drawn := func() -> void: waiter._finished.emit(true)
	var on_frame := func() -> void:
		if Time.get_ticks_msec() > deadline:
			waiter._finished.emit(false)
		elif not DisplayServer.window_can_draw():
			RenderingServer.force_draw(false)
	RenderingServer.frame_post_draw.connect(on_drawn)
	tree.process_frame.connect(on_frame)
	var drawn: bool = await waiter._finished
	RenderingServer.frame_post_draw.disconnect(on_drawn)
	tree.process_frame.disconnect(on_frame)
	if not drawn:
		push_error("截圖等不到畫面（視窗沒有在畫）")
	return drawn
