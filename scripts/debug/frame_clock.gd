extends RefCounted
## 測試用的時鐘：照幀數走，一幀算六十分之一秒。要配 godot 的 --fixed-fps 60，機器忙不忙結果才會一樣。
## 用法：const FrameClock := preload("res://scripts/debug/frame_clock.gd")

const FPS := 60


## 從開機到現在幾微秒。給照真實時間走的決勝特寫用（DecisiveFinale.clock）。
static func usec() -> int:
	return Engine.get_process_frames() * 1000000 / FPS


## 有沒有加 --fixed-fps 60：故意卡一下，下一幀還是六十分之一秒才算有。
static func is_fixed(tree: SceneTree) -> bool:
	OS.delay_msec(50)
	await tree.process_frame
	await tree.process_frame
	return is_equal_approx(tree.root.get_process_delta_time() / Engine.time_scale, 1.0 / FPS)
