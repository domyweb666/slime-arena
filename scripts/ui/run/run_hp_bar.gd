class_name RunHpBar
extends Control
## 一條血：左邊一顆心，中間寫「剩多少／上限」。會變的那一段（before 到 value）用亮色，play() 是慢慢補上去。

const GAIN := Color("8fd14a")
const FILL := Color("c9372a")
const LOW := Color("f0672a")
const LOW_SHARE := 0.35
const PLAY_TIME := 0.9
const PLAY_DELAY := 0.35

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
	var heart := size.y * 1.25
	var bar := Rect2(heart * 0.55, size.y * 0.12, size.x - heart * 0.55, size.y * 0.76)
	draw_style_box(UiStyle.flat(RunArt.INK, 8), bar)
	var inside := bar.grow(-4.0)
	draw_style_box(UiStyle.flat(Color("4a2a20"), 5), inside)
	if _shown > before:
		_fill(inside, _shown, GAIN)
	_fill(inside, minf(_shown, before), LOW if before < max_value * LOW_SHARE else FILL)
	draw_rect(Rect2(inside.position + Vector2(2.0, 2.0), Vector2(maxf(inside.size.x * _shown / max_value - 4.0, 0.0), inside.size.y * 0.22)), Color(1.0, 1.0, 1.0, 0.22))
	draw_texture_rect(preload("res://assets/ui/icon_heart.png"), Rect2(0.0, (size.y - heart) * 0.5, heart, heart), false)
	UiStyle.draw_centered_text(
		self, get_theme_default_font(), bar.get_center() + Vector2(heart * 0.2, 0.0), "%d／%d" % [roundi(_shown), max_value], font_size, LeagueStyle.CREAM, 6
	)


func _fill(inside: Rect2, amount: float, color: Color) -> void:
	var width := inside.size.x * clampf(amount / max_value, 0.0, 1.0)
	if width >= 1.0:
		draw_style_box(UiStyle.flat(color, 5), Rect2(inside.position, Vector2(width, inside.size.y)))
