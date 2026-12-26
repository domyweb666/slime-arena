class_name RunTile
extends Control
## 畫一格圖：牌（底是沙地，邊框是稀有度的顏色）、站、派別記號、一疊牌。大小跟著 Control，圖畫在正中間。

enum Show { PERK, STATION, SCHOOL, CARDS }

## 稀有度的顏色：小圖的邊框、大牌的角落。
const RARITY_COLORS: Dictionary[RunData.Rarity, Color] = {
	RunData.Rarity.COMMON: Color("b98a52"),
	RunData.Rarity.RARE: Color("2f7fd0"),
	RunData.Rarity.LEGEND: Color("e39a12"),
}
const SKY := Color("f3dfb4")
const SAND := Color("d3a768")

var show_what := Show.PERK
var id := &""


static func create(what: Show, of: StringName, tile_size: Vector2) -> RunTile:
	var made := RunTile.new()
	made.show_what = what
	made.id = of
	made.custom_minimum_size = tile_size
	made.mouse_filter = MOUSE_FILTER_IGNORE
	return made


## 小圖加名字，直的或橫的都用同一格：牌一張。
static func named_perk(of: StringName, side: float, font_size: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP_SMALL)
	var tile := create(Show.PERK, of, Vector2.ONE * side)
	tile.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(tile)
	var words := LeagueStyle.label(RunData.perk(of)["name"], font_size, LeagueStyle.CREAM)
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(words)
	return row


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var side := minf(size.x, size.y)
	match show_what:
		Show.PERK:
			var edge := maxf(side * 0.05, 3.0)
			var frame := UiStyle.flat(RunArt.INK, 8)
			draw_style_box(frame, Rect2(Vector2.ZERO, size))
			var rarity: RunData.Rarity = RunData.perk(id)["rarity"]
			draw_style_box(UiStyle.flat(RARITY_COLORS[rarity], 7), Rect2(Vector2.ZERO, size).grow(-1.5))
			var inside := Rect2(Vector2.ZERO, size).grow(-edge - 1.5)
			draw_rect(inside, SKY)
			draw_rect(Rect2(inside.position + Vector2(0.0, inside.size.y * 0.62), Vector2(inside.size.x, inside.size.y * 0.38)), SAND)
			RunArt.new(self, center, side - edge * 2.0 - 3.0).perk(id)
		Show.STATION:
			RunArt.new(self, center, side).station(RunData.station(id))
		Show.SCHOOL:
			RunArt.new(self, center, side).school(id)
		Show.CARDS:
			RunArt.new(self, center, side).cards()
