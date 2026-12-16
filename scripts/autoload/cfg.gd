extends Node
## 設定入口（autoload 名稱：Cfg）。
## 數值本身在 resources/game_config.tres，這裡只負責載入一次給大家用。

const CONFIG_PATH := "res://resources/game_config.tres"

var data: GameConfig


func _enter_tree() -> void:
	data = load(CONFIG_PATH) as GameConfig
	assert(data != null, "讀不到設定檔 %s" % CONFIG_PATH)
