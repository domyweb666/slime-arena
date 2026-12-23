extends Node
## 設定入口（autoload 名稱：Cfg）。
## 數值本身在 resources/game_config.tres，這裡只負責載入一次給大家用。
## 命令列可以覆寫撿取模式（只有 --mode=classic 用得到）：godot --path . -- --mode=classic --pickup-mode=books|both|items
## 連斬、存兩格、連鎖碰撞（GameConfig「實驗：連斬與存兩格」）預設都開；-- --exp-off 三個都關＝舊規則。
## 關掉之後可以單獨開回來（寫在 --exp-off 後面）：-- --exp-chain、-- --exp-charges=1|2、-- --exp-crash
## 草叢預設不放；要放回來：-- --grass。-- --no-grass 是關掉（兩個都寫就照後面那個）。
## 玩法：-- --mode=jelly 是搶果凍（預設，GameConfig「搶果凍」），-- --mode=classic 是原本的 11 殺。兩個都寫就照後面那個。
## 值不合法就報錯並結束程式，不會默默用預設值跑。

const CONFIG_PATH := "res://resources/game_config.tres"
const PICKUP_MODE_FLAG := "--pickup-mode"
const PICKUP_MODE_VALUES := {
	"books": GameConfig.PickupMode.BOOKS_ONLY,
	"both": GameConfig.PickupMode.BOTH,
	"items": GameConfig.PickupMode.ITEMS_ONLY,
}
## 實驗規則的參數都用這個開頭，不認得的一律報錯。
const EXPERIMENT_PREFIX := "--exp-"
const CHAIN_FLAG := "--exp-chain"
const CHARGES_FLAG := "--exp-charges"
const CHARGES_VALUES := ["1", "2"]
const CRASH_FLAG := "--exp-crash"
const OFF_FLAG := "--exp-off"
const MODE_FLAG := "--mode"
const NO_GRASS_FLAG := "--no-grass"
const GRASS_FLAG := "--grass"
## 命令列參數不合法時的結束代碼。
const BAD_ARGUMENT_EXIT_CODE := 2

var data: GameConfig


func _enter_tree() -> void:
	data = load(CONFIG_PATH) as GameConfig
	assert(data != null, "讀不到設定檔 %s" % CONFIG_PATH)
	_apply_pickup_mode_argument()
	_apply_experiment_arguments()
	_apply_grass_arguments()
	_apply_mode_argument()


## 找命令列的 --pickup-mode=xxx，有就覆寫 data.pickup_mode。
func _apply_pickup_mode_argument() -> void:
	for argument in OS.get_cmdline_user_args():
		if not argument.begins_with(PICKUP_MODE_FLAG):
			continue
		var value := argument.trim_prefix(PICKUP_MODE_FLAG)
		if not value.begins_with("=") or not PICKUP_MODE_VALUES.has(value.trim_prefix("=")):
			_reject_argument(argument)
			return
		data.pickup_mode = PICKUP_MODE_VALUES[value.trim_prefix("=")]
		print("[Cfg] 撿取模式由命令列指定：%s" % value.trim_prefix("="))


## 找命令列的 --exp-off、--exp-chain、--exp-crash、--exp-charges=N，照寫的順序套用。
func _apply_experiment_arguments() -> void:
	for argument in OS.get_cmdline_user_args():
		if not argument.begins_with(EXPERIMENT_PREFIX):
			continue
		if argument == OFF_FLAG:
			data.exp_chain_on_hit = false
			data.exp_slash_charges = 1
			data.exp_crash = false
			print("[Cfg] 舊規則：連斬、存兩格、連鎖碰撞都關")
			continue
		if argument == CHAIN_FLAG:
			data.exp_chain_on_hit = true
			print("[Cfg] 實驗規則：連斬（打中還一格）")
			continue
		if argument == CRASH_FLAG:
			data.exp_crash = true
			print("[Cfg] 實驗規則：連鎖碰撞與撞牆反彈")
			continue
		var value := argument.trim_prefix(CHARGES_FLAG + "=")
		if not argument.begins_with(CHARGES_FLAG + "=") or not value in CHARGES_VALUES:
			push_error(
				"命令列參數不合法：%s（只有 %s、%s、%s 與 %s=1 或 2）" % [argument, OFF_FLAG, CHAIN_FLAG, CRASH_FLAG, CHARGES_FLAG]
			)
			get_tree().quit(BAD_ARGUMENT_EXIT_CODE)
			return
		data.exp_slash_charges = int(value)
		print("[Cfg] 實驗規則：跳斬存 %d 格" % data.exp_slash_charges)


## 找命令列的 --grass、--no-grass，照寫的順序套用：--grass 把草叢開回來，--no-grass 關掉。
func _apply_grass_arguments() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument == GRASS_FLAG:
			data.grass_enabled = true
			print("[Cfg] 場上放草叢")
		elif argument == NO_GRASS_FLAG:
			data.grass_enabled = false
			print("[Cfg] 場上不放草叢")


## 沒寫 --mode 就是搶果凍；--mode=classic 才是原本的 11 殺。
func _apply_mode_argument() -> void:
	var jelly := true
	var has_pickup_mode := false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(PICKUP_MODE_FLAG):
			has_pickup_mode = true
		if argument.get_slice("=", 0) != MODE_FLAG:
			continue
		match argument:
			MODE_FLAG + "=jelly":
				jelly = true
			MODE_FLAG + "=classic":
				jelly = false
			_:
				push_error("命令列參數不合法：%s（要寫成 %s=jelly 或 %s=classic）" % [argument, MODE_FLAG, MODE_FLAG])
				get_tree().quit(BAD_ARGUMENT_EXIT_CODE)
				return
	if not jelly:
		print("[Cfg] 玩法：原本的 11 殺")
		return
	if has_pickup_mode:
		push_error("%s 要跟 %s=classic 一起用，搶果凍固定出技能書與問號箱" % [PICKUP_MODE_FLAG, MODE_FLAG])
		get_tree().quit(BAD_ARGUMENT_EXIT_CODE)
		return
	use_jelly_mode()
	print("[Cfg] 玩法：搶果凍")


## 切到搶果凍：技能書與問號箱都出，場長與出書節奏換成搶果凍的。要在建對戰場景之前呼叫。
func use_jelly_mode() -> void:
	data.jelly_mode = true
	data.pickup_mode = GameConfig.PickupMode.BOTH
	copy_jelly_timings()


## 搶果凍自己的場長與出書節奏抄到共用的欄位（模擬改了 jelly_ 開頭的數值要再抄一次）。
func copy_jelly_timings() -> void:
	data.match_duration = data.jelly_match_duration
	data.book_first_spawn_delay = data.jelly_book_first_delay
	data.book_spawn_interval = data.jelly_book_interval
	data.book_max_on_field = data.jelly_book_max


func _reject_argument(argument: String) -> void:
	push_error(
		"命令列參數不合法：%s（要寫成 %s=books、%s=both 或 %s=items）"
		% [argument, PICKUP_MODE_FLAG, PICKUP_MODE_FLAG, PICKUP_MODE_FLAG]
	)
	get_tree().quit(BAD_ARGUMENT_EXIT_CODE)
