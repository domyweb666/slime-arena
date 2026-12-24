extends Node
## 量每幀時間（開發用，正常遊玩不會載入）：電腦對打，暖身後量一段時間，把腳本、物理、畫面分開印出來。
## 用法：godot --path . --resolution 1280x720 --disable-vsync res://scenes/debug/PerfProbe.tscn -- --autotest-perf --fighters=10 --arena=28
## 要看哪個函式最耗時：前面再加 -d --profiling。
## 玩家那一格站著不動、打不死；目標殺數調高、對戰時間停住，才不會量到一半就結束。

const FLAG := "--autotest-perf"
const MATCH_SCENE_PATH := "res://scenes/main/Main.tscn"
const WARMUP_TIME := 6.0
const MEASURE_TIME := 20.0


## 掛在每幀最前面與最後面，量所有 _process 加起來花多久。
class Mark extends Node:
	var stamp := 0

	func _process(_delta: float) -> void:
		stamp = Time.get_ticks_usec()


var _first := Mark.new()
var _last := Mark.new()


func _ready() -> void:
	if not FLAG in OS.get_cmdline_user_args():
		push_error("效能測試要加 %s，不然會寫到真的存檔" % FLAG)
		get_tree().quit(Cfg.BAD_ARGUMENT_EXIT_CODE)
		return
	_first.process_priority = -10000
	_last.process_priority = 10000
	add_child(_first)
	add_child(_last)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	_run.call_deferred()


func _run() -> void:
	seed(7)
	Cfg.data.lives = 999
	get_tree().change_scene_to_file(MATCH_SCENE_PATH)
	await get_tree().create_timer(0.2).timeout
	while not get_tree().current_scene is GameManager:
		await get_tree().process_frame
	var gm := get_tree().current_scene as GameManager
	gm.match_manager.rules.kill_target = 9999
	gm.safe_zone.lethal = false
	var viewport := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	await get_tree().create_timer(WARMUP_TIME).timeout

	var scripts: Array[float] = []
	var physics: Array[float] = []
	var render_cpu: Array[float] = []
	var render_gpu: Array[float] = []
	var whole: Array[float] = []
	var draws: Array[float] = []
	var started := Time.get_ticks_msec()
	var previous := Time.get_ticks_usec()
	while Time.get_ticks_msec() - started < MEASURE_TIME * 1000.0:
		gm.match_manager.time_left = Cfg.data.match_duration - 5.0
		gm.player.health.reset()
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		whole.append((now - previous) / 1000.0)
		previous = now
		scripts.append((_last.stamp - _first.stamp) / 1000.0)
		physics.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		render_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport) + RenderingServer.get_frame_setup_time_cpu())
		render_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		draws.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	print("[perf] %d 人、%.0f 公尺，%d 幀（毫秒：平均／第 95 百分位）" % [gm.characters.size(), ArenaBounds.radius * 2.0, whole.size()])
	for line: Array in [["整幀", whole], ["腳本", scripts], ["物理", physics], ["畫面 CPU", render_cpu], ["畫面 GPU", render_gpu], ["繪製次數", draws]]:
		print("[perf] %s　%s" % [line[0], _summary(line[1])])
	get_tree().quit()


func _summary(values: Array[float]) -> String:
	values.sort()
	var total := 0.0
	for value in values:
		total += value
	return "%.2f／%.2f" % [total / values.size(), values[int(values.size() * 0.95)]]
