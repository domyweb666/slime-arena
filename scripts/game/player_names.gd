class_name PlayerNames
extends RefCounted
## 玩家名字：自己的名字存在 user://profile.cfg（重開遊戲還在），第一次開遊戲先隨機給一個；
## AI 每場從名字庫隨機抽，不跟自己撞名、彼此也不重複。
## 名字庫是我編的（像玩家自己取的暱稱），要加要刪直接改 POOL。

const SAVE_PATH := "user://profile.cfg"
const SECTION := "profile"
const KEY_NAME := "name"
## 名字最多幾個字（頭上的名牌放得下）。
const MAX_LENGTH := 8

const POOL: Array[String] = [
	"茶杯OuO", "布丁不加糖", "夜貓QQ", "阿肥今天不肥", "跳跳虎777", "鹹酥雞大師",
	"Mochi喵", "小確幸OwO", "台南黑輪", "珍奶去冰", "別打我啦", "睡飽再說",
	"彈彈果凍", "zZ懶懶Zz", "一刀999", "橘子汽水", "阿嬤的拖鞋", "KO你喔",
	"蘿蔔糕der", "雞排加辣", "QQ軟糖", "不要躲草叢", "阿凱Kai", "米粉湯",
	"閃現失敗", "豆花妹", "123木頭人", "夜市之王", "喵喵拳", "滷蛋OuO",
	"SlimeKing", "跳斬一號", "今天不練功", "芋圓控", "暴走蛋餅", "Yuki雪",
	"肉圓大大", "胖丁丁", "Ace_77", "鳳梨酥", "一口吃掉你", "綠茶無糖",
]


## 自己的名字。還沒存過就隨機取一個並存起來。
static func player_name() -> String:
	var file := ConfigFile.new()
	if file.load(SAVE_PATH) == OK:
		var saved := clean(str(file.get_value(SECTION, KEY_NAME, "")))
		if saved != "":
			return saved
	var picked: String = POOL.pick_random()
	save_player_name(picked)
	return picked


## 存自己的名字；整理後是空的就不存，回傳是否存了。
static func save_player_name(raw: String) -> bool:
	var cleaned := clean(raw)
	if cleaned == "":
		return false
	var file := ConfigFile.new()
	file.load(SAVE_PATH)
	file.set_value(SECTION, KEY_NAME, cleaned)
	var err := file.save(SAVE_PATH)
	if err != OK:
		push_error("[PlayerNames] 名字存檔失敗（%s）：%s" % [SAVE_PATH, error_string(err)])
		return false
	return true


## 去掉頭尾空白與換行，超過 MAX_LENGTH 個字截掉。
static func clean(raw: String) -> String:
	var text := raw.strip_edges().replace("\n", "").replace("\t", "")
	return text.substr(0, MAX_LENGTH)


## 從名字庫抽 count 個不重複、也不等於 avoid 的名字。
static func pick_ai_names(count: int, avoid: String) -> Array[String]:
	var choices: Array[String] = []
	for candidate in POOL:
		if candidate != avoid:
			choices.append(candidate)
	choices.shuffle()
	assert(count <= choices.size(), "名字庫不夠抽 %d 個" % count)
	return choices.slice(0, count)
