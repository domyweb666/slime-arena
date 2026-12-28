class_name WorldOverlay
extends Control
## 跟著 3D 角色走的 2D 資訊：頭頂血條、名字、自己名字上方的小箭頭、持有的技能書色點、「暈」、跳出來的傷害數字。
## 用鏡頭把世界座標投影到畫面上再畫，字才清楚。
## 樣子是新介面（Kit，2026-12-27 B 粗描邊卡通）：白字粗描邊，血條是深色的槽加粗描邊；
## 自己是綠條、淺綠名字、頭上一個箭頭；頭目（菁英）是橘條、黃名字，條與字都大一號，名字上方一頂金冠。
## 懸賞站被懸賞的人：名牌抬到他頭上那頂立體金冠的上面，名字左邊多一塊寫著「懸賞」的金牌子（跟頭目名字上方的小金冠分得開）。

const HeadTop := preload("res://scripts/ui/head_top.gd")

## 血條裡面那一段多大、外面的描邊多粗（底下另外有 Kit.BAR_DEPTH 的厚度）。頭目的大一號。
const BAR_SIZE := Vector2(89.0, 10.0)
const BOSS_BAR_SIZE := Vector2(147.0, 15.0)
const BAR_BORDER := Kit.BAR_BORDER
## 名字的底線離血條裡面那一段的上緣多遠。
const NAME_GAP := 7.0
## 血條底邊在頭頂上方幾公尺。頭頂是每個角色自己的模型量出來的（HeadTop，含頭盔、羽冠、帽尖、牛角），高的矮的都離一樣遠。
const BAR_LIFT := 0.12
## 離地這麼高（公尺，跳斬、被打飛都算）之後，名牌整個跟著頭頂走，不再為了讓開上緣的牌子、不被畫面切掉往下挪：
## 跳到最高點頭就在畫面上緣、時間牌旁邊，往下讓會把名牌推到臉上；寧可跟牌子疊到一點、被畫面切掉一點。從地面到這個高度之間慢慢放掉，起跳時才不會跳一格。
## 自己的只放掉讓牌子那一條，照樣留在畫面裡：頭上的箭頭被切掉就找不到自己了。
const AIR_RELEASE := 1.0
## 名字：手機上 22 大約是 12 點字，看得清楚。
const NAME_FONT_SIZE := 22
const BOSS_NAME_FONT_SIZE := 27
## 站在場地最上緣時，血條往下讓到離畫面上緣至少這麼遠，上面的名字才不會被切掉。
const BAR_MIN_BOTTOM := 44.0
## 自己名字上方朝下的小箭頭（2026-12-22 多米：擠在一起時找不到自己）：奶油白加深色描邊，只有自己有。
## 尖端離名字多遠、多高、半寬、描邊多粗。
const OWN_ARROW_GAP := 4.0
const OWN_ARROW_HEIGHT := 18.0
const OWN_ARROW_HALF_WIDTH := 14.0
const OWN_ARROW_OUTLINE := 3.0
## 箭頭在名字上方占掉的高度：自己的技能書色點、「暈」往上讓這麼多；在場地最上緣時血條也多往下讓這麼多。
const OWN_ARROW_ROOM := OWN_ARROW_GAP + OWN_ARROW_HEIGHT + OWN_ARROW_OUTLINE + 1.0
## 菁英名字上方的小金冠：平底，不是箭頭，也比自己的箭頭小。底離名字多遠、多寬、多高、描邊多粗。
const ELITE_MARK_GAP := 4.0
const ELITE_MARK_SIZE := Vector2(24.0, 14.0)
const ELITE_MARK_OUTLINE := 2.5
const ELITE_MARK_ROOM := ELITE_MARK_GAP + ELITE_MARK_SIZE.y + ELITE_MARK_OUTLINE + 1.0
## 金冠的形狀，(0, 0) 是底邊中點，寬高各當 1。
const ELITE_MARK_SHAPE: Array[Vector2] = [
	Vector2(-0.4, 0.0), Vector2(-0.5, -0.8), Vector2(-0.22, -0.45), Vector2(0.0, -1.0), Vector2(0.22, -0.45), Vector2(0.5, -0.8), Vector2(0.4, 0.0),
]
## 被懸賞的人頭上那頂立體金冠（Bounty 畫的）占掉的高度（公尺，跟著「變大」放大；矮的人金冠小，照 HeadTop.worn_size 縮）：名牌再往上讓這麼多，金冠才不會被名牌蓋住。
## 金冠坐在兩支角之間的（瘋牛，HeadTop.dip）已經比角尖矮一截，名牌少讓那一截：名牌照樣高過角尖，也高過金冠頂。
const BOUNTY_CROWN_ROOM := 0.95
## 名字左邊那塊「懸賞」牌子：金底深色字、左邊一枚金幣，跟名字排同一行（不多占高度，站在場地上緣時才不會把名牌擠到臉上）。
## 離名字多遠、多高、字多大、描邊多粗、金幣半徑、左右留白、金幣跟字隔多遠。
const BOUNTY_TEXT := "懸賞"
const BOUNTY_MARK_GAP := 7.0
const BOUNTY_MARK_HEIGHT := 26.0
const BOUNTY_FONT_SIZE := 19
const BOUNTY_MARK_OUTLINE := 3.0
const BOUNTY_COIN_RADIUS := 8.0
const BOUNTY_MARK_PAD := 7.0
const BOUNTY_COIN_GAP := 4.0
const BOUNTY_FILL := FlatPalette.GOLD
const BOUNTY_COIN := FlatPalette.CREAM
const BOUNTY_COIN_RIM := FlatPalette.AMBER
## 名牌跟時間牌至少隔幾像素；名牌橫向靠近時間牌這麼近（像素）就開始慢慢往下讓，走過去時才不會突然跳一下。
const PLATE_GAP := 6.0
const PLATE_APPROACH := 40.0
## 站在場地最上緣、名牌被牌子或畫面邊往下推、血條底邊低過頭頂 BELOW_ENTER 像素：整塊改放到腳下，臉才看得到。
## 回到 BELOW_LEAVE 以內才放回頭上，不會一直換；換過去一秒走幾趟（1 除以秒數）；離腳底幾像素。
const BELOW_ENTER := 14.0
const BELOW_LEAVE := 4.0
const BELOW_SPEED := 8.0
const BELOW_GAP := 10.0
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
## 技能書色點：一本書一顆，排在名字上方。
const BOOK_DOT_RADIUS := 6.0
const BOOK_DOT_SPACING := 17.0
const BOOK_DOT_LIFT := 40.0
## 眩暈剩超過這麼久才在頭上寫「暈」（一般被打落地那一下很短，不寫）。
const STUN_TEXT_MIN_TIME := 0.3
const STUN_TEXT := "暈"
const STUN_FONT_SIZE := 24
## 身體大約多寬（占身高幾成），給畫面邊的箭頭讓位用。
const BODY_WIDTH := 0.6

## 畫面上緣中間的時間牌（GameHUD 給）：站在場地上緣時，名牌讓到它下面。
var top_plate: Control
## 右上角的牌子（「還剩 N 人」、暫停鈕，GameHUD 給）：站在它們底下的人，名牌一樣往下讓，牌子不動。
var corner_plates: Array[Control] = []
## 時間下面那行提示現在占的一塊（GameHUD 每幀給，沒有就是空的）：別人的名牌先往旁邊讓，讓不開就收起名字，字才不會疊在一起。
var notice_area := Rect2()
## 畫面中間的大橫幅現在占的一塊（SuddenDeathHud 給）：底下的人把名字收起來，才不會只露出半截字。
var banner_area := Rect2()
## 懸賞站現在被懸賞的人（Bounty 給；沒有、領走了就是 null）。
var bounty: SlimeCharacter

var _camera: Camera3D
var _characters: Array[SlimeCharacter] = []
var _player: SlimeCharacter
var _cfg: GameConfig
## 每個人的名牌現在往下挪幾像素、血條多濃、名字多濃。
var _tag_lifts: Dictionary[SlimeCharacter, float] = {}
var _bar_alphas: Dictionary[SlimeCharacter, float] = {}
var _name_alphas: Dictionary[SlimeCharacter, float] = {}
## 名牌現在在頭上（0）還是腳下（1），中間是正在換；_below_wanted 是要往哪邊。
var _belows: Dictionary[SlimeCharacter, float] = {}
var _below_wanted: Dictionary[SlimeCharacter, bool] = {}
## 每筆：{ "victim": 被打的人的編號, "damage": int, "position": Vector3, "slot": Vector2, "text": String, "size": int, "color": Color, "age": float }
var _damage_texts: Array[Dictionary] = []


func setup(
	camera: Camera3D, characters: Array[SlimeCharacter], player: SlimeCharacter
) -> void:
	_camera = camera
	_characters = characters
	_player = player


func _ready() -> void:
	_cfg = Cfg.data
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	GameEvents.character_hit.connect(_on_character_hit)
	GameEvents.zone_burned.connect(_on_zone_burned)


func _process(delta: float) -> void:
	var remaining: Array[Dictionary] = []
	for entry in _damage_texts:
		entry["age"] += delta
		if entry["age"] < DAMAGE_LIFETIME:
			remaining.append(entry)
	_damage_texts = remaining
	if _camera != null:
		_choose_sides(delta)
		_lay_out_tags(delta)
	queue_redraw()


## 每個人的名牌該在頭上還是腳下：看放在頭上的話，血條底邊會蓋過頭頂多少。
func _choose_sides(delta: float) -> void:
	for character in _characters:
		if not character.is_alive():
			_belows.erase(character)
			_below_wanted.erase(character)
			continue
		# 看現在真正的頭頂，不看站直的高度：彎著腰的人頭上還有空位，不用搬。
		var covered := _anchor_above(character).y - _camera.unproject_position(HeadTop.point(character)).y
		var wanted := covered > (BELOW_LEAVE if _below_wanted.get(character, false) else BELOW_ENTER)
		_below_wanted[character] = wanted
		_belows[character] = move_toward(_belows.get(character, 1.0 if wanted else 0.0), 1.0 if wanted else 0.0, BELOW_SPEED * delta)


## 畫面裡活著的對手，離自己近的在前面。
func _shown_others() -> Array[SlimeCharacter]:
	var shown: Array[SlimeCharacter] = []
	for character in _characters:
		# 身體在畫面外的人不畫（邊緣箭頭會指他），不然名字會卡在畫面上緣。身體藏著的人（圍攻還沒進場的）也不畫。
		if character != _player and character.is_alive() and character.visual.visible and is_on_screen(character):
			shown.append(character)
	shown.sort_custom(func(a: SlimeCharacter, b: SlimeCharacter) -> bool:
		return _player.flat_distance_to(a.global_position) < _player.flat_distance_to(b.global_position)
	)
	return shown


## 排名牌：自己的不動，其他人由近到遠一個一個放（頭目、被懸賞的人排最前面）。先放所有的血條，再看名字有沒有地方放。
## 頭目的名字與金冠、被懸賞的人的名字與牌子不會因為撞到別人的名牌收起來：他們先占位置，其他對手的血條與名字讓開。
func _lay_out_tags(delta: float) -> void:
	var shown: Array[SlimeCharacter] = []
	for first_turn: bool in [true, false]:
		for character in _shown_others():
			if _keeps_name(character) == first_turn:
				shown.append(character)
	var taken: Array[Rect2] = []
	if notice_area.has_area():
		taken.append(notice_area)
	if _characters.has(_player) and _player.is_alive():
		taken.append(tag_rect(_player))
	var plates: Array[Rect2] = []
	for control in _plates():
		plates.append(control.get_global_rect())
	for character in shown:
		var anchor := bar_anchor(character)
		var bar := _bar_rect(anchor, character)
		var wanted := 0.0
		var free := false
		for lift in CROWD_LIFTS:
			# 往上挪會讓名字鑽回上緣的牌子底下的，不挪。
			if lift < 0.0 and _hits_any(_tag_rect_at(character, anchor + Vector2(0.0, lift)), plates):
				continue
			if not _hits_any(Rect2(bar.position + Vector2(0.0, lift), bar.size), taken):
				wanted = lift
				free = true
				break
		_tag_lifts[character] = move_toward(_tag_lifts.get(character, wanted), wanted, CROWD_LIFT_SPEED * delta)
		_bar_alphas[character] = move_toward(_bar_alphas.get(character, 1.0), 1.0 if free else CROWD_BAR_ALPHA, NAME_FADE_SPEED * delta)
		if free:
			bar.position.y += wanted
			taken.append(bar)
		if _keeps_name(character):
			taken.append(name_rect(character))
	if banner_area.has_area():
		taken.append(banner_area)
	for character in shown:
		var words := name_rect(character)
		var alpha: float = _name_alphas.get(character, 1.0)
		var fits: bool
		if _keeps_name(character):
			# 頭目、被懸賞的人的名字只在會被畫面上的提示或大橫幅蓋住時才收。
			fits = not (words.intersects(notice_area) or words.intersects(banner_area))
		else:
			fits = not _hits_any(words if alpha > 0.5 else words.grow_individual(NAME_CLEARANCE, NAME_CLEARANCE, NAME_CLEARANCE, 0.0), taken)
			if fits:
				taken.append(words)
		_name_alphas[character] = move_toward(alpha, 1.0 if fits else 0.0, NAME_FADE_SPEED * delta)


## 別人的名字（含菁英的金冠）現在在畫面上占的一塊，不含血條。
func name_rect(character: SlimeCharacter) -> Rect2:
	var words := _tag_rect_at(character, bar_anchor(character) + Vector2(0.0, _tag_lifts[character]))
	words.size.y -= _bar_size(character).y + BAR_BORDER * 2.0 + 1.0
	return words


## 血條（含描邊）占的一塊，anchor 是裡面那一段的底邊中點。character 沒給就當一般的對手。
func _bar_rect(anchor: Vector2, character: SlimeCharacter = null) -> Rect2:
	var bar := _bar_size(character)
	return Rect2(anchor - Vector2(bar.x * 0.5, bar.y), bar).grow(BAR_BORDER)


## 這個人的血條裡面那一段多大、名字多大：頭目（菁英）大一號。
func _bar_size(character: SlimeCharacter) -> Vector2:
	return BOSS_BAR_SIZE if _is_boss(character) else BAR_SIZE


func _name_size(character: SlimeCharacter) -> int:
	return BOSS_NAME_FONT_SIZE if _is_boss(character) else NAME_FONT_SIZE


func _is_boss(character: SlimeCharacter) -> bool:
	return character != null and not character.is_local_player and not character.elite_id.is_empty()


## 名字不會因為擠在一起收起來的人：頭目、被懸賞的人。
func _keeps_name(character: SlimeCharacter) -> bool:
	return _is_boss(character) or (character != null and character == bounty)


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
	for node in get_tree().get_nodes_in_group(BookPickup.GROUP):
		var book := node as BookPickup
		if book.visible and not book.is_queued_for_deletion():
			_draw_outlined_text(
				font, _camera.unproject_position(book.label_point()), SkillBook.display_name(book.book_type),
				NAME_FONT_SIZE, book.label_color()
			)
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
	var above := _anchor_above(character)
	var below: float = _belows.get(character, 0.0)
	if below <= 0.0:
		return above
	# 腳下：整塊（含名字上方的標記）的上緣離腳底 BELOW_GAP。跳起來的時候腳下是起跳的地面，別人的名牌照舊跟著頭走。
	var feet := _camera.unproject_position(character.global_position)
	feet.y += BELOW_GAP + _tag_rect_at(character, Vector2.ZERO).size.y - BAR_BORDER
	var weight := smoothstep(0.0, 1.0, below)
	return above.lerp(feet, weight if character.is_local_player else weight * (1.0 - _air_release(character)))


## 頭頂上方原本該在的位置，還沒讓牌子與畫面邊。
func _free_anchor(character: SlimeCharacter) -> Vector2:
	var head := character.global_position
	# 吃了「變大」身體比較高，血條跟著往上，才不會被身體蓋住。
	var crown := maxf(BOUNTY_CROWN_ROOM * HeadTop.worn_size(character) * character.visual.grow_scale() - HeadTop.dip(character), 0.0) if character == bounty else 0.0
	head.y = character.visual_height + HeadTop.height(character) + crown + BAR_LIFT
	var anchor := _camera.unproject_position(head)
	# 跳起來的動作頭抬得比站直高、還會後仰：離地之後名牌改跟著真正的頭走，才不會壓到臉。
	var air := HeadTop.air(character)
	if air > 0.0:
		var live := _camera.unproject_position(HeadTop.point(character) + Vector3.UP * (crown + BAR_LIFT))
		anchor.y = lerpf(anchor.y, minf(anchor.y, live.y), air)
	return anchor


## 放在頭上時的位置：讓開畫面上緣與牌子之後。
func _anchor_above(character: SlimeCharacter) -> Vector2:
	var anchor := _free_anchor(character)
	# 頭目的條與名字大一號，往下多讓那麼多。
	var bigger := _bar_size(character).y - BAR_SIZE.y + _name_size(character) - NAME_FONT_SIZE
	var release := _air_release(character)
	var kept := maxf(anchor.y, BAR_MIN_BOTTOM + _mark_room(character) + bigger)
	anchor.y = kept if character.is_local_player else lerpf(kept, anchor.y, release)
	# 上緣的牌子（時間、還剩幾人、暫停鈕）：名牌橫向靠近哪一塊，就往下讓到那一塊的下面；同時靠近好幾塊時讓最多的那一個。
	var tag := _tag_rect_at(character, anchor)
	var push := 0.0
	for control in _plates():
		var plate := control.get_global_rect()
		var gap := maxf(plate.position.x - tag.end.x, tag.position.x - plate.end.x)
		var covered := plate.end.y + PLATE_GAP - tag.position.y
		if covered > 0.0:
			push = maxf(push, covered * clampf(1.0 - gap / PLATE_APPROACH, 0.0, 1.0))
	anchor.y += push * (1.0 - release)
	return anchor


## 離地多高了，換成 0（在地上，照樣讓開牌子、留在畫面裡）到 1（名牌整個跟著頭頂走）。
func _air_release(character: SlimeCharacter) -> float:
	return clampf(character.visual_height / AIR_RELEASE, 0.0, 1.0)


## 現在畫面上緣看得到的牌子：時間牌與右上角那幾塊。
func _plates() -> Array[Control]:
	var shown: Array[Control] = []
	if top_plate != null and top_plate.is_visible_in_tree():
		shown.append(top_plate)
	for control in corner_plates:
		if control.is_visible_in_tree():
			shown.append(control)
	return shown


## 身體中心在不在畫面裡（離邊不到 VIEW_MARGIN 像素就算看不到了）。
func is_on_screen(character: SlimeCharacter) -> bool:
	return get_viewport_rect().grow(-VIEW_MARGIN).has_point(_camera.unproject_position(character.visual.middle_point()))


## 頭上的名牌（自己的箭頭、名字、血條）在畫面上占的一塊。
func tag_rect(character: SlimeCharacter) -> Rect2:
	return _tag_rect_at(character, bar_anchor(character))


## 身體在畫面上大約占的一塊：從頭頂到腳底，寬是高的 BODY_WIDTH 倍。
func body_rect(character: SlimeCharacter) -> Rect2:
	var feet := character.global_position + Vector3.UP * character.visual_height
	var bottom := _camera.unproject_position(feet)
	var top := _camera.unproject_position(HeadTop.point(character))
	var tall := absf(bottom.y - top.y)
	var wide := tall * BODY_WIDTH
	return Rect2(minf(top.x, bottom.x) - wide * 0.5, minf(top.y, bottom.y), absf(top.x - bottom.x) + wide, tall)


func _tag_rect_at(character: SlimeCharacter, anchor: Vector2) -> Rect2:
	var bar := _bar_size(character)
	var name_width := get_theme_default_font().get_string_size(character.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, _name_size(character)).x + _bounty_room(character)
	var side := maxf(name_width, bar.x + BAR_BORDER * 2.0) * 0.5
	var above := bar.y + NAME_GAP + _name_size(character) + _mark_room(character)
	return Rect2(anchor.x - side, anchor.y - above, side * 2.0, above + BAR_BORDER)


## 名字上方的標記（自己的箭頭、菁英的金冠）占掉多高。
func _mark_room(character: SlimeCharacter) -> float:
	if character.is_local_player:
		return OWN_ARROW_ROOM
	return 0.0 if character.elite_id.is_empty() else ELITE_MARK_ROOM


## 「懸賞」牌子（含描邊）多寬。
func _bounty_mark_width() -> float:
	var words := get_theme_default_font().get_string_size(BOUNTY_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1.0, BOUNTY_FONT_SIZE).x
	return (BOUNTY_MARK_PAD + BOUNTY_MARK_OUTLINE) * 2.0 + BOUNTY_COIN_RADIUS * 2.0 + BOUNTY_COIN_GAP + words


## 被懸賞的人名字那一行多出來的寬度（牌子加上跟名字的間隔）；別人是 0。
func _bounty_room(character: SlimeCharacter) -> float:
	return _bounty_mark_width() + BOUNTY_MARK_GAP if character == bounty and not character.is_local_player else 0.0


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
	var own := character == _player
	var boss := _is_boss(character)
	var bar_alpha := 1.0 if own else _bar_alphas.get(character, 1.0) as float
	var name_alpha := 1.0 if own else _name_alphas.get(character, 1.0) as float
	var anchor := bar_anchor(character) + Vector2(0.0, 0.0 if own else _tag_lifts.get(character, 0.0) as float)
	var bar := _bar_size(character)
	var top_left := anchor - Vector2(bar.x * 0.5, bar.y)
	var fill_color := KitColors.OWN_BAR if character.is_local_player else (KitColors.BOSS_BAR if boss else KitColors.FOE_BAR)
	var ratio := character.health.ratio()
	# 突然死亡（一擊就倒）：血條留一小段看得到，顏色閃白。
	if character.health.one_hit:
		ratio = maxf(ratio, HealthComponent.ONE_HIT_BAR_RATIO)
		fill_color = fill_color.lerp(KitColors.WHITE, HealthComponent.one_hit_blink())
	var outer := Rect2(top_left, bar).grow(BAR_BORDER)
	outer.size.y += Kit.BAR_DEPTH
	Kit.draw_bar(self, outer, ratio, fill_color, bar_alpha)
	var name_size := _name_size(character)
	var top_center := top_left + Vector2(bar.x * 0.5, 0.0)
	if name_alpha > 0.0:
		var name_color := KitColors.OWN_NAME if character.is_local_player else (KitColors.BOSS_NAME if boss else KitColors.WHITE)
		# 被懸賞的人：「懸賞」牌子在左、名字在右，兩個一起置中。
		var shift := _bounty_room(character) * 0.5
		_draw_outlined_text(font, top_center + Vector2(shift, -NAME_GAP), character.display_name, name_size, Color(name_color, name_alpha))
		if shift > 0.0:
			var words := font.get_string_size(character.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, name_size).x
			var middle := -NAME_GAP - (font.get_ascent(name_size) - font.get_descent(name_size)) * 0.5
			_draw_bounty_mark(font, top_center + Vector2(-shift - words * 0.5, middle), name_alpha)
	# 名字上方：持有的技能書一本一顆色點（看得出誰拿著致命），再上面是「暈」。自己的先畫箭頭、菁英先畫金冠，其他的往上讓。
	if character.is_local_player:
		_draw_own_arrow(top_center - Vector2(0.0, NAME_GAP + name_size + OWN_ARROW_GAP))
	elif boss and name_alpha > 0.0:
		_draw_elite_mark(top_center - Vector2(0.0, NAME_GAP + name_size + ELITE_MARK_GAP), name_alpha)
	top_center.y -= _mark_room(character) + name_size - NAME_FONT_SIZE
	var books := character.inventory.list()
	var stun_lift := BOOK_DOT_LIFT - BOOK_DOT_RADIUS
	if not books.is_empty():
		_draw_book_dots(top_center - Vector2(0.0, BOOK_DOT_LIFT), books)
		stun_lift = BOOK_DOT_LIFT + BOOK_DOT_RADIUS + 6.0
	if character.stun_left() > STUN_TEXT_MIN_TIME:
		_draw_outlined_text(font, top_center - Vector2(0.0, stun_lift), STUN_TEXT, STUN_FONT_SIZE, KitColors.NUMBER)


## 自己名字上方的小箭頭：朝下的三角形，tip 是尖端。
func _draw_own_arrow(tip: Vector2) -> void:
	# 決勝特寫把鏡頭推到被打倒的人身上，自己剛好落在鏡頭腳下時，算出來的位置在畫面外幾萬像素：數字大到引擎切不出三角形，每幀報一次「triangulation failed」。畫面外的本來就看不到，不畫。
	if not tip.is_finite() or not get_viewport_rect().grow(OWN_ARROW_ROOM + OWN_ARROW_HALF_WIDTH).has_point(tip):
		return
	var left := tip + Vector2(-OWN_ARROW_HALF_WIDTH, -OWN_ARROW_HEIGHT)
	var right := tip + Vector2(OWN_ARROW_HALF_WIDTH, -OWN_ARROW_HEIGHT)
	# 描邊：沿三邊畫一圈粗線（多繞一段，起點那個角才接得起來），再蓋上淺綠的三角形。
	draw_polyline(PackedVector2Array([tip, left, right, tip, left]), KitColors.OUTLINE, OWN_ARROW_OUTLINE * 2.0, true)
	draw_colored_polygon(PackedVector2Array([tip, left, right]), KitColors.OWN_NAME)


## 菁英名字上方的小金冠，bottom 是底邊中點。跟名字一起淡掉，擠在一起時才不會壓到別人的名牌。
func _draw_elite_mark(bottom: Vector2, alpha: float) -> void:
	var points := PackedVector2Array()
	for corner in ELITE_MARK_SHAPE:
		points.append(bottom + corner * ELITE_MARK_SIZE)
	var edge := points.duplicate()
	edge.append_array([points[0], points[1]])
	draw_polyline(edge, Color(KitColors.OUTLINE, alpha), ELITE_MARK_OUTLINE * 2.0, true)
	draw_colored_polygon(points, Color(KitColors.BOSS_NAME, alpha))


## 被懸賞的人名字左邊的牌子：金底、深色描邊、左邊一枚金幣、右邊「懸賞」兩個字。left_middle 是牌子（含描邊）左緣的中點。跟名字一起淡掉。
func _draw_bounty_mark(font: Font, left_middle: Vector2, alpha: float) -> void:
	var outer := Rect2(left_middle.x, left_middle.y - BOUNTY_MARK_HEIGHT * 0.5 - BOUNTY_MARK_OUTLINE, _bounty_mark_width(), BOUNTY_MARK_HEIGHT + BOUNTY_MARK_OUTLINE * 2.0)
	var plate := outer.grow(-BOUNTY_MARK_OUTLINE)
	Kit.fill_round(self, outer, Color(KitColors.OUTLINE, alpha), outer.size.y * 0.5)
	Kit.fill_round(self, plate, Color(BOUNTY_FILL, alpha), plate.size.y * 0.5)
	var center := Vector2(plate.position.x + BOUNTY_MARK_PAD + BOUNTY_COIN_RADIUS, left_middle.y)
	draw_circle(center, BOUNTY_COIN_RADIUS + 2.0, Color(KitColors.OUTLINE, alpha))
	draw_circle(center, BOUNTY_COIN_RADIUS, Color(BOUNTY_COIN_RIM, alpha))
	draw_circle(center, BOUNTY_COIN_RADIUS - 2.5, Color(BOUNTY_COIN, alpha))
	draw_rect(Rect2(center - Vector2(1.5, 3.5), Vector2(3.0, 7.0)), Color(BOUNTY_COIN_RIM, alpha))
	var baseline := left_middle.y + (font.get_ascent(BOUNTY_FONT_SIZE) - font.get_descent(BOUNTY_FONT_SIZE)) * 0.5
	draw_string(font, Vector2(center.x + BOUNTY_COIN_RADIUS + BOUNTY_COIN_GAP, baseline), BOUNTY_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1.0, BOUNTY_FONT_SIZE, Color(KitColors.OUTLINE, alpha))


## 以 center 為中心橫排畫一列色點。
func _draw_book_dots(center: Vector2, books: Array[SkillBook.Type]) -> void:
	var start_x := center.x - BOOK_DOT_SPACING * (books.size() - 1) * 0.5
	for i in books.size():
		var dot := Vector2(start_x + BOOK_DOT_SPACING * i, center.y)
		draw_circle(dot, BOOK_DOT_RADIUS + 2.5, KitColors.OUTLINE)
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
	draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, Kit.outline_for(font_size), Color(KitColors.OUTLINE, color.a))
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)


func _on_character_hit(
	victim: SlimeCharacter, attacker: SlimeCharacter, damage: int, _lethal: bool
) -> void:
	var own := victim == _player or attacker == _player
	_add_damage_text(victim, damage, KitColors.NUMBER, own)


func _on_zone_burned(victim: SlimeCharacter, damage: int) -> void:
	_add_damage_text(victim, damage, FlatPalette.ZONE_EDGE.lightened(0.3), victim == _player)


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
