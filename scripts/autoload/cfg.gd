extends Node
## 設定入口（autoload 名稱：Cfg）。
## 數值本身在 resources/game_config.tres，這裡只負責載入一次給大家用。
## 命令列可以覆寫撿取模式：godot --path . -- --pickup-mode=books|both|items
## 連斬、存兩格、連鎖碰撞（GameConfig「實驗：連斬與存兩格」）預設都開；-- --exp-off 三個都關＝舊規則。
## 關掉之後可以單獨開回來（寫在 --exp-off 後面）：-- --exp-chain、-- --exp-charges=1|2、-- --exp-crash
## 草叢預設不放；要放回來：-- --grass。-- --no-grass 是關掉（兩個都寫就照後面那個）。
## 玩法只有一種（先拿到目標殺數）。舊指令裡的 -- --mode=classic 照收，其他的 --mode 報錯。
## 人數、目標殺數、場地直徑（沒指定 MatchRules.next 時的預設）：-- --fighters=4～10、-- --kills=1～99、-- --arena=12～40（公尺）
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
const FIGHTERS_FLAG := "--fighters"
const KILLS_FLAG := "--kills"
const ARENA_FLAG := "--arena"
const MAX_KILLS := 99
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
	_check_mode_argument()
	data.fighter_count = _int_argument(FIGHTERS_FLAG, data.fighter_count, MatchRules.MIN_FIGHTERS, MatchRules.MAX_FIGHTERS)
	data.kill_target = _int_argument(KILLS_FLAG, data.kill_target, 1, MAX_KILLS)
	data.arena_diameter = _int_argument(
		ARENA_FLAG, roundi(data.arena_diameter), int(MatchRules.MIN_ARENA_DIAMETER), int(MatchRules.MAX_ARENA_DIAMETER)
	)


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


## 玩法只剩 classic（先拿到目標殺數）：--mode=classic 照收，寫別的就報錯。
func _check_mode_argument() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.get_slice("=", 0) == MODE_FLAG and argument != MODE_FLAG + "=classic":
			push_error("命令列參數不合法：%s（只有 %s=classic）" % [argument, MODE_FLAG])
			get_tree().quit(BAD_ARGUMENT_EXIT_CODE)
			return


## 找命令列的 flag=整數，沒寫就回傳 fallback；不是範圍內的整數就報錯並結束程式。
func _int_argument(flag: String, fallback: int, least: int, most: int) -> int:
	var value := fallback
	for argument in OS.get_cmdline_user_args():
		if argument.get_slice("=", 0) != flag:
			continue
		var text := argument.trim_prefix(flag).trim_prefix("=")
		if not text.is_valid_int() or text.to_int() < least or text.to_int() > most:
			push_error("命令列參數不合法：%s（要寫成 %s=%d～%d 的整數）" % [argument, flag, least, most])
			get_tree().quit(BAD_ARGUMENT_EXIT_CODE)
			return fallback
		value = text.to_int()
	return value


func _reject_argument(argument: String) -> void:
	push_error(
		"命令列參數不合法：%s（要寫成 %s=books、%s=both 或 %s=items）"
		% [argument, PICKUP_MODE_FLAG, PICKUP_MODE_FLAG, PICKUP_MODE_FLAG]
	)
	get_tree().quit(BAD_ARGUMENT_EXIT_CODE)
