class_name SkillButton
extends AttackButton
## 招式鈕：畫著身上那一招的圖案，點一下就放；冷卻中蓋一塊深色扇形加秒數。沒有招式就不出現。
## 只告訴別人「有沒有點」（take_tap），放不放得出來由 PlayerSkill 決定。

const POP_SCALE := 1.25
const POP_TIME := 0.25
const SHADE_ALPHA := 0.62
const LINE := 0.13

## 由 HUD 每幀寫入。
var skill_id := ""
var cooldown_ratio := 0.0
var cooldown_seconds := 0.0

var _pop: Tween


func _process(delta: float) -> void:
	super(delta)
	queue_redraw()


## 上次問過之後點過一下。按著不放只算一下。
func take_tap() -> bool:
	var wanted := _tapped
	_tapped = false
	return wanted


## 冷卻好了跳一下。
func pop() -> void:
	if _pop != null:
		_pop.kill()
	pivot_offset = size * 0.5
	scale = Vector2.ONE * POP_SCALE
	_pop = create_tween()
	_pop.tween_property(self, ^"scale", Vector2.ONE, POP_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	var look := UiStyle.skin()
	var center := size * 0.5
	var r := radius * (PRESS_SHRINK if is_pressed else 1.0)
	UiStyle.draw_round_button(self, center, r, look.skill, look.skill_shade, look.skill_edge, 1.0, look.round_depth)
	draw_set_transform(center, 0.0, Vector2.ONE * r)
	match skill_id:
		"whirl":
			_draw_whirl(look.skill_text)
		"spear":
			_draw_spear(look.skill_text)
		"shield":
			_draw_shield(look.skill_text, look.skill)
	draw_set_transform(Vector2.ZERO)
	# 扇形太細、或剛好繞滿一圈頭尾疊在一起，引擎都畫不出來會報錯：太細不畫，滿的留一條縫。
	if cooldown_ratio <= 0.005:
		return
	var points := PackedVector2Array([center])
	for i in 33:
		points.append(center + Vector2.from_angle(-PI * 0.5 + TAU * minf(cooldown_ratio, 0.995) * i / 32.0) * (r - look.round_border))
	draw_colored_polygon(points, Color(look.chip_fill, SHADE_ALPHA))
	UiStyle.draw_centered_text(self, get_theme_default_font(), center, "%.1f" % cooldown_seconds, 26, Color.WHITE, 8)


## 兩道追著轉的彎箭頭。
func _draw_whirl(ink: Color) -> void:
	for k in 2:
		var from := PI * k + 0.35
		var to := from + PI * 0.68
		draw_arc(Vector2.ZERO, 0.46, from, to, 20, ink, LINE, true)
		var at := Vector2.from_angle(to) * 0.46
		var ahead := Vector2.from_angle(to + PI * 0.5)
		var out := Vector2.from_angle(to)
		draw_colored_polygon(PackedVector2Array([at + ahead * 0.3, at + out * 0.2, at - out * 0.2]), ink)


## 朝右上的矛。
func _draw_spear(ink: Color) -> void:
	var ahead := Vector2(1.0, -1.0).normalized()
	var side := ahead.orthogonal()
	draw_line(ahead * -0.66, ahead * 0.3, ink, 0.1, true)
	draw_colored_polygon(PackedVector2Array([ahead * 0.72, ahead * 0.28 + side * 0.17, ahead * 0.2, ahead * 0.28 - side * 0.17]), ink)


func _draw_shield(ink: Color, inside: Color) -> void:
	var shape := PackedVector2Array([
		Vector2(0.0, -0.58), Vector2(0.44, -0.42), Vector2(0.42, 0.06), Vector2(0.26, 0.38), Vector2(0.0, 0.6),
		Vector2(-0.26, 0.38), Vector2(-0.42, 0.06), Vector2(-0.44, -0.42),
	])
	draw_colored_polygon(shape, ink)
	var inner := PackedVector2Array()
	for point in shape:
		inner.append(point * 0.74)
	draw_colored_polygon(inner, inside.darkened(0.25))
	draw_circle(Vector2(0.0, -0.05), 0.15, ink, true, -1.0, true)
