class_name RunTile
extends Control
## 「打進羅馬」的小圖（新介面 Kit 的畫法），大小跟著 Control，畫在正中間：
##   牌的小圖：稀有度顏色的小色塊，上面是烘好的牌面圖（assets/run/perks/<牌 id>_s.png）。
##   站的圓牌：一顆有厚度的圓，裡面是真的頭像（新兵是頭盔、頭目是本人）；有規則的站、休息、商人、怪事是色塊畫的圖示（RunIcons）。
##             硬仗左上多一顆交叉劍的小紅牌；打倒過的頭目右上多一個金色的勾。
##   一疊牌：贏了可以選牌的記號。
##   圖示：RunIcons 裡的任何一個（愛心、星星徽章、規則…），放在一行字的前面用。
## 牌面圖讀不到會報錯，不會安靜地空白。

enum Show { PERK, STATION, CARDS, ICON }
## 圓牌右下角的記號：沒有、走過了（勾）、倒在這裡（叉）、還不知道裡面是什麼（問號）。
enum Mark { NONE, DONE, FELL, HIDDEN }

const Icons := preload("res://scripts/ui/run/run_icons.gd")

const PERK_DIR := "res://assets/run/perks/"
## 牌的小圖多大（樣張 132×100，含底下的厚度）、圓角、描邊、厚度。
const CHIP_SIZE := Vector2(81.0, 66.0)
const CHIP_RADIUS := 12.0
const CHIP_BORDER := 4.3
const CHIP_DEPTH := 4.3
## 「手上的牌」那一列用的大一級（路線圖、選牌頁）；牌跟牌、牌跟名字隔多遠；字多大。
## 放不下時牌會縮小：最小多寬；縮到比 HAND_CHIP_NAMED_MIN 還窄，強化的名字就不寫了。
## 縮到最小還放不下，後面的牌收成一塊「+N」（MORE_FONT_SHARE：那塊的字是牌高的幾成）。
const HAND_CHIP_SIZE := Vector2(104.0, 82.0)
const HAND_CHIP_NAMED_MIN := 72.0
const HAND_CHIP_MIN := 56.0
const HAND_GAP := 12
const HAND_NAME_GAP := 8
const HAND_FONT_SIZE := 23
const MORE_FONT_SHARE := 0.42
## 圓牌：厚度、面下緣那條各是邊長的幾分之幾；選到時外面的亮邊、亮邊外的深色邊多粗。
const BALL_DEPTH := 0.066
const BALL_LIP := 0.09
const RING := 6.5
const RING_EDGE := 4.5
## 圓牌角落的小牌（硬仗的劍、打倒過的勾）：半徑是邊長的幾分之幾、最小多大、圓心離圓牌中心多遠（半徑的幾倍）。
const BADGE_SHARE := 0.19
const BADGE_MIN := 15.0
const BADGE_AT := 0.74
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
## 知道是要打的、還不知道是哪一場（路線圖上還沒走到、每趟抽的站）：畫交叉的劍，右下一個問號。
var veiled := false:
	set(value):
		veiled = value
		queue_redraw()
## 這個頭目以前打倒過：右上多一個金色的勾。
var beaten := false:
	set(value):
		beaten = value
		queue_redraw()
## 不畫角落的小牌（硬仗的劍、打倒過的勾）：圓牌很小的時候用（路線圖上面那條進度），小牌會比圓牌還搶眼。
var no_badges := false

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
static func perk_chip(of: StringName, chip_size := CHIP_SIZE) -> RunTile:
	var made := create(Show.PERK, of, chip_size)
	made.size_flags_vertical = SIZE_SHRINK_CENTER
	return made


## 一個色塊圖示（RunIcons 的名字），正方形。
static func drawn(of: StringName, side: float) -> RunTile:
	var made := create(Show.ICON, of, Vector2.ONE * side)
	made.size_flags_horizontal = SIZE_SHRINK_CENTER
	made.size_flags_vertical = SIZE_SHRINK_CENTER
	return made


## 「手上的牌」那一列（路線圖、選牌、商人、結算共用）：前面一行小字（title 給空的就不寫），後面是牌，最後是這一趟帶的強化（boon：一個 id 或一串，沒帶給空的）。
## 放得下就每張牌後面寫名字；放不下就只剩牌；再放不下，牌一起縮小（縮到 HAND_CHIP_NAMED_MIN 以下就先把強化的名字拿掉），最小縮到 HAND_CHIP_MIN；
## 這樣還放不下就只放前幾張，後面接一塊「+N」（N 是沒放出來的張數；強化一定都放），牌不會互相蓋住。一張牌都沒有就寫 empty_text。on_light 是放在米白面板上（深色字、不描邊）。
static func hand(perks: Array[StringName], width: float, empty_text: String, boon: Variant = &"", on_light := false, title := "手上的牌") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", HAND_GAP)
	var ink := KitColors.OUTLINE if on_light else KitColors.WHITE
	var sub := KitColors.CARD_TEXT if on_light else KitColors.SUB_TEXT
	var outline := 0 if on_light else -1
	var boons := Boons.as_list(boon)
	var has_boon := not boons.is_empty()
	if perks.is_empty():
		row.add_child(Kit.label(empty_text, HAND_FONT_SIZE, sub, outline))
		for boon_id in boons:
			row.add_child(RunBoon.chip(boon_id, HAND_FONT_SIZE, on_light, HAND_CHIP_SIZE))
		return row
	var font: Font = preload("res://default_font.tres")
	var measure := func(words: String) -> float: return font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1.0, HAND_FONT_SIZE).x + 4.0
	var room := width
	if not title.is_empty():
		row.add_child(Kit.label(title, HAND_FONT_SIZE, sub, outline))
		room -= measure.call(title) + HAND_GAP
	var count := perks.size()
	# 強化也占一格；它的名字另外算。
	var slots := count + boons.size()
	var boon_name := 0.0
	for boon_id in boons:
		boon_name += measure.call(Boons.display_name(boon_id)) + RunBoon.CHIP_NAME_GAP
	var with_names := HAND_CHIP_SIZE.x * slots + HAND_GAP * (slots - 1) + HAND_NAME_GAP * count + boon_name
	for perk_id in perks:
		with_names += measure.call(RunData.perk(perk_id)["name"])
	if with_names <= room:
		for perk_id in perks:
			var named := HBoxContainer.new()
			named.mouse_filter = MOUSE_FILTER_IGNORE
			named.add_theme_constant_override(&"separation", HAND_NAME_GAP)
			named.add_child(perk_chip(perk_id, HAND_CHIP_SIZE))
			named.add_child(Kit.label(RunData.perk(perk_id)["name"], HAND_FONT_SIZE, ink, outline))
			row.add_child(named)
		for boon_id in boons:
			row.add_child(RunBoon.chip(boon_id, HAND_FONT_SIZE, on_light, HAND_CHIP_SIZE))
		return row
	# 只剩牌：每一格一樣大，照寬度算多大。
	var gaps := float(HAND_GAP * (slots - 1))
	var boon_named := has_boon
	var wide := (room - gaps - boon_name) / slots
	if has_boon and wide < HAND_CHIP_NAMED_MIN:
		boon_named = false
		wide = (room - gaps) / slots
	var shown := count
	if wide < HAND_CHIP_MIN:
		# 最小的牌放得下幾格：強化全放、留一格給「+N」，剩下的給前幾張牌。
		var fit := floori((room + HAND_GAP) / (HAND_CHIP_MIN + HAND_GAP))
		shown = clampi(fit - boons.size() - 1, 0, count - 1)
		slots = shown + boons.size() + 1
		wide = maxf((room - HAND_GAP * (slots - 1)) / slots, HAND_CHIP_MIN)
	wide = floorf(minf(wide, HAND_CHIP_SIZE.x))
	var chip_size := Vector2(wide, floorf(wide * HAND_CHIP_SIZE.y / HAND_CHIP_SIZE.x))
	var chips := HBoxContainer.new()
	chips.mouse_filter = MOUSE_FILTER_IGNORE
	chips.add_theme_constant_override(&"separation", HAND_GAP)
	for perk_id in perks.slice(0, shown):
		chips.add_child(perk_chip(perk_id, chip_size))
	if shown < count:
		chips.add_child(more_chip(count - shown, chip_size))
	for boon_id in boons:
		chips.add_child(RunBoon.chip(boon_id, HAND_FONT_SIZE, on_light, chip_size, boon_named))
	row.add_child(chips)
	return row


## 「+N」：還有 N 張牌沒放出來。跟牌的小圖一樣大的深色小牌，名字是 HandMore。
static func more_chip(hidden: int, chip_size: Vector2, radius := CHIP_RADIUS, border := CHIP_BORDER, depth := CHIP_DEPTH) -> PanelContainer:
	var made := PanelContainer.new()
	made.name = "HandMore"
	made.mouse_filter = MOUSE_FILTER_IGNORE
	made.custom_minimum_size = chip_size
	made.size_flags_vertical = SIZE_SHRINK_CENTER
	made.add_theme_stylebox_override(&"panel", Kit.box(KitColors.Tone.DARK, radius, depth, 0.0, border, Vector2.ZERO))
	made.add_child(Kit.label("+%d" % hidden, roundi(chip_size.y * MORE_FONT_SHARE)))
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


## 看資料決定站畫哪一種：休息 rest、商人 shop、怪事 event、頭目 boss；要打的站有規則就畫那個規則（RunIcons 的名字），
## 沒有自己圖示的硬仗是 hard（畫帶頭的人），其他是一般 fight。
static func station_look(entry: Dictionary) -> StringName:
	match entry["kind"]:
		RunData.StationKind.REST:
			return &"rest"
		RunData.StationKind.BOSS:
			return &"boss"
		RunData.StationKind.SHOP:
			return &"shop"
		RunData.StationKind.EVENT:
			return &"event"
	var hazards: Array = entry["hazards"]
	if &"spikes" in hazards and &"pit" in hazards:
		return &"spikepit"
	for hazard: StringName in [&"pen", &"bounty", &"siege", &"brazier", &"log", &"ring"]:
		if hazard in hazards:
			return hazard
	if entry["rare"]:
		return &"hard"
	for hazard: StringName in [&"pit", &"spikes"]:
		if hazard in hazards:
			return hazard
	return &"fight"


## 這一站的規則各畫哪個圖示（RunIcons 的名字），沒有圖示的不列。
static func hazard_icons(entry: Dictionary) -> Array[StringName]:
	var icons: Array[StringName] = []
	for hazard: StringName in entry.get("hazards", []):
		if Icons.has(hazard):
			icons.append(hazard)
	return icons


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
		Show.ICON:
			Icons.paint(self, id, size * 0.5, minf(size.x, size.y) * 0.5)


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
	if veiled:
		Icons.paint(self, &"swords", face, room * 0.92)
	elif not unknown:
		var entry := RunData.station(id)
		if entry.is_empty():
			push_error("[RunTile] 沒有這一站：%s" % id)
			return
		if not _picture_ready:
			_picture_ready = true
			_picture = foe_texture(entry["kinds"][0]) if RunData.is_fight(entry) else null
		var look := station_look(entry)
		if look == &"boss":
			_draw_boss(center, radius, side)
		elif Icons.has(look):
			Icons.paint(self, look, face, room)
		else:
			_draw_foe(face, room)
		if entry.get("hard", false) and not no_badges:
			_draw_badge(center + Vector2(-radius, -radius) * BADGE_AT, side, KitColors.Tone.RED, &"swords")
	if beaten and not no_badges:
		_draw_badge(center + Vector2(radius, -radius) * BADGE_AT, side, KitColors.Tone.YELLOW, &"")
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


## 角落的小牌：一顆小圓，上面一個圖示（RunIcons 的名字）；圖示給空的就畫深色的勾。
func _draw_badge(at: Vector2, side: float, badge: KitColors.Tone, of: StringName) -> void:
	var r := maxf(side * BADGE_SHARE, BADGE_MIN)
	var middle := Kit.draw_ball(self, at, r, badge, 0.0, 3.0, 3.0, 3.2)
	if of != &"":
		Icons.paint(self, of, middle, r * 0.7)
		return
	var u := r * 0.36
	draw_polyline(PackedVector2Array([middle + Vector2(-1.2, 0.0) * u, middle + Vector2(-0.3, 0.9) * u, middle + Vector2(1.3, -0.9) * u]), KitColors.OUTLINE, maxf(r * 0.26, 3.5), true)


## 右下角的小圓：綠底白勾、紅底白叉、深色底白問號。
func _draw_mark(at: Vector2, side: float) -> void:
	if mark == Mark.NONE:
		return
	var r := maxf(side * 0.17, 14.0)
	var badge := KitColors.Tone.GREEN if mark == Mark.DONE else KitColors.Tone.RED
	if mark == Mark.HIDDEN:
		badge = KitColors.Tone.NAVY
	var middle := Kit.draw_ball(self, at, r, badge, 0.0, 3.0, 3.0, 3.2)
	if mark == Mark.HIDDEN:
		Kit.draw_text(self, get_theme_default_font(), middle, "?", roundi(r * 1.3), KitColors.WHITE, 0)
		return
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
