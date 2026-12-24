class_name UiStyle
extends RefCounted
## 介面共用樣式：對戰 HUD、結算、開始、暫停、授權頁的面板、按鈕、膠囊底、圓形按鈕都從這裡拿，別的檔不要自己另寫一份。
## 深色木頭底、青銅邊、圓角、底下一條實心的「厚度」（不是模糊陰影）。數值都在 LookSkin。
##
## 用法：
##   面板、資訊牌：panel.add_theme_stylebox_override(&"panel", UiStyle.slab())
##   大面板（結算、暫停、授權）：UiStyle.panel(左右內距, 上下內距)
##   主按鈕 button(Kind.PRIMARY)＋button_text(Kind.PRIMARY)，次要 Kind.SECONDARY，選到的 Kind.OWN
##   小膠囊（淺色字）：label.add_theme_stylebox_override(&"normal", UiStyle.capsule())
##   排名板自己那列 own_row()＋row_text()；沒有邊的色塊：UiStyle.flat(顏色, 圓角)
##   自己畫的圓形按鈕（搖桿頭、跳斬鈕、道具鈕、暫停鈕）：在 _draw 裡 UiStyle.draw_round_button()
##   字：不描邊的 plain_text(label, UiStyle.text())、直接壓在場地上的 outlined_text()

## 按鈕的種類：主要、次要、選到的。
enum Kind { PRIMARY, SECONDARY, OWN }

## 描邊多粗。
const BORDER := 3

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


## 小膠囊底（兩頭全圓、沒有描邊與厚度）：深色底，上面放淺色字。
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
	label.add_theme_color_override(&"font_outline_color", halo())


## 輸入框：淺底、描邊、深色字。
static func style_line_edit(edit: LineEdit) -> void:
	var look := skin()
	for state: StringName in [&"normal", &"focus", &"read_only"]:
		var style := _box(look.field_fill, look.panel_edge, maxi(look.panel_border, BORDER), look.panel_corner, look.panel_shade, Vector2.ZERO)
		style.content_margin_left = 12.0
		style.content_margin_right = 12.0
		edit.add_theme_stylebox_override(state, style)
	edit.add_theme_color_override(&"font_color", look.field_halo)
	edit.add_theme_color_override(&"caret_color", look.field_halo)
	edit.add_theme_color_override(&"font_selected_color", look.primary_text)
	edit.add_theme_color_override(&"selection_color", look.primary)


## 圓形按鈕：底色的圓、描邊、旁邊一彎實心厚度。圓心 center、半徑 radius 是按鈕面（含描邊）；
## 厚度畫在面的下面、錯開 depth。三塊互不重疊，所以整顆半透明（alpha < 1）時不會有疊色。
static func draw_round_button(
	canvas: CanvasItem, center: Vector2, radius: float, fill: Color, shade: Color, edge: Color, alpha := 1.0,
	depth := skin().round_depth,
) -> void:
	var border := skin().round_border
	draw_round_depth(canvas, center, radius, shade, alpha, depth)
	canvas.draw_circle(center, radius - border + 0.5, Color(fill, fill.a * alpha), true, -1.0, true)
	canvas.draw_arc(center, radius - border * 0.5, 0.0, TAU, ROUND_STEPS, Color(edge, edge.a * alpha), border, true)


## 圓形按鈕旁邊那一彎厚度（按鈕面是貼圖時單獨用）。
static func draw_round_depth(
	canvas: CanvasItem, center: Vector2, radius: float, shade: Color, alpha := 1.0, depth := skin().round_depth,
) -> void:
	if depth == Vector2.ZERO:
		return
	# 整顆不透明時：下面直接墊一個錯開的圓，邊緣是平滑的。
	if alpha >= 1.0:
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
			font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, outline, Color(halo(), color.a)
		)
	canvas.draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)
