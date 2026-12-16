extends Node
## 設定入口（autoload 名稱：Cfg）。
## 數值本身在 resources/game_config.tres，這裡只負責載入一次給大家用。
## 命令列可以覆寫撿取模式：godot --path . -- --pickup-mode=books|both|items
## 值不合法就報錯並結束程式，不會默默用預設值跑。

const CONFIG_PATH := "res://resources/game_config.tres"
const PICKUP_MODE_FLAG := "--pickup-mode"
const PICKUP_MODE_VALUES := {
	"books": GameConfig.PickupMode.BOOKS_ONLY,
	"both": GameConfig.PickupMode.BOTH,
	"items": GameConfig.PickupMode.ITEMS_ONLY,
}
## 命令列參數不合法時的結束代碼。
const BAD_ARGUMENT_EXIT_CODE := 2

var data: GameConfig


func _enter_tree() -> void:
	data = load(CONFIG_PATH) as GameConfig
	assert(data != null, "讀不到設定檔 %s" % CONFIG_PATH)
	_apply_pickup_mode_argument()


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


func _reject_argument(argument: String) -> void:
	push_error(
		"命令列參數不合法：%s（要寫成 %s=books、%s=both 或 %s=items）"
		% [argument, PICKUP_MODE_FLAG, PICKUP_MODE_FLAG, PICKUP_MODE_FLAG]
	)
	get_tree().quit(BAD_ARGUMENT_EXIT_CODE)
