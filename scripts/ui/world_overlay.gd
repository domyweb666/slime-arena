class_name WorldOverlay
extends Control
## 跟著 3D 角色走的 2D 資訊：頭頂血條、名字、自己名字上方的小箭頭、持有的技能書色點、「暈」、「隱身」、跳出來的傷害數字。
## 躲在草叢裡、玩家看不到的角色，這些都不畫。
## 用鏡頭把世界座標投影到畫面上再畫，字才清楚。

const BAR_SIZE := Vector2(70.0, 10.0)
const BAR_BORDER := 2.0
## 血條在頭頂上方幾公尺。
const BAR_LIFT := 0.6
## 頭頂的配件（小芽、王冠）占掉的高度（公尺，跟著「變大」一起放大），血條與名字再往上讓這麼多才不會壓到。
const ACCESSORY_ROOM := 0.7
## 名字：手機上 22 大約是 12 點字，看得清楚。
const NAME_FONT_SIZE := 22
## 站在場地最上緣時，血條往下讓到離畫面上緣至少這麼遠，上面的名字才不會被切掉。
const BAR_MIN_BOTTOM := 44.0
## 自己名字上方朝下的小箭頭（2026-12-22 多米：擠在一起時找不到自己）：奶油白加深色描邊，只有自己有。
## 尖端離名字多遠、多高、半寬、描邊多粗。
const OWN_ARROW_GAP := 4.0
const OWN_ARROW_HEIGHT := 16.0
const OWN_ARROW_HALF_WIDTH := 13.0
const OWN_ARROW_OUTLINE := 3.0
## 箭頭在名字上方占掉的高度：自己的技能書色點、「暈」、「隱身」往上讓這麼多；在場地最上緣時血條也多往下讓這麼多。
const OWN_ARROW_ROOM := OWN_ARROW_GAP + OWN_ARROW_HEIGHT + OWN_ARROW_OUTLINE + 1.0
const DAMAGE_FONT_SIZE := 40
const DAMAGE_LIFETIME := 0.8
const DAMAGE_RISE := 70.0
const PLAYER_BAR_COLOR := Color(0.35, 0.95, 0.45)
const ENEMY_BAR_COLOR := Color(1.0, 0.35, 0.3)
const DAMAGE_COLOR := Color(1.0, 0.92, 0.3)
## 技能書色點：一本書一顆，排在名字上方。
const BOOK_DOT_RADIUS := 6.0
const BOOK_DOT_SPACING := 17.0
const BOOK_DOT_LIFT := 40.0
const BOOK_DOT_BORDER := Color(0.05, 0.05, 0.08)
## 眩暈剩超過這麼久才在頭上寫「暈」（一般被打落地那一下很短，不寫）。
const STUN_TEXT_MIN_TIME := 0.3
const STUN_TEXT := "暈"
const STUN_FONT_SIZE := 24
const STUN_COLOR := Color(1.0, 0.9, 0.35)
## 玩家自己躲在草叢裡時頭上寫的字（放在「暈」的位置）。
const STEALTH_TEXT := "隱身"
const STEALTH_COLOR := Color(0.62, 1.0, 0.66)
## 搶果凍：身上幾顆（果凍小圖＋數字）放在名字與血條的左邊，王冠倒數的環放在右邊，兩樣都不壓到名字、血條、自己的箭頭。
## 離名字（或血條，看哪個寬）多遠、小圖多寬、小圖與數字隔多遠、數字多大、中心比血條底邊高多少。
const JELLY_GAP := 8.0
const JELLY_ICON_SIZE := 26.0
const JELLY_ICON_GAP := 4.0
const JELLY_FONT_SIZE := 28
const JELLY_CENTER_LIFT := 17.0
## 倒數環：半徑、環多粗、中間秒數多大。
const CROWN_RING_RADIUS := 18.0
const CROWN_RING_WIDTH := 5.0
const CROWN_FONT_SIZE := 22

var _camera: Camera3D
var _characters: Array[SlimeCharacter] = []
var _player: SlimeCharacter
var _stealth: StealthSystem
var _cfg: GameConfig
## 搶果凍玩法的規則（問誰戴王冠、剩幾秒）；原本的玩法是 null。
var jelly: JellySystem
## 每筆：{ "position": Vector3, "text": String, "color": Color, "age": float }
var _damage_texts: Array[Dictionary] = []
## 圓角血條的樣式盒：畫的當下就記進畫面，同一個改顏色重複用。
var _bar_box := StyleBoxFlat.new()


func setup(
	camera: Camera3D, characters: Array[SlimeCharacter], player: SlimeCharacter, stealth: StealthSystem
) -> void:
	_camera = camera
	_characters = characters
	_player = player
	_stealth = stealth


func _ready() -> void:
	_cfg = Cfg.data
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	GameEvents.character_hit.connect(_on_character_hit)


func _process(delta: float) -> void:
	var remaining: Array[Dictionary] = []
	for entry in _damage_texts:
		entry["age"] += delta
		if entry["age"] < DAMAGE_LIFETIME:
			remaining.append(entry)
	_damage_texts = remaining
	queue_redraw()


func _draw() -> void:
	if _camera == null:
		return
	var font := get_theme_default_font()
	# 搶果凍：戴王冠的人留到別人之後畫，倒數才不會被旁邊的名字蓋住。
	var holder := jelly.crown_holder if jelly != null else null
	for character in _characters:
		if character == holder:
			continue
		# 躲在草叢裡、玩家看不到的人：血條、名字、色點都不畫。自己的留到最後畫，擠在一起時才不會被別人的名字蓋住。
		if character != _player and character.is_alive() and _stealth.can_see(_player, character):
			_draw_health_bar(font, character)
	if holder != null and holder != _player and holder.is_alive() and _stealth.can_see(_player, holder):
		_draw_health_bar(font, holder)
	if _characters.has(_player) and _player.is_alive():
		_draw_health_bar(font, _player)
	for entry in _damage_texts:
		_draw_damage_text(font, entry)


## 血條底邊的中點在畫面上的位置（名字畫在血條上方）。
func bar_anchor(character: SlimeCharacter) -> Vector2:
	var head := character.global_position
	# 吃了「變大」身體比較高，血條跟著往上，才不會被身體蓋住。
	head.y = character.visual_height + (_cfg.body_radius * 2.0 + ACCESSORY_ROOM) * character.visual.grow_scale() + BAR_LIFT
	# 搶果凍：大隻貼著牆時身體會往場內讓開（SlimeVisual），頭上的東西跟著走。
	if _cfg.jelly_mode:
		head += character.visual.position
	# 新的整體風格身體是往後仰正對鏡頭的饅頭，頭頂的位置問外觀。
	if not Art.skin().is_classic():
		head = character.visual.name_point()
	var anchor := _camera.unproject_position(head)
	anchor.y = maxf(anchor.y, BAR_MIN_BOTTOM + (OWN_ARROW_ROOM if character.is_local_player else 0.0))
	return anchor


## 自己在畫面上占的兩塊：身體、頭上的名牌（箭頭、名字、血條，搶果凍再加左邊的顆數、戴王冠時右邊的倒數環）。
## HUD 用它看時間下面那行提示有沒有蓋到自己。
func own_rects() -> Array[Rect2]:
	var radius := _cfg.body_radius * _player.visual.grow_scale()
	var middle := _player.global_position + Vector3.UP * (_player.visual_height + radius)
	if _cfg.jelly_mode:
		middle += _player.visual.position
	if not Art.skin().is_classic():
		middle = _player.visual.middle_point()
		radius *= LookSlime.current().half_width_ratio()
	var center := _camera.unproject_position(middle)
	var pixels := center.distance_to(_camera.unproject_position(middle + _camera.global_basis.x * radius))
	var body := Rect2(center - Vector2.ONE * pixels, Vector2.ONE * pixels * 2.0)
	var anchor := bar_anchor(_player)
	var name_width := get_theme_default_font().get_string_size(_player.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, NAME_FONT_SIZE).x
	var side := maxf(name_width, BAR_SIZE.x + BAR_BORDER * 2.0) * 0.5
	var tag := Rect2(anchor.x - side, anchor.y - BAR_SIZE.y - 6.0 - NAME_FONT_SIZE - OWN_ARROW_ROOM, side * 2.0, 0.0)
	tag.end.y = anchor.y + BAR_BORDER
	if _cfg.jelly_mode:
		tag = tag.grow_side(SIDE_LEFT, JELLY_GAP + JELLY_FONT_SIZE + JELLY_ICON_GAP + JELLY_ICON_SIZE)
		if jelly != null and jelly.crown_holder == _player:
			tag = tag.grow_side(SIDE_RIGHT, JELLY_GAP + CROWN_RING_RADIUS * 2.0)
	return [body, tag]


func _draw_health_bar(font: Font, character: SlimeCharacter) -> void:
	var look := UiStyle.skin()
	var anchor := bar_anchor(character)
	var top_left := anchor - Vector2(BAR_SIZE.x * 0.5, BAR_SIZE.y)
	var border := Vector2.ONE * BAR_BORDER
	_draw_bar(Rect2(top_left - border, BAR_SIZE + border * 2.0), look.bar_back if Art.is_flat() else Color(0.05, 0.05, 0.08, 0.9), look.bar_corner + int(BAR_BORDER))
	var fill_color := PLAYER_BAR_COLOR if character.is_local_player else ENEMY_BAR_COLOR
	if Art.is_flat():
		# 平塗：自己用玩家綠本色、敵人用特效紅（AAP-64 色盤）。
		fill_color = look.bar_own if character.is_local_player else look.bar_enemy
	var fill_size := Vector2(BAR_SIZE.x * character.health.ratio(), BAR_SIZE.y)
	# 突然死亡（一擊就倒）：血條留一小段看得到，顏色閃奶油白。
	if character.health.one_hit:
		fill_size.x = maxf(fill_size.x, BAR_SIZE.x * HealthComponent.ONE_HIT_BAR_RATIO)
		fill_color = fill_color.lerp(FlatPalette.CREAM, HealthComponent.one_hit_blink())
	_draw_bar(Rect2(top_left, fill_size), fill_color, look.bar_corner)
	_draw_outlined_text(
		font, top_left + Vector2(BAR_SIZE.x * 0.5, -6.0), character.display_name,
		NAME_FONT_SIZE, look.field_text
	)
	if _cfg.jelly_mode:
		_draw_jelly(font, character, anchor)
	# 名字上方：持有的技能書一本一顆色點（看得出誰拿著致命），再上面是「暈」或「隱身」。自己的先畫箭頭，其他的往上讓。
	var top_center := top_left + Vector2(BAR_SIZE.x * 0.5, 0.0)
	if character.is_local_player:
		_draw_own_arrow(top_center - Vector2(0.0, 6.0 + NAME_FONT_SIZE + OWN_ARROW_GAP))
		top_center.y -= OWN_ARROW_ROOM
	var books := character.inventory.list()
	var stun_lift := BOOK_DOT_LIFT - BOOK_DOT_RADIUS
	if not books.is_empty():
		_draw_book_dots(top_center - Vector2(0.0, BOOK_DOT_LIFT), books)
		stun_lift = BOOK_DOT_LIFT + BOOK_DOT_RADIUS + 6.0
	if character.stun_left() > STUN_TEXT_MIN_TIME:
		_draw_outlined_text(
			font, top_center - Vector2(0.0, stun_lift), STUN_TEXT, STUN_FONT_SIZE,
			look.pop_text if Art.is_flat() else STUN_COLOR
		)
	elif character == _player and _stealth.is_concealed(character):
		_draw_outlined_text(
			font, top_center - Vector2(0.0, stun_lift), STEALTH_TEXT, STUN_FONT_SIZE,
			look.stealth_text if Art.is_flat() else STEALTH_COLOR
		)


## 血條的一塊：方的直接畫，圓角的風格用樣式盒。
func _draw_bar(rect: Rect2, color: Color, corner: int) -> void:
	if UiStyle.skin().bar_corner <= 0:
		draw_rect(rect, color)
		return
	if rect.size.x < 1.0:
		return
	_bar_box.bg_color = color
	_bar_box.set_corner_radius_all(corner)
	draw_style_box(_bar_box, rect)


## 名字與血條左邊：身上幾顆果凍；戴王冠的人右邊再畫倒數環（剩多少環就剩多長，中間是秒數）。
func _draw_jelly(font: Font, character: SlimeCharacter, anchor: Vector2) -> void:
	var name_width := font.get_string_size(character.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, NAME_FONT_SIZE).x
	var side := maxf(name_width, BAR_SIZE.x + BAR_BORDER * 2.0) * 0.5 + JELLY_GAP
	var middle := anchor.y - JELLY_CENTER_LIFT
	var text := str(character.jelly)
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, JELLY_FONT_SIZE).x
	var text_center := Vector2(anchor.x - side - text_width * 0.5, middle)
	UiStyle.draw_centered_text(self, font, text_center, text, JELLY_FONT_SIZE, UiStyle.skin().count_text, 8)
	var icon_center := Vector2(anchor.x - side - text_width - JELLY_ICON_GAP - JELLY_ICON_SIZE * 0.5, middle)
	JellyIcon.paint(self, icon_center, JELLY_ICON_SIZE, 2.5)
	if jelly == null or jelly.crown_holder != character:
		return
	var ring := Vector2(anchor.x + side + CROWN_RING_RADIUS, middle)
	draw_circle(ring, CROWN_RING_RADIUS, UiStyle.ink(), true, -1.0, true)
	var left := 1.0 - jelly.crown_progress()
	if left > 0.0:
		draw_arc(
			ring, CROWN_RING_RADIUS - CROWN_RING_WIDTH * 0.5 - 1.5, -PI * 0.5, -PI * 0.5 + TAU * left,
			UiStyle.ROUND_STEPS, UiStyle.skin().crown_ring, CROWN_RING_WIDTH, true
		)
	UiStyle.draw_centered_text(self, font, ring, str(ceili(jelly.crown_left)), CROWN_FONT_SIZE, Color.WHITE if not UiStyle.skin().is_classic() else FlatPalette.CREAM)


## 自己名字上方的小箭頭：朝下的三角形，tip 是尖端。
func _draw_own_arrow(tip: Vector2) -> void:
	var left := tip + Vector2(-OWN_ARROW_HALF_WIDTH, -OWN_ARROW_HEIGHT)
	var right := tip + Vector2(OWN_ARROW_HALF_WIDTH, -OWN_ARROW_HEIGHT)
	# 描邊：沿三邊畫一圈粗線（多繞一段，起點那個角才接得起來），再蓋上奶油白的三角形。
	draw_polyline(PackedVector2Array([tip, left, right, tip, left]), UiStyle.skin().own_arrow_halo, OWN_ARROW_OUTLINE * 2.0)
	draw_colored_polygon(PackedVector2Array([tip, left, right]), UiStyle.skin().own_arrow)


## 以 center 為中心橫排畫一列色點。
func _draw_book_dots(center: Vector2, books: Array[SkillBook.Type]) -> void:
	var start_x := center.x - BOOK_DOT_SPACING * (books.size() - 1) * 0.5
	for i in books.size():
		var dot := Vector2(start_x + BOOK_DOT_SPACING * i, center.y)
		draw_circle(dot, BOOK_DOT_RADIUS + 2.0, UiStyle.ink() if Art.is_flat() else BOOK_DOT_BORDER)
		draw_circle(dot, BOOK_DOT_RADIUS, SkillBook.color(books[i]))


func _draw_damage_text(font: Font, entry: Dictionary) -> void:
	var ratio: float = entry["age"] / DAMAGE_LIFETIME
	var anchor := _camera.unproject_position(entry["position"])
	# 先彈大再縮回，同時往上飄、最後淡出。
	var pop := 1.0 + 0.6 * maxf(1.0 - ratio * 5.0, 0.0)
	var font_size := int(DAMAGE_FONT_SIZE * pop)
	var base_color: Color = entry["color"]
	var color := Color(base_color, clampf((1.0 - ratio) * 2.5, 0.0, 1.0))
	var rise := DAMAGE_RISE * (1.0 - pow(1.0 - ratio, 2.0))
	_draw_outlined_text(font, anchor - Vector2(0.0, rise), entry["text"], font_size, color)


## 以 center_bottom 為底部中心畫一行有黑邊的字。
func _draw_outlined_text(
	font: Font, center_bottom: Vector2, text: String, font_size: int, color: Color
) -> void:
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
	var origin := center_bottom - Vector2(text_size.x * 0.5, 0.0)
	var look := UiStyle.skin()
	var outline := Color(look.field_halo, color.a)
	draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, look.field_outline, outline)
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)


func _on_character_hit(
	victim: SlimeCharacter, _attacker: SlimeCharacter, damage: int, _lethal: bool
) -> void:
	_add_damage_text(victim, damage, UiStyle.skin().pop_text if Art.is_flat() else DAMAGE_COLOR)


func _add_damage_text(victim: SlimeCharacter, damage: int, color: Color) -> void:
	var head := victim.global_position
	head.y = victim.visual_height + _cfg.body_radius * 2.0
	_damage_texts.append({"position": head, "text": "-%d" % damage, "color": color, "age": 0.0})
