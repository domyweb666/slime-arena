class_name Kit
extends RefCounted
## 新介面（B 粗描邊卡通）的共用元件，每個畫面都從這裡拿，不要自己另外畫一套。
## 全部用程式畫，沒有貼圖。顏色在 KitColors，尺寸照 .uiux/介面重做-2026-12-27/src/ 的 CSS 換算（樣張 1170 高 → 畫布 720 高）。
##
## 怎麼用（T 是 KitColors.Tone）：
##   文字牌   var plate := Kit.plate("安全區開始縮小")            # 深色小牌白字；Kit.plate(字, T.RED, 28) 換色換字級
##   數字牌   var left := Kit.count_plate(T.RED)；left.set_parts("還剩", "4", "人")
##   大按鈕   var go := Kit.button("拿走", T.GREEN)；go.pressed.connect(...)；go.disabled = true 就變灰
##   小圓鈕   var back := Kit.round_button("←", T.WHITE)；角落的小方鈕用 Kit.small_button("", T.WHITE)
##   血條     var hp := Kit.bar()；hp.ratio = 0.5；hp.fill = KitColors.OWN_BAR
##   滑桿     var volume := Kit.slider(380.0, 0.8)；volume.value_changed.connect(...)；放開手指發 released
##   標題緞帶 var title := Kit.ribbon("選一張牌")
##   牌框     var card := Kit.card(稀有度 0～2, "撞牆爆炸", "說明", "稀有", "撞牆")；圖放進 card.art；card.selected = true
##   頁面底色 add_child(Kit.backdrop())                             # 蓋在場地上用 Kit.backdrop(false)
##   面板     panel.add_theme_stylebox_override(&"panel", Kit.box(T.CREAM))
##   場地上的字 var label := Kit.label("第 1 站", 23)               # 白字加深色描邊
##   輸入框   Kit.style_field(line_edit)                            # 白色色塊、深色字
## 自己在 _draw 裡畫：Kit.draw_ball()（圓鈕）、Kit.draw_text()（描邊字）、Kit.draw_bar()（血條）。
## 色塊（KitBox）的厚度畫在方框裡面最下面那一截，排版時不用另外留位置。

const Tone := KitColors.Tone

## 樣張的像素換成畫布單位（樣張 2532×1170，畫布高固定 720）。
const PX := 720.0 / 1170.0
## 描邊、圓角、厚度、面下緣那條：一般的牌子與按鈕。
const BORDER := 4.3
const RADIUS := 16.0
const DEPTH := 5.5
const LIP := 7.4
## 大按鈕、標題、牌：粗一級。
const BIG_BORDER := 5.0
const BIG_RADIUS := 21.0
const BIG_DEPTH := 8.0
const BIG_LIP := 11.0
## 字的描邊：引擎的 outline_size 大約是看得到的寬度的幾倍。
const OUTLINE_SCALE := 2.8
## 圓鈕左上的亮點：中心在圓心的哪裡、長短半徑（都是半徑的幾倍）、斜幾度。
const SHINE_AT := Vector2(-0.18, -0.52)
const SHINE_SIZE := Vector2(0.40, 0.17)
const SHINE_TILT := -21.0
const BALL_STEPS := 48
## 血條：描邊、圓角、底下的厚度、上緣亮邊多高。
const BAR_BORDER := 3.5
const BAR_RADIUS := 6.0
const BAR_DEPTH := 3.0
const BAR_SHINE := 3.5

static var _flat: StyleBoxFlat
static var _spaced: Dictionary[int, FontVariation] = {}


static func px(sample: float) -> float:
	return sample * PX


# ---------- 色塊 ----------

## 有厚度的色塊。pad 是字離描邊多遠（左右、上下）。
static func box(
	tone: Tone, radius := RADIUS, depth := DEPTH, lip := LIP, border := BORDER, pad := Vector2(14.0, 4.0),
) -> KitBox:
	var made := KitBox.new()
	made.fill = KitColors.face(tone)
	made.shade = KitColors.shade(tone)
	made.radius = radius
	made.border = border
	made.depth = depth
	made.lip = lip
	fit_margins(made, pad)
	return made


## 沒有厚度的小色塊（牌上的標籤、槽）：底色、圓角、描邊。
static func flat_box(fill: Color, radius := 10.0, border := 3.7, pad := Vector2(11.0, 1.0)) -> KitBox:
	var made := KitBox.new()
	made.fill = fill
	made.radius = radius
	made.border = border
	made.depth = 0.0
	made.lip = 0.0
	fit_margins(made, pad)
	return made


## 照色塊現在的描邊、厚度、壓下去多少，把字的四邊內距設好（改過 sink、depth 之後再叫一次）。
static func fit_margins(target: KitBox, pad: Vector2) -> void:
	target.content_margin_left = target.border + pad.x
	target.content_margin_right = target.border + pad.x
	target.content_margin_top = target.border + pad.y + target.sink
	target.content_margin_bottom = target.border + pad.y + target.lip + target.depth - target.sink


# ---------- 字 ----------

## 這個字級的描邊要多粗（引擎的 outline_size）。樣張：23 級的字描 2.8、50 級的描 3.7。
static func outline_for(font_size: int) -> int:
	return roundi(clampf(2.0 + font_size * 0.035, 2.6, 3.8) * OUTLINE_SCALE)


## 把 Label、Button 的字設成這個字級與顏色。outline 給 0 不描邊，給負的照字級算。
static func style_text(control: Control, font_size: int, color := KitColors.WHITE, outline := -1) -> void:
	control.add_theme_font_size_override(&"font_size", font_size)
	control.add_theme_color_override(&"font_color", color)
	control.add_theme_color_override(&"font_outline_color", KitColors.OUTLINE)
	control.add_theme_constant_override(&"outline_size", outline_for(font_size) if outline < 0 else outline)


## 把輸入框（LineEdit）設成新介面的樣子：白色的色塊、深色粗描邊、深色字。
static func style_field(edit: LineEdit, font_size := 28) -> void:
	for state: StringName in [&"normal", &"focus", &"read_only"]:
		edit.add_theme_stylebox_override(state, box(Tone.WHITE, RADIUS, DEPTH, 0.0, BORDER, Vector2(12.0, 0.0)))
	edit.add_theme_font_size_override(&"font_size", font_size)
	edit.add_theme_color_override(&"font_color", KitColors.OUTLINE)
	edit.add_theme_color_override(&"caret_color", KitColors.OUTLINE)
	edit.add_theme_color_override(&"font_selected_color", KitColors.OUTLINE)
	edit.add_theme_color_override(&"selection_color", KitColors.FIELD_SELECTION)


## 直接壓在場地或深色底上的字：白字加深色描邊。
static func label(text: String, font_size: int, color := KitColors.WHITE, outline := -1) -> Label:
	var made := Label.new()
	made.text = text
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	made.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	style_text(made, font_size, color, outline)
	return made


## 字跟字中間多空 extra 的字型（標題、大按鈕）。
static func spaced_font(extra: int) -> Font:
	if not _spaced.has(extra):
		var font := FontVariation.new()
		font.base_font = preload("res://default_font.tres")
		font.spacing_glyph = extra
		_spaced[extra] = font
	return _spaced[extra]


# ---------- 元件 ----------

## 文字牌：一塊色塊加一行字。淺色的牌是深色字，其他是白字加描邊。
static func plate(text: String, tone := Tone.DARK, font_size := 22) -> Label:
	var made := label(text, font_size, KitColors.ink(tone), 0 if KitColors.is_light(tone) else -1)
	made.add_theme_stylebox_override(&"normal", box(tone, 12.0, 4.0, 4.0, 3.7, Vector2(14.0, 1.0)))
	return made


## 數字牌：前後小字、中間一個大數字（「還剩 4 人」）。
static func count_plate(tone := Tone.RED) -> KitCount:
	var made := KitCount.new()
	made.tone = tone
	return made


## 大按鈕。button_size 含最下面那截厚度。
static func button(text: String, tone := Tone.GREEN, button_size := Vector2(260.0, 92.0), font_size := 40) -> KitButton:
	return KitButton.make(text, tone, button_size, font_size)


## 小方鈕（暫停、設定那種角落的鈕）：跟大按鈕同一種，描邊與厚度細一級。字留空、接 draw 訊號自己畫圖示。
static func small_button(text: String, tone := Tone.WHITE, button_size := Vector2(81.0, 82.0), font_size := 24) -> KitButton:
	return KitButton.make(text, tone, button_size, font_size, true)


## 小圓鈕：圓的面上一個字或符號。radius 是面的半徑。
static func round_button(text: String, tone := Tone.WHITE, radius := 34.0, font_size := 30) -> KitRoundButton:
	return KitRoundButton.make(text, tone, radius, font_size)


## 滑桿（設定頁的音量）：一條槽加一顆圓鈕，value 是 0～1。width 是整條多寬。
static func slider(width := 380.0, start := 0.0) -> KitSlider:
	return KitSlider.make(width, start)


## 血條。bar_size 含描邊與底下的厚度。
static func bar(bar_size := Vector2(96.0, 20.0), fill := KitColors.FOE_BAR) -> KitBar:
	var made := KitBar.new()
	made.custom_minimum_size = bar_size
	made.fill = fill
	return made


## 標題緞帶：一塊斜一點的大色塊加大字。
static func ribbon(text: String, tone := Tone.RED, font_size := 49) -> KitRibbon:
	return KitRibbon.make(text, tone, font_size)


## 牌框。rarity 是 0 普通、1 稀有、2 傳說；兩個標籤的字由外面給。
static func card(rarity: int, title: String, line: String, rarity_text: String, school_text: String) -> KitCard:
	return KitCard.make(rarity, title, line, rarity_text, school_text)


## 頁面底色：鋪滿整個畫面的深紫，中間亮、四角暗。solid 給 false 是半透明的，蓋在場地上用。
static func backdrop(solid := true) -> KitBackdrop:
	var made := KitBackdrop.new()
	made.solid = solid
	return made


# ---------- 自己在 _draw 裡畫 ----------

## 圓鈕：圓的面、深色描邊、面下緣一彎深色、底下一截厚度、左上一個亮點。
## center、radius 是沒壓下去時含描邊的那個圓；sink 是壓下去多少；回傳現在面的圓心（字要畫在這裡）。
static func draw_ball(
	canvas: CanvasItem, center: Vector2, radius: float, tone: Tone, sink := 0.0, depth := 7.4, lip := 11.0, border := BORDER,
) -> Vector2:
	var top := center + Vector2(0.0, sink)
	var edge := KitColors.OUTLINE
	canvas.draw_circle(center + Vector2(0.0, depth), radius, edge, true, -1.0, true)
	canvas.draw_rect(Rect2(center.x - radius, top.y, radius * 2.0, center.y + depth - top.y), edge)
	canvas.draw_circle(top, radius, edge, true, -1.0, true)
	var inner := radius - border
	canvas.draw_circle(top, inner, KitColors.shade(tone), true, -1.0, true)
	# 面：往上錯開 lip 的同一個圓，跟原本的圓重疊的那一塊。
	var face_center := top - Vector2(0.0, lip)
	var from := asin(clampf(lip * 0.5 / inner, 0.0, 1.0))
	var points := PackedVector2Array()
	for i in BALL_STEPS + 1:
		points.append(face_center + Vector2.from_angle(lerpf(from, PI - from, float(i) / BALL_STEPS)) * inner)
	# 兩段弧頭尾是同一點，第二段不重複放（重複的點引擎切不出三角形）。
	for i in range(1, BALL_STEPS):
		points.append(top + Vector2.from_angle(lerpf(PI + from, TAU - from, float(i) / BALL_STEPS)) * inner)
	canvas.draw_colored_polygon(points, KitColors.face(tone))
	canvas.draw_set_transform(top + SHINE_AT * inner, deg_to_rad(SHINE_TILT), SHINE_SIZE * inner)
	canvas.draw_circle(Vector2.ZERO, 1.0, KitColors.BALL_SHINE, true, -1.0, true)
	canvas.draw_set_transform(Vector2.ZERO)
	return top - Vector2(0.0, lip * 0.5)


## 以 center 為中心寫一行字。outline 給 0 不描邊，給負的照字級算。
static func draw_text(
	canvas: CanvasItem, font: Font, center: Vector2, text: String, font_size: int, color := KitColors.WHITE, outline := -1,
) -> void:
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
	var origin := center + Vector2(-text_size.x * 0.5, font_size * 0.36)
	var width := outline_for(font_size) if outline < 0 else outline
	if width > 0:
		canvas.draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, width, Color(KitColors.OUTLINE, color.a))
	canvas.draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)


## 血條：深色的槽、描邊、底下一點厚度，ratio 那麼長的一段 fill，上緣一條亮邊。rect 含描邊與厚度。
static func draw_bar(canvas: CanvasItem, rect: Rect2, ratio: float, fill: Color, alpha := 1.0) -> void:
	fill_round(canvas, rect, Color(KitColors.OUTLINE, alpha), BAR_RADIUS)
	var inner := Rect2(rect.position, rect.size - Vector2(0.0, BAR_DEPTH)).grow(-BAR_BORDER)
	var corner := BAR_RADIUS - BAR_BORDER
	fill_round(canvas, inner, Color(KitColors.SLOT, alpha), corner)
	var width := inner.size.x * clampf(ratio, 0.0, 1.0)
	if width < 0.5:
		return
	fill_round(canvas, Rect2(inner.position, Vector2(maxf(width, corner * 2.0), inner.size.y)), Color(fill, fill.a * alpha), corner)
	var shine := Rect2(inner.position, Vector2(maxf(width, corner * 2.0), minf(BAR_SHINE, inner.size.y * 0.5)))
	fill_round(canvas, shine, Color(KitColors.BAR_SHINE, KitColors.BAR_SHINE.a * alpha), corner)


## 一塊圓角的實心色塊（沒有描邊）。
static func fill_round(canvas: CanvasItem, rect: Rect2, color: Color, corner: float) -> void:
	if _flat == null:
		_flat = StyleBoxFlat.new()
	_flat.bg_color = color
	_flat.set_corner_radius_all(roundi(corner))
	canvas.draw_style_box(_flat, rect)
