class_name RunTile
extends Control
## 「打進羅馬」的小圖（新介面 Kit 的畫法），大小跟著 Control，畫在正中間：
##   牌的小圖：稀有度顏色的小色塊，上面是烘好的牌面圖（assets/run/perks/<牌 id>_s.png）。
##   站的圓牌：一顆有厚度的圓，裡面是真的頭像（新兵是頭盔、頭目是瘋牛本人）；機關站與休息站是色塊畫的尖刺、深坑、營火。
##   一疊牌：贏了可以選牌的記號。
## 牌面圖讀不到會報錯，不會安靜地空白。

enum Show { PERK, STATION, CARDS }
## 圓牌右下角的記號：沒有、走過了（勾）、倒在這裡（叉）。
enum Mark { NONE, DONE, FELL }

const PERK_DIR := "res://assets/run/perks/"
## 牌的小圖多大（樣張 132×100，含底下的厚度）、圓角、描邊、厚度。
const CHIP_SIZE := Vector2(81.0, 66.0)
const CHIP_RADIUS := 12.0
const CHIP_BORDER := 4.3
const CHIP_DEPTH := 4.3
## 圓牌：厚度、面下緣那條各是邊長的幾分之幾；選到時外面的亮邊、亮邊外的深色邊多粗。
const BALL_DEPTH := 0.066
const BALL_LIP := 0.09
const RING := 6.5
const RING_EDGE := 4.5
## 色塊圖示的顏色：牆、木頭、火、火心、沙。
const WALL := Color("e4def0")
const LOG := Color("b0703a")
const FLAME := Color("ff7a1a")
const FLAME_CORE := Color("ffe24a")
const SAND := Color("e6d9b8")
## 沒有自己頭像的對手（新兵）用頭盔。
const HELMET := preload("res://assets/league/helmet_loot.png")

var show_what := Show.PERK
var id := &""
## 圓牌的顏色。
var tone := KitColors.Tone.WHITE:
	set(value):
		tone = value
		queue_redraw()
var mark := Mark.NONE:
	set(value):
		mark = value
		queue_redraw()
## 圓牌外面多一圈亮邊（路線圖上點到的那一站）。
var selected := false:
	set(value):
		selected = value
		queue_redraw()
## 還不知道是哪一站（結算頁沒走到的岔路）：只畫一顆空的圓。
var unknown := false

var _chip_box: KitBox
## 這一格要畫的圖（牌面小圖、頭像）。自己留著：畫完就放掉的話圖會被收走，畫面上只剩一塊白的。
var _picture: Texture2D
var _picture_ready := false


static func create(what: Show, of: StringName, tile_size: Vector2) -> RunTile:
	var made := RunTile.new()
	made.show_what = what
	made.id = of
	made.custom_minimum_size = tile_size
	made.mouse_filter = MOUSE_FILTER_IGNORE
	return made


## 牌的小圖。
static func perk_chip(of: StringName) -> RunTile:
	var made := create(Show.PERK, of, CHIP_SIZE)
	made.size_flags_vertical = SIZE_SHRINK_CENTER
	return made


## 牌的小圖加名字。on_light 是放在米白面板上（深色字、不描邊）。
static func named_perk(of: StringName, font_size := 23, on_light := false) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 10)
	row.add_child(perk_chip(of))
	var color := KitColors.OUTLINE if on_light else KitColors.WHITE
	row.add_child(Kit.label(RunData.perk(of)["name"], font_size, color, 0 if on_light else -1))
	return row


## 烘好的牌面圖。small 是手上的牌用的小張。讀不到就報錯、回傳 null。
static func perk_texture(of: StringName, small := false) -> Texture2D:
	var path := PERK_DIR + "%s%s.png" % [of, "_s" if small else ""]
	var texture := load(path) as Texture2D if ResourceLoader.exists(path) else null
	if texture == null:
		push_error("[RunTile] 讀不到牌面圖：%s" % path)
	return texture


## 看資料決定站畫哪一種：休息、頭目、硬仗（保證稀有）、深坑、尖刺，其他是一般。
static func station_look(entry: Dictionary) -> StringName:
	if entry["kind"] == RunData.StationKind.REST:
		return &"rest"
	if entry["kind"] == RunData.StationKind.BOSS:
		return &"boss"
	# 商人、怪事還沒有自己的圖示，先畫成一般的樣子（頭盔）。
	if not RunData.is_fight(entry):
		return &"fight"
	if entry["rare"]:
		return &"hard"
	for hazard: StringName in [&"pit", &"spikes"]:
		if hazard in entry["hazards"]:
			return hazard
	return &"fight"


## 對手的頭像：造型那邊有圓框的；頭目是整個人、沒有底；都沒有的（新兵）回傳 null，用頭盔。
static func foe_texture(kind: StringName) -> Texture2D:
	var icon := FoeLook.icon(kind)
	if icon != null:
		return icon
	return EliteBadge.texture_for(kind) if EliteData.icon(kind) != null else null


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	match show_what:
		Show.PERK:
			_draw_chip()
		Show.STATION:
			_draw_station()
		Show.CARDS:
			_draw_cards()


# ---------- 牌的小圖 ----------

func _draw_chip() -> void:
	var data := RunData.perk(id)
	if data.is_empty():
		push_error("[RunTile] 沒有這張牌：%s" % id)
		return
	if _chip_box == null:
		_chip_box = Kit.box(KitColors.Tone.GRAY, CHIP_RADIUS, CHIP_DEPTH, 0.0, CHIP_BORDER)
		_chip_box.fill = KitColors.RARITY[data["rarity"]]
	var area := Rect2(Vector2.ZERO, size)
	draw_style_box(_chip_box, area)
	if not _picture_ready:
		_picture_ready = true
		_picture = perk_texture(id, true)
	if _picture != null:
		_draw_fit(_picture, _chip_box.face_rect(area).grow(-1.0))


## 圖照比例縮進 area 的正中間。
func _draw_fit(texture: Texture2D, area: Rect2) -> void:
	var scale_by := minf(area.size.x / texture.get_width(), area.size.y / texture.get_height())
	var shown := Vector2(texture.get_size()) * scale_by
	draw_texture_rect(texture, Rect2(area.get_center() - shown * 0.5, shown), false)


# ---------- 站的圓牌 ----------

func _draw_station() -> void:
	var side := minf(size.x, size.y)
	var depth := side * BALL_DEPTH
	var lip := side * BALL_LIP
	var radius := (side - depth) * 0.5 - 1.0
	var center := Vector2(size.x * 0.5, (size.y - depth) * 0.5)
	if selected:
		for ring: Array in [[RING + RING_EDGE, KitColors.OUTLINE], [RING, KitColors.PIP]]:
			var grown: float = radius + ring[0]
			draw_circle(center, grown, ring[1], true, -1.0, true)
			draw_circle(center + Vector2(0.0, depth), grown, ring[1], true, -1.0, true)
			draw_rect(Rect2(center.x - grown, center.y, grown * 2.0, depth), ring[1])
	var face := Kit.draw_ball(self, center, radius, tone, 0.0, depth, lip)
	# 面上放得下的圓。
	var room := radius - Kit.BORDER - lip * 0.5
	if not unknown:
		var entry := RunData.station(id)
		if entry.is_empty():
			push_error("[RunTile] 沒有這一站：%s" % id)
			return
		if not _picture_ready:
			_picture_ready = true
			_picture = foe_texture(entry["kinds"][0]) if RunData.is_fight(entry) else null
		match station_look(entry):
			&"rest":
				_draw_campfire(face, room)
			&"boss":
				_draw_boss(center, radius, side)
			&"pit":
				_draw_pit(face, room)
			&"spikes":
				_draw_spikes(face, room)
			_:
				_draw_foe(face, room)
	_draw_mark(center + Vector2(radius, radius) * 0.72, side)


## 帶頭的那個對手的頭像；沒有頭像的（新兵）畫頭盔。
func _draw_foe(face: Vector2, room: float) -> void:
	if _picture == null:
		draw_texture_rect(HELMET, Rect2(face - Vector2.ONE * room * 0.8, Vector2.ONE * room * 1.6), false)
		return
	draw_texture_rect(_picture, Rect2(face - Vector2.ONE * room * 0.96, Vector2.ONE * room * 1.92), false)


## 頭目：整個人站在圓上，頭跟角超出去一點。
func _draw_boss(center: Vector2, radius: float, side: float) -> void:
	if _picture == null:
		push_error("[RunTile] 頭目沒有頭像：%s" % id)
		return
	var shown := side * 0.98
	draw_texture_rect(_picture, Rect2(center.x - shown * 0.5, center.y + radius * 0.72 - shown, shown, shown), false)


## 尖刺牆：一截牆，上面三根尖刺。
func _draw_spikes(at: Vector2, r: float) -> void:
	for x: float in [-0.46, 0.0, 0.46]:
		_shape([at + Vector2(x - 0.22, 0.2) * r, at + Vector2(x, -0.66) * r, at + Vector2(x + 0.22, 0.2) * r], KitColors.WHITE, r * 0.07)
	_shape(
		[at + Vector2(-0.74, 0.16) * r, at + Vector2(0.74, 0.16) * r, at + Vector2(0.74, 0.56) * r, at + Vector2(-0.74, 0.56) * r],
		WALL, r * 0.07,
	)


## 深坑：地上一個洞，上面一個往下的箭頭。
func _draw_pit(at: Vector2, r: float) -> void:
	_shape(Array(_ellipse(at + Vector2(0.0, 0.24) * r, Vector2(0.8, 0.44) * r)), SAND, r * 0.07)
	draw_colored_polygon(_ellipse(at + Vector2(0.0, 0.28) * r, Vector2(0.58, 0.28) * r), KitColors.OUTLINE)
	_shape([
		at + Vector2(-0.11, -0.78) * r, at + Vector2(0.11, -0.78) * r, at + Vector2(0.11, -0.4) * r, at + Vector2(0.3, -0.4) * r,
		at + Vector2(0.0, -0.02) * r, at + Vector2(-0.3, -0.4) * r, at + Vector2(-0.11, -0.4) * r,
	], KitColors.face(KitColors.Tone.RED), r * 0.07)


## 營火：兩根交叉的木頭，上面一團火。
func _draw_campfire(at: Vector2, r: float) -> void:
	for turn: float in [-0.26, 0.26]:
		var along := Vector2.from_angle(turn) * r * 0.7
		var across := along.orthogonal().normalized() * r * 0.13
		var middle := at + Vector2(0.0, 0.52) * r
		_shape([middle - along - across, middle + along - across, middle + along + across, middle - along + across], LOG, r * 0.07)
	var flame: Array[Vector2] = [
		Vector2(0.04, -0.86), Vector2(0.3, -0.4), Vector2(0.48, 0.02), Vector2(0.34, 0.36),
		Vector2(0.0, 0.48), Vector2(-0.34, 0.36), Vector2(-0.48, 0.02), Vector2(-0.24, -0.34),
	]
	_shape(flame.map(func(point: Vector2) -> Vector2: return at + point * r), FLAME, r * 0.07)
	var core := PackedVector2Array()
	for point in flame:
		core.append(at + (Vector2(0.0, 0.22) + (point - Vector2(0.0, 0.22)) * 0.5) * r)
	draw_colored_polygon(core, FLAME_CORE)


## 右下角的小圓：綠底白勾、紅底白叉。
func _draw_mark(at: Vector2, side: float) -> void:
	if mark == Mark.NONE:
		return
	var r := maxf(side * 0.17, 14.0)
	var badge := KitColors.Tone.GREEN if mark == Mark.DONE else KitColors.Tone.RED
	var middle := Kit.draw_ball(self, at, r, badge, 0.0, 3.0, 3.0, 3.2)
	var u := r * 0.36
	var strokes: Array[PackedVector2Array] = [PackedVector2Array([middle + Vector2(-1.2, 0.0) * u, middle + Vector2(-0.3, 0.9) * u, middle + Vector2(1.3, -0.9) * u])]
	if mark == Mark.FELL:
		strokes = [
			PackedVector2Array([middle + Vector2(-u, -u), middle + Vector2(u, u)]),
			PackedVector2Array([middle + Vector2(-u, u), middle + Vector2(u, -u)]),
		]
	for stroke in strokes:
		draw_polyline(stroke, KitColors.WHITE, maxf(r * 0.26, 3.5), true)


# ---------- 一疊牌 ----------

## 三張歪歪的小牌：灰、藍、黃（普通、稀有、傳說）。
func _draw_cards() -> void:
	var side := minf(size.x, size.y)
	var card := Vector2(side * 0.4, side * 0.58)
	for i in 3:
		draw_set_transform(size * 0.5 + Vector2((i - 1) * side * 0.2, side * 0.04), (i - 1) * 0.26)
		Kit.fill_round(self, Rect2(-card * 0.5, card).grow(side * 0.07), KitColors.OUTLINE, side * 0.12)
		Kit.fill_round(self, Rect2(-card * 0.5, card), KitColors.RARITY[i], side * 0.06)
	draw_set_transform(Vector2.ZERO)


# ---------- 畫圖的小工具 ----------

## 一塊有深色描邊的色塊。
func _shape(points: Array, fill: Color, outline: float) -> void:
	var packed := PackedVector2Array(points)
	# 往外長一圈當描邊：點的順序要是逆時針，不然會被當成洞、往裡縮。
	if Geometry2D.is_polygon_clockwise(packed):
		packed.reverse()
	for grown in Geometry2D.offset_polygon(packed, outline, Geometry2D.JOIN_ROUND):
		draw_colored_polygon(grown, KitColors.OUTLINE)
	draw_colored_polygon(packed, fill)


static func _ellipse(at: Vector2, radius: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 28:
		points.append(at + Vector2.from_angle(TAU * i / 28.0) * radius)
	return points
