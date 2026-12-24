class_name UiStyle
extends RefCounted
## 介面共用樣式（2026-12-22 美術升級 B 版「陶土庭院補完」）：整套介面看起來像同一塊石板切出來的。
## 米色石板底、深色 3px 描邊、圓角、底下一條實心的深色「厚度」（不是模糊陰影）、深色字。
## 對戰 HUD、結算、開始、暫停、授權頁的面板、按鈕、膠囊底、圓形按鈕都從這裡拿，別的檔不要自己另寫一份。
## 兩種畫風（平塗、卡通）用同一套。顏色只用 AAP-64 色盤：FlatPalette 有的直接用，沒有的寫在這裡。
##
## 用法：
##   面板、資訊牌：panel.add_theme_stylebox_override(&"panel", UiStyle.slab())
##   大面板（結算、暫停、授權）：UiStyle.panel(左右內距, 上下內距)
##   按鈕：UiStyle.slab(UiStyle.PRIMARY, UiStyle.PRIMARY_SHADE)（主要）／UiStyle.slab()（次要）
##   深色小膠囊（淺色字）：label.add_theme_stylebox_override(&"normal", UiStyle.capsule())
##   沒有邊的色塊（排名板自己那列）：UiStyle.flat(UiStyle.OWN, 8)
##   自己畫的圓形按鈕（搖桿頭、跳斬鈕、道具鈕、暫停鈕）：在 _draw 裡 UiStyle.draw_round_button(self, 圓心, 半徑, 底色, 厚度色, 透明度)
##   字：UiStyle.plain_text(label, UiStyle.text())（不描邊的深色字）
##
## 2026-12-24 改成羅馬競技場：介面一律用 LookSkin.rome()，下面說的整體風格只剩場地與特效在用。
## 2026-12-24 整體風格能切換（水燈夜、木版畫、果凍玩具、原本），數值都在 LookSkin：
##   顏色一律用小寫的函式拿，會照現在的風格回傳；下面大寫的常數是「原本」那一套，只留給「原本」用，新程式不要直接拿。
##   面板上的字 text()、次要的字 text_sub()、強調色 accent()、警告字 danger()、
##   膠囊的字 chip_text()、膠囊上的警告字 chip_danger()、膠囊上的強調字 chip_accent()、
##   主按鈕 button(Kind.PRIMARY)＋button_text(Kind.PRIMARY)，次要 Kind.SECONDARY，選到的 Kind.OWN、
##   排名板自己那列 own_row()＋row_text()、選單壓暗 dim()、壓在場地上的字 outlined_text()。
##   字型不用管：換風格時專案的預設字型整份換掉。要自己量字寬就用 get_theme_default_font()。

## 按鈕的種類：主要、次要、選到的。
enum Kind { PRIMARY, SECONDARY, OWN }

## 描邊、深色字、深色膠囊底。
const INK := FlatPalette.INK
## 石板本色（牆石色）、石板的厚度色（AAP-64 a08662，牆石的暗面）、搖桿頭的石色（牆石中間那一階）。
const SLAB := FlatPalette.WALL
const SLAB_SHADE := Color("a08662")
const KNOB := FlatPalette.WALL_MID
## 石板上的字是深色；深色底上的字是奶油白。
const TEXT := INK
const TEXT_LIGHT := FlatPalette.CREAM
## 「自己的」「選到的」：排名板自己那列、選到的難度（AAP-64 59c135）；厚度色 AAP-64 14a02e。
const OWN := Color("59c135")
const OWN_SHADE := Color("14a02e")
## 主要按鈕、跳斬鈕：琥珀；厚度色 AAP-64 fa6a0a（琥珀的暗面）。
const PRIMARY := FlatPalette.AMBER
const PRIMARY_SHADE := Color("fa6a0a")
## 道具鈕：紫；厚度色 AAP-64 403353（紫的暗面）。
const ITEM := FlatPalette.PURPLE
const ITEM_SHADE := Color("403353")
## 警告的字：石板上用深紅，深色膠囊上用小紅（AAP-64 e86a73）。
const DANGER := FlatPalette.CRIMSON
const DANGER_LIGHT := Color("e86a73")
## 石板上的網址（AAP-64 285cc4）。
const LINK := Color("285cc4")
## 選單後面把畫面壓暗的那一層。
const DIM := Color(INK, 0.6)
## 搖桿底盤：半透明深色底、淺色邊。
const STICK_BASE_FILL := Color(INK, 0.28)
const STICK_BASE_EDGE := Color(TEXT_LIGHT, 0.7)
const STICK_BASE_EDGE_WIDTH := 4.0

## 描邊多粗、厚度多高、圓角多大（一般的牌子與按鈕）。
const BORDER := 3
const DEPTH := 5
const CORNER := 14
## 大面板（結算、暫停、授權）：描邊、厚度、圓角都大一號。
const PANEL_BORDER := 4
const PANEL_DEPTH := 8
const PANEL_CORNER := 22
## 圓形按鈕的厚度。
const ROUND_DEPTH := 6.0
## 圓形按鈕面上靠邊那一彎：LookSkin.round_inset 是照半徑多少的按鈕寫的、亮的那種往白色調幾成。
const INSET_RADIUS := 71.0
const INSET_LIGHT := 0.35
## 按鈕外面的光往外散多遠（按鈕半徑多少時）、光的貼圖多大。
const GLOW_REACH := 34.0
const GLOW_TEXTURE_SIZE := 256

static var _glow: GradientTexture2D
## 圓形用幾段線畫。
const ROUND_STEPS := 48


static func skin() -> LookSkin:
	return LookSkin.rome()


## 面板與牌子上的字、次要的字、強調的字（標題、贏了）、警告的字、網址。
static func text() -> Color:
	return skin().text


static func text_sub() -> Color:
	return skin().text_sub


static func accent() -> Color:
	return skin().accent


static func danger() -> Color:
	return skin().danger


static func link() -> Color:
	return skin().link


## 小膠囊上的字、警告字、強調字。
static func chip_text() -> Color:
	return skin().chip_text


static func chip_danger() -> Color:
	return skin().chip_danger


static func chip_accent() -> Color:
	return skin().chip_accent


## 直接壓在場地上的字的描邊色。
static func halo() -> Color:
	return skin().field_halo


## 選單後面壓暗的那一層。
static func dim() -> Color:
	return skin().dim


## 牌子（排名板、時間、右上兩顆、技能書的底）。
## corner 給正數就換圓角（小塊的底用），最多到這個風格原本的圓角。
static func slab(corner := 0) -> StyleBoxFlat:
	var look := skin()
	var rounded := mini(corner, look.panel_corner) if corner > 0 else look.panel_corner
	return _box(look.panel_fill, look.panel_edge, look.panel_border, rounded, look.panel_shade, look.panel_depth)


## 大面板（結算、暫停、授權頁）：石板大一號，pad 是字離面板外緣多遠。
static func panel(pad_x: float, pad_y: float) -> StyleBoxFlat:
	var look := skin()
	var style := _box(look.big_fill, look.panel_edge, look.big_border, look.big_corner, look.panel_shade, look.big_depth)
	style.content_margin_left = pad_x
	style.content_margin_right = pad_x
	style.content_margin_top = pad_y
	style.content_margin_bottom = pad_y
	return style


## 長方按鈕的底。
static func button(kind: Kind) -> StyleBoxFlat:
	var look := skin()
	var fill := look.secondary
	var shade := look.secondary_shade
	var edge := look.secondary_edge
	match kind:
		Kind.PRIMARY:
			fill = look.primary
			shade = look.primary_shade
			edge = look.primary_edge
		Kind.OWN:
			fill = look.own
			shade = look.own_shade
			edge = look.own_edge
	return _box(fill, edge, look.button_border, look.button_corner, shade, look.button_depth)


## 長方按鈕上的字。
static func button_text(kind: Kind) -> Color:
	match kind:
		Kind.PRIMARY:
			return skin().primary_text
		Kind.OWN:
			return skin().own_text
	return skin().secondary_text


## 排名板自己那一列的底與字。
static func own_row() -> StyleBoxFlat:
	return flat(skin().row_fill, skin().row_corner)


static func row_text() -> Color:
	return skin().row_text


## 底色、描邊、圓角、往旁邊錯開的一條實心厚度（offset 是零就沒有）。
static func _box(fill: Color, edge: Color, border: int, corner: int, shade: Color, offset: Vector2) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(border)
	style.set_corner_radius_all(corner)
	if offset != Vector2.ZERO:
		# 引擎的陰影大小 0 就不畫；給 1（只有一像素的邊）再錯開，看起來就是一條實心的厚度。
		style.shadow_color = shade
		style.shadow_size = 1
		style.shadow_offset = offset
	return style


## 小膠囊底（「原本」兩頭全圓、沒有描邊與厚度）：深色底，上面放淺色字。
static func capsule() -> StyleBoxFlat:
	# 圓角給很大，引擎會自己縮到高度的一半。
	var style := flat(skin().chip_fill, skin().chip_corner)
	var pad := skin().chip_pad
	style.content_margin_left = pad.x
	style.content_margin_right = pad.x
	style.content_margin_top = pad.y
	style.content_margin_bottom = pad.y
	return style


## 沒有邊的圓角色塊。
static func flat(fill: Color, corner: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(corner)
	return style


## 不描邊的字（石板上的深色字、膠囊上的淺色字）。
static func plain_text(label: Control, color: Color) -> void:
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_constant_override(&"outline_size", 0)


## 淺色字加深色描邊（直接壓在場地上、沒有底板的字）。
static func outlined_text(label: Control, color: Color, outline: int) -> void:
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_constant_override(&"outline_size", outline)
	label.add_theme_color_override(&"font_outline_color", ink())


## 描邊的深色：「原本」是描邊色，其他風格是壓在場地上的字的描邊色。
static func ink() -> Color:
	return INK if skin().is_classic() else skin().field_halo


## 輸入框：淺底、描邊、深色字。
static func style_line_edit(edit: LineEdit) -> void:
	var look := skin()
	# 沒有邊的風格（果凍玩具）用厚度的顏色描一圈，才看得出是輸入框。
	var edge := look.panel_edge if look.panel_border > 0 else look.panel_shade
	for state: StringName in [&"normal", &"focus", &"read_only"]:
		var style := _box(look.field_fill, edge, maxi(look.panel_border, BORDER), look.panel_corner, look.panel_shade, Vector2.ZERO)
		style.content_margin_left = 12.0
		style.content_margin_right = 12.0
		edit.add_theme_stylebox_override(state, style)
	edit.add_theme_color_override(&"font_color", look.field_halo)
	edit.add_theme_color_override(&"caret_color", look.field_halo)
	edit.add_theme_color_override(&"font_selected_color", look.primary_text)
	edit.add_theme_color_override(&"selection_color", look.primary)


## 圓形按鈕：底色的圓、描邊、旁邊一彎實心厚度。圓心 center、半徑 radius 是按鈕面（含描邊）；
## 厚度畫在面的下面、錯開 depth。三塊互不重疊，所以整顆半透明（alpha < 1）時不會有疊色。
## inset：面上靠邊再加一彎（給 skin().round_inset；往下是暗的厚度色、往上是亮的反光），零就沒有。
static func draw_round_button(
	canvas: CanvasItem, center: Vector2, radius: float, fill: Color, shade: Color, edge: Color, alpha := 1.0,
	depth := skin().round_depth, inset := Vector2.ZERO,
) -> void:
	var border := skin().round_border
	draw_round_depth(canvas, center, radius, shade, alpha, depth)
	canvas.draw_circle(center, radius - border + 0.5, Color(fill, fill.a * alpha), true, -1.0, true)
	if inset != Vector2.ZERO:
		var tint := shade if inset.y > 0.0 else fill.lerp(Color.WHITE, INSET_LIGHT)
		_draw_inset(canvas, center, radius - border + 0.5, inset * radius / INSET_RADIUS, Color(tint, tint.a * alpha))
	canvas.draw_arc(center, radius - border * 0.5, 0.0, TAU, ROUND_STEPS, Color(edge, edge.a * alpha), border, true)


## 圓的裡面靠 inset 那一邊的一彎月牙：圓扣掉往反方向挪的同一個圓。
static func _draw_inset(canvas: CanvasItem, center: Vector2, radius: float, inset: Vector2, color: Color) -> void:
	var toward := inset.angle()
	var lean := asin(clampf(inset.length() * 0.5 / radius, 0.0, 1.0))
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in ROUND_STEPS + 1:
		var side := 2.0 * float(i) / float(ROUND_STEPS) - 1.0
		outer.append(center + Vector2.from_angle(toward + side * (PI * 0.5 + lean)) * radius)
		inner.append(center - inset + Vector2.from_angle(toward - side * (PI * 0.5 - lean)) * radius)
	# 兩條弧的頭尾是同一點，只留一份。
	canvas.draw_colored_polygon(outer + inner.slice(1, -1), color)
	# 月牙的內緣補一條細線，斜的地方才不會有鋸齒。
	canvas.draw_polyline(inner, color, 1.0, true)


## 圓形按鈕外面一圈散開的光（水燈夜）：一張放射狀的漸層，按鈕面會蓋掉中間。
static func draw_round_glow(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	if _glow == null:
		var gradient := Gradient.new()
		# 從按鈕邊（半徑的 0.68）往外散到 0。
		gradient.offsets = PackedFloat32Array([0.0, 0.66, 0.74, 0.82, 0.91, 1.0])
		gradient.colors = PackedColorArray([
			Color.WHITE, Color.WHITE, Color(1.0, 1.0, 1.0, 0.62), Color(1.0, 1.0, 1.0, 0.27), Color(1.0, 1.0, 1.0, 0.07), Color(1.0, 1.0, 1.0, 0.0),
		])
		_glow = GradientTexture2D.new()
		_glow.gradient = gradient
		_glow.width = GLOW_TEXTURE_SIZE
		_glow.height = GLOW_TEXTURE_SIZE
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
	var reach := radius * (1.0 + GLOW_REACH / INSET_RADIUS)
	canvas.draw_texture_rect(_glow, Rect2(center - Vector2.ONE * reach, Vector2.ONE * reach * 2.0), false, color)


## 圓形按鈕旁邊那一彎厚度（按鈕面是貼圖時單獨用）。
static func draw_round_depth(
	canvas: CanvasItem, center: Vector2, radius: float, shade: Color, alpha := 1.0, depth := skin().round_depth,
) -> void:
	if depth == Vector2.ZERO:
		return
	# 整顆不透明的風格：下面直接墊一個錯開的圓，邊緣是平滑的。
	if not skin().is_classic() and alpha >= 1.0:
		canvas.draw_circle(center + depth, radius, shade, true, -1.0, true)
		return
	var points := PackedVector2Array()
	# 錯開的那個圓朝外的半圈，再沿著按鈕面的半圈走回來：一彎月牙。
	var from := depth.angle() - PI * 0.5
	for i in ROUND_STEPS + 1:
		var angle := from + PI * float(i) / float(ROUND_STEPS)
		points.append(center + depth + Vector2(cos(angle), sin(angle)) * radius)
	for i in ROUND_STEPS + 1:
		var angle := from + PI * (1.0 - float(i) / float(ROUND_STEPS))
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	canvas.draw_colored_polygon(points, Color(shade, shade.a * alpha))


## 在 center 置中寫一行字；outline > 0 先描一圈深色邊。
static func draw_centered_text(
	canvas: CanvasItem, font: Font, center: Vector2, text: String, font_size: int, color: Color, outline := 0,
) -> void:
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
	var origin := center + Vector2(-text_size.x * 0.5, font_size * 0.36)
	if outline > 0:
		canvas.draw_string_outline(
			font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, outline, Color(ink(), color.a)
		)
	canvas.draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)
