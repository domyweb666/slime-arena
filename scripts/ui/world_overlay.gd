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
## 菁英名字上方的小金冠：平底，不是箭頭，也比自己的箭頭小。底離名字多遠、多寬、多高、描邊多粗。
const ELITE_MARK_GAP := 4.0
const ELITE_MARK_SIZE := Vector2(20.0, 13.0)
const ELITE_MARK_OUTLINE := 2.5
const ELITE_MARK_ROOM := ELITE_MARK_GAP + ELITE_MARK_SIZE.y + ELITE_MARK_OUTLINE + 1.0
## 金冠的形狀，(0, 0) 是底邊中點，寬高各當 1。
const ELITE_MARK_SHAPE: Array[Vector2] = [
	Vector2(-0.4, 0.0), Vector2(-0.5, -0.8), Vector2(-0.22, -0.45), Vector2(0.0, -1.0), Vector2(0.22, -0.45), Vector2(0.5, -0.8), Vector2(0.4, 0.0),
]
## 名牌跟時間牌至少隔幾像素；名牌橫向靠近時間牌這麼近（像素）就開始慢慢往下讓，走過去時才不會突然跳一下。
const PLATE_GAP := 6.0
const PLATE_APPROACH := 40.0
## 角色的身體中心離畫面邊不到這麼近（像素），就當成在畫面外。
const VIEW_MARGIN := 8.0
## 傷害數字：自己打的、自己挨的大一點，別人打別人的小一點。同時跳好幾個就往旁邊散開（DAMAGE_SLOTS 是試的順序，單位是字的寬高）。
const DAMAGE_FONT_SIZE := 40
const DAMAGE_OTHER_FONT_SIZE := 26
const DAMAGE_LIFETIME := 0.5
const DAMAGE_RISE := 46.0
const DAMAGE_MERGE_TIME := 0.2
const DAMAGE_SLOTS: Array[Vector2] = [
	Vector2.ZERO, Vector2(0.9, -0.2), Vector2(-0.9, -0.2), Vector2(0.5, -0.9), Vector2(-0.5, -0.9), Vector2(1.6, -0.6), Vector2(-1.6, -0.6),
]
## 十個人擠在一起時：離自己近的先排，血條撞到別人的就往上或往下挪幾像素；還是撞到就變淡。名字沒地方放就收起來。
const CROWD_LIFTS: Array[float] = [0.0, -15.0, 15.0, -30.0, 30.0]
const CROWD_LIFT_SPEED := 160.0
const CROWD_BAR_ALPHA := 0.45
## 名字淡出淡回每秒多少；收起來的名字旁邊要多空幾像素才放回來，不會一直閃。
const NAME_FADE_SPEED := 7.0
const NAME_CLEARANCE := 8.0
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

## 畫面上緣中間的時間牌（GameHUD 給）：站在場地上緣時，名牌讓到它下面。
var top_plate: Control

var _camera: Camera3D
var _characters: Array[SlimeCharacter] = []
var _player: SlimeCharacter
var _stealth: StealthSystem
var _cfg: GameConfig
## 每個人的名牌現在往下挪幾像素、血條多濃、名字多濃。
var _tag_lifts: Dictionary[SlimeCharacter, float] = {}
var _bar_alphas: Dictionary[SlimeCharacter, float] = {}
var _name_alphas: Dictionary[SlimeCharacter, float] = {}
## 每筆：{ "victim": 被打的人的編號, "damage": int, "position": Vector3, "slot": Vector2, "text": String, "size": int, "color": Color, "age": float }
var _damage_texts: Array[Dictionary] = []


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
	GameEvents.character_died.connect(_on_character_died)


func _process(delta: float) -> void:
	var remaining: Array[Dictionary] = []
	for entry in _damage_texts:
		entry["age"] += delta
		if entry["age"] < DAMAGE_LIFETIME:
			remaining.append(entry)
	_damage_texts = remaining
	if _camera != null:
		_lay_out_tags(delta)
	queue_redraw()


## 看得到的對手，離自己近的在前面。
func _shown_others() -> Array[SlimeCharacter]:
	var shown: Array[SlimeCharacter] = []
	for character in _characters:
		# 躲在草叢裡、玩家看不到的人：血條、名字、色點都不畫。
		# 身體在畫面外的人也不畫（邊緣箭頭會指他），不然名字會卡在畫面上緣。
		if character != _player and character.is_alive() and is_on_screen(character) and _stealth.can_see(_player, character):
			shown.append(character)
	shown.sort_custom(func(a: SlimeCharacter, b: SlimeCharacter) -> bool:
		return _player.flat_distance_to(a.global_position) < _player.flat_distance_to(b.global_position)
	)
	return shown


## 排名牌：自己的不動，其他人由近到遠一個一個放。先放所有的血條，再看名字有沒有地方放。
func _lay_out_tags(delta: float) -> void:
	var shown := _shown_others()
	var taken: Array[Rect2] = []
	if _characters.has(_player) and _player.is_alive():
		taken.append(tag_rect(_player))
	for character in shown:
		var bar := _bar_rect(bar_anchor(character))
		var wanted := 0.0
		var free := false
		for lift in CROWD_LIFTS:
			if not _hits_any(Rect2(bar.position + Vector2(0.0, lift), bar.size), taken):
				wanted = lift
				free = true
				break
		_tag_lifts[character] = move_toward(_tag_lifts.get(character, wanted), wanted, CROWD_LIFT_SPEED * delta)
		_bar_alphas[character] = move_toward(_bar_alphas.get(character, 1.0), 1.0 if free else CROWD_BAR_ALPHA, NAME_FADE_SPEED * delta)
		if free:
			bar.position.y += wanted
			taken.append(bar)
	for character in shown:
		var anchor := bar_anchor(character) + Vector2(0.0, _tag_lifts[character])
		var words := _tag_rect_at(character, anchor)
		words.size.y -= BAR_SIZE.y + BAR_BORDER * 2.0 + 1.0
		var alpha: float = _name_alphas.get(character, 1.0)
		var fits := not _hits_any(words if alpha > 0.5 else words.grow_individual(NAME_CLEARANCE, NAME_CLEARANCE, NAME_CLEARANCE, 0.0), taken)
		_name_alphas[character] = move_toward(alpha, 1.0 if fits else 0.0, NAME_FADE_SPEED * delta)
		if fits:
			taken.append(words)


func _bar_rect(anchor: Vector2) -> Rect2:
	return Rect2(anchor - Vector2(BAR_SIZE.x * 0.5, BAR_SIZE.y), BAR_SIZE).grow(BAR_BORDER)


func _hits_any(rect: Rect2, taken: Array[Rect2]) -> bool:
	for other in taken:
		if rect.intersects(other):
			return true
	return false


## 有沒有人的名牌或身體在這塊牌子底下（排名板用，有就變淡）。
func covers_someone(plate: Rect2) -> bool:
	for character in _shown_others():
		if plate.intersects(tag_rect(character)) or plate.has_point(_camera.unproject_position(character.visual.middle_point())):
			return true
	return _player.is_alive() and own_rects().any(func(own: Rect2) -> bool: return plate.intersects(own))


func _draw() -> void:
	if _camera == null:
		return
	var font := get_theme_default_font()
	# 遠的先畫、近的蓋在上面，自己的留到最後，擠在一起時才不會被別人的蓋住。
	var shown := _shown_others()
	shown.reverse()
	for character in shown:
		_draw_health_bar(font, character)
	for entry in _damage_texts:
		_draw_damage_text(font, entry)
	if _characters.has(_player) and _player.is_alive():
		_draw_health_bar(font, _player)


## 血條底邊的中點在畫面上的位置（名字畫在血條上方）。
func bar_anchor(character: SlimeCharacter) -> Vector2:
	var head := character.global_position
	# 吃了「變大」身體比較高，血條跟著往上，才不會被身體蓋住。
	head.y = character.visual_height + (_cfg.body_radius * 2.0 + ACCESSORY_ROOM) * character.visual.grow_scale() + BAR_LIFT
	var anchor := _camera.unproject_position(head)
	anchor.y = maxf(anchor.y, BAR_MIN_BOTTOM + _mark_room(character))
	if top_plate != null and top_plate.is_visible_in_tree():
		var plate := top_plate.get_global_rect()
		var tag := _tag_rect_at(character, anchor)
		var gap := maxf(plate.position.x - tag.end.x, tag.position.x - plate.end.x)
		var covered := plate.end.y + PLATE_GAP - tag.position.y
		if covered > 0.0:
			anchor.y += covered * clampf(1.0 - gap / PLATE_APPROACH, 0.0, 1.0)
	return anchor


## 身體中心在不在畫面裡（離邊不到 VIEW_MARGIN 像素就算看不到了）。
func is_on_screen(character: SlimeCharacter) -> bool:
	return get_viewport_rect().grow(-VIEW_MARGIN).has_point(_camera.unproject_position(character.visual.middle_point()))


## 頭上的名牌（自己的箭頭、名字、血條）在畫面上占的一塊。
func tag_rect(character: SlimeCharacter) -> Rect2:
	return _tag_rect_at(character, bar_anchor(character))


func _tag_rect_at(character: SlimeCharacter, anchor: Vector2) -> Rect2:
	var name_width := get_theme_default_font().get_string_size(character.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, NAME_FONT_SIZE).x
	var side := maxf(name_width, BAR_SIZE.x + BAR_BORDER * 2.0) * 0.5
	var above := BAR_SIZE.y + 6.0 + NAME_FONT_SIZE + _mark_room(character)
	return Rect2(anchor.x - side, anchor.y - above, side * 2.0, above + BAR_BORDER)


## 名字上方的標記（自己的箭頭、菁英的金冠）占掉多高。
func _mark_room(character: SlimeCharacter) -> float:
	if character.is_local_player:
		return OWN_ARROW_ROOM
	return 0.0 if character.elite_id.is_empty() else ELITE_MARK_ROOM


## 自己在畫面上占的兩塊：身體、頭上的名牌（箭頭、名字、血條）。
## HUD 用它看時間下面那行提示有沒有蓋到自己。
func own_rects() -> Array[Rect2]:
	var radius := _cfg.body_radius * _player.visual.grow_scale()
	var middle := _player.global_position + Vector3.UP * (_player.visual_height + radius)
	var center := _camera.unproject_position(middle)
	var pixels := center.distance_to(_camera.unproject_position(middle + _camera.global_basis.x * radius))
	var body := Rect2(center - Vector2.ONE * pixels, Vector2.ONE * pixels * 2.0)
	return [body, tag_rect(_player)]


func _draw_health_bar(font: Font, character: SlimeCharacter) -> void:
	var look := UiStyle.skin()
	var bar_alpha := 1.0 if character == _player else _bar_alphas.get(character, 1.0) as float
	var name_alpha := 1.0 if character == _player else _name_alphas.get(character, 1.0) as float
	var anchor := bar_anchor(character) + Vector2(0.0, 0.0 if character == _player else _tag_lifts.get(character, 0.0) as float)
	var top_left := anchor - Vector2(BAR_SIZE.x * 0.5, BAR_SIZE.y)
	var border := Vector2.ONE * BAR_BORDER
	draw_rect(Rect2(top_left - border, BAR_SIZE + border * 2.0), Color(look.bar_back if Art.is_flat() else Color(0.05, 0.05, 0.08), 0.9 * bar_alpha))
	var fill_color := PLAYER_BAR_COLOR if character.is_local_player else ENEMY_BAR_COLOR
	if Art.is_flat():
		# 平塗：自己用玩家綠本色、敵人用特效紅（AAP-64 色盤）。
		fill_color = look.bar_own if character.is_local_player else look.bar_enemy
	var fill_size := Vector2(BAR_SIZE.x * character.health.ratio(), BAR_SIZE.y)
	# 突然死亡（一擊就倒）：血條留一小段看得到，顏色閃奶油白。
	if character.health.one_hit:
		fill_size.x = maxf(fill_size.x, BAR_SIZE.x * HealthComponent.ONE_HIT_BAR_RATIO)
		fill_color = fill_color.lerp(FlatPalette.CREAM, HealthComponent.one_hit_blink())
	draw_rect(Rect2(top_left, fill_size), Color(fill_color, fill_color.a * bar_alpha))
	if name_alpha > 0.0:
		_draw_outlined_text(
			font, top_left + Vector2(BAR_SIZE.x * 0.5, -6.0), character.display_name,
			NAME_FONT_SIZE, Color(look.field_text if character.elite_id.is_empty() else EliteVfx.GOLD, name_alpha)
		)
	# 名字上方：持有的技能書一本一顆色點（看得出誰拿著致命），再上面是「暈」或「隱身」。自己的先畫箭頭、菁英先畫金冠，其他的往上讓。
	var top_center := top_left + Vector2(BAR_SIZE.x * 0.5, 0.0)
	if character.is_local_player:
		_draw_own_arrow(top_center - Vector2(0.0, 6.0 + NAME_FONT_SIZE + OWN_ARROW_GAP))
	elif not character.elite_id.is_empty() and name_alpha > 0.0:
		_draw_elite_mark(top_center - Vector2(0.0, 6.0 + NAME_FONT_SIZE + ELITE_MARK_GAP), name_alpha)
	top_center.y -= _mark_room(character)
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


## 自己名字上方的小箭頭：朝下的三角形，tip 是尖端。
func _draw_own_arrow(tip: Vector2) -> void:
	var left := tip + Vector2(-OWN_ARROW_HALF_WIDTH, -OWN_ARROW_HEIGHT)
	var right := tip + Vector2(OWN_ARROW_HALF_WIDTH, -OWN_ARROW_HEIGHT)
	# 描邊：沿三邊畫一圈粗線（多繞一段，起點那個角才接得起來），再蓋上奶油白的三角形。
	draw_polyline(PackedVector2Array([tip, left, right, tip, left]), UiStyle.skin().own_arrow_halo, OWN_ARROW_OUTLINE * 2.0)
	draw_colored_polygon(PackedVector2Array([tip, left, right]), UiStyle.skin().own_arrow)


## 菁英名字上方的小金冠，bottom 是底邊中點。跟名字一起淡掉，擠在一起時才不會壓到別人的名牌。
func _draw_elite_mark(bottom: Vector2, alpha: float) -> void:
	var points := PackedVector2Array()
	for corner in ELITE_MARK_SHAPE:
		points.append(bottom + corner * ELITE_MARK_SIZE)
	var edge := points.duplicate()
	edge.append_array([points[0], points[1]])
	draw_polyline(edge, Color(UiStyle.skin().own_arrow_halo, alpha), ELITE_MARK_OUTLINE * 2.0)
	draw_colored_polygon(points, Color(EliteVfx.GOLD, alpha))


## 以 center 為中心橫排畫一列色點。
func _draw_book_dots(center: Vector2, books: Array[SkillBook.Type]) -> void:
	var start_x := center.x - BOOK_DOT_SPACING * (books.size() - 1) * 0.5
	for i in books.size():
		var dot := Vector2(start_x + BOOK_DOT_SPACING * i, center.y)
		draw_circle(dot, BOOK_DOT_RADIUS + 2.0, UiStyle.halo() if Art.is_flat() else BOOK_DOT_BORDER)
		draw_circle(dot, BOOK_DOT_RADIUS, SkillBook.color(books[i]))


func _draw_damage_text(font: Font, entry: Dictionary) -> void:
	var ratio: float = maxf(entry["age"], 0.0) / DAMAGE_LIFETIME
	var anchor := _camera.unproject_position(entry["position"])
	# 先彈大再縮回，同時往上飄、最後淡出。
	var pop := 1.0 + 0.5 * maxf(1.0 - ratio * 5.0, 0.0)
	var font_size := int(entry["size"] * pop)
	var base_color: Color = entry["color"]
	var color := Color(base_color, clampf((1.0 - ratio) * 2.5, 0.0, 1.0))
	var rise := DAMAGE_RISE * (1.0 - pow(1.0 - ratio, 2.0))
	_draw_outlined_text(font, anchor + entry["slot"] - Vector2(0.0, rise), entry["text"], font_size, color)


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
	victim: SlimeCharacter, attacker: SlimeCharacter, damage: int, _lethal: bool
) -> void:
	var own := victim == _player or attacker == _player
	_add_damage_text(victim, damage, UiStyle.skin().pop_text if Art.is_flat() else DAMAGE_COLOR, own)


## 打倒菁英：他頭上跳「+2」「+3」。
func _on_character_died(victim: SlimeCharacter, killer: SlimeCharacter) -> void:
	if killer == null or victim.kill_worth <= 1:
		return
	var head := victim.global_position + Vector3.UP * (victim.visual_height + _cfg.body_height * 1.5)
	_damage_texts.append({
		"victim": 0, "damage": 0, "position": head, "slot": Vector2.ZERO, "text": "+%d" % victim.kill_worth,
		"size": DAMAGE_FONT_SIZE + 12 if killer == _player else DAMAGE_FONT_SIZE, "color": EliteVfx.GOLD, "age": -0.7,
	})


func _add_damage_text(victim: SlimeCharacter, damage: int, color: Color, own: bool) -> void:
	var head := victim.global_position
	head.y = victim.visual_height + _cfg.body_radius * 2.0
	var font_size := DAMAGE_FONT_SIZE if own else DAMAGE_OTHER_FONT_SIZE
	# 同一個人連著挨好幾下：加進同一個數字，不要疊一堆。
	for entry in _damage_texts:
		if entry["victim"] == victim.get_instance_id() and entry["size"] == font_size and entry["age"] < DAMAGE_MERGE_TIME:
			entry["damage"] += damage
			entry["text"] = "-%d" % entry["damage"]
			entry["age"] = 0.0
			return
	_damage_texts.append({
		"victim": victim.get_instance_id(), "damage": damage,
		"position": head, "slot": _free_damage_slot(head, font_size), "text": "-%d" % damage, "size": font_size, "color": color, "age": 0.0,
	})


## 還在畫面上的數字會擋到的話，換旁邊的空位；都有人就照順序輪。
func _free_damage_slot(head: Vector3, font_size: int) -> Vector2:
	if _camera == null:
		return Vector2.ZERO
	var at := _camera.unproject_position(head)
	for slot in DAMAGE_SLOTS:
		var offset := slot * font_size * Vector2(1.7, 1.0)
		var free := true
		for entry in _damage_texts:
			var apart: Vector2 = (at + offset - _camera.unproject_position(entry["position"]) - entry["slot"]).abs()
			var room := (font_size + int(entry["size"])) * 0.5
			free = free and (apart.x > room * 1.6 or apart.y > room * 0.9)
		if free:
			return offset
	return DAMAGE_SLOTS[_damage_texts.size() % DAMAGE_SLOTS.size()] * font_size * Vector2(1.7, 1.0)
