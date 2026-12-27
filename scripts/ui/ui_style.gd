class_name UiStyle
extends RefCounted
## 介面共用樣式：對戰 HUD、結算、開始、暫停、授權頁的面板、按鈕、膠囊底、圓形按鈕都從這裡拿，別的檔不要自己另寫一份。
## 2026-12-27 起介面改新風格（B 粗描邊卡通）：新畫面一律用 scripts/ui/kit 的 Kit 與 KitColors，不要再從這裡拿。
## 對戰 HUD 與暫停選單已經換過去；這裡剩下還沒換的畫面（結算、開始、聯賽、打上去、授權頁）在用。
## 石牌、鐵框、亮銅內線（圖在 assets/ui/style2/ 與 assets/league/，tools/art/style2/ 畫的）。顏色與尺寸在 LookSkin。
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
static func slab(corner := 0) -> StyleBox:
	# 風格二：戰鬥中的牌子用石板加鐵框的九宮格；小牌子（corner 有給）的邊縮細一點。
	var stone := StyleBoxTexture.new()
	stone.texture = preload("res://assets/ui/style2/slab.png")
	stone.set_texture_margin_all(22.0 if corner == 0 else 18.0)
	stone.set_expand_margin_all(4.0)
	# 字離邊多遠跟以前一樣，鐵框往外長，不擠字也不撐高牌子。
	stone.set_content_margin_all(skin().panel_border)
	return stone


## 大面板（結算、暫停、授權頁）：石板大一號，pad 是字離面板外緣多遠。
static func panel(pad_x: float, pad_y: float) -> StyleBox:
	var style := LeagueStyle.board()
	style.content_margin_left = pad_x
	style.content_margin_right = pad_x
	style.content_margin_top = pad_y
	style.content_margin_bottom = pad_y
	return style


## 長方按鈕的底。
## 主要的是紅布，其他是皮革，都包鐵框；選到的偏綠。
static func button(kind: Kind) -> StyleBox:
	var style := StyleBoxTexture.new()
	style.texture = LeagueStyle.texture("button_red" if kind == Kind.PRIMARY else "button_wood")
	style.set_texture_margin_all(14.0)
	style.set_content_margin_all(skin().button_border)
	if kind == Kind.OWN:
		style.modulate_color = Color(0.72, 1.15, 0.62)
	return style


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


## 圓形按鈕：鐵框加寶石，寶石乘上 fill。圓心 center、半徑 radius 是按鈕面。
static func draw_round_button(
	canvas: CanvasItem, center: Vector2, radius: float, fill: Color, _shade: Color, _edge: Color, alpha := 1.0,
	_depth := Vector2.ZERO,
) -> void:
	# 風格二：鐵框加寶石。外框比原本的圓多出一點點，看起來才有厚度；碰得到的範圍不變。
	var box := Rect2(center - Vector2.ONE * radius * 1.12, Vector2.ONE * radius * 2.24)
	canvas.draw_circle(center + Vector2(1.5, 3.0), radius * 1.10, Color(0.02, 0.01, 0.03, 0.45 * alpha), true, -1.0, true)
	canvas.draw_texture_rect(preload("res://assets/ui/style2/gem.png"), box, false, Color(fill.lightened(0.12), alpha))
	canvas.draw_texture_rect(preload("res://assets/ui/style2/frame.png"), box, false, Color(1.0, 1.0, 1.0, alpha))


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
