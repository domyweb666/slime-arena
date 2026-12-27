class_name RunHpBar
extends Control
## 一條血（新介面 Kit 的畫法）：左邊一顆用色塊畫的心（RunIcons），條子上寫「剩多少／上限」。會變的那一段（before 到 value）用亮色，play() 是慢慢補上去。

## 剛補上去的那一段、平常、快沒血時（剩不到 LOW_SHARE）。
const GAIN := KitColors.PIP
const FILL := KitColors.OWN_BAR
const LOW := KitColors.FOE_BAR
const LOW_SHARE := 0.35
const PLAY_TIME := 0.9
const PLAY_DELAY := 0.35
## 心比條子高多少倍、條子占整格多高。
const HEART_SCALE := 1.2
const BAR_SHARE := 0.82
const Icons := preload("res://scripts/ui/run/run_icons.gd")

var value := 0
var before := 0
var max_value := 1
var font_size := 24

## 現在畫到多少。
var _shown := 0.0


## before 給負的就是沒有變化。
static func create(now: int, most: int, bar_size: Vector2, number_size: int, from := -1) -> RunHpBar:
	var made := RunHpBar.new()
	made.value = now
	made.max_value = most
	made.before = now if from < 0 else from
	made.font_size = number_size
	made.custom_minimum_size = bar_size
	made.mouse_filter = MOUSE_FILTER_IGNORE
	made._shown = now
	return made


## 從 before 慢慢補到 value。
func play() -> void:
	_show_amount(before)
	create_tween().tween_method(_show_amount, float(before), float(value), PLAY_TIME).set_delay(PLAY_DELAY).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _show_amount(amount: float) -> void:
	_shown = amount
	queue_redraw()


func _draw() -> void:
	var heart := size.y * HEART_SCALE
	var height := size.y * BAR_SHARE
	var bar := Rect2(heart * 0.55, (size.y - height) * 0.5, size.x - heart * 0.55, height)
	var base := LOW if before < max_value * LOW_SHARE else FILL
	var gained := _shown > before
	Kit.draw_bar(self, bar, _shown / max_value, GAIN if gained else base)
	if gained and before > 0:
		# 原本就有的那一段蓋回平常的顏色，亮色只剩剛補的。
		var inner := Rect2(bar.position, bar.size - Vector2(0.0, Kit.BAR_DEPTH)).grow(-Kit.BAR_BORDER)
		var corner := Kit.BAR_RADIUS - Kit.BAR_BORDER
		var width := maxf(inner.size.x * before / max_value, corner * 2.0)
		Kit.fill_round(self, Rect2(inner.position, Vector2(width, inner.size.y)), base, corner)
		Kit.fill_round(self, Rect2(inner.position, Vector2(width, minf(Kit.BAR_SHINE, inner.size.y * 0.5))), KitColors.BAR_SHINE, corner)
	Icons.paint(self, &"heart", Vector2(heart * 0.5, size.y * 0.5), heart * 0.5)
	var middle := Vector2(bar.get_center().x + heart * 0.2, bar.get_center().y - Kit.BAR_DEPTH * 0.5)
	Kit.draw_text(self, get_theme_default_font(), middle, "%d／%d" % [roundi(_shown), max_value], font_size)
