class_name EdgeArrows
extends Control
## 大場地看不到全場時的指路：
##  - 畫面外的對手：螢幕邊緣一個小箭頭，用他的顏色、指著他。只留最近的 MAX_ARROWS 個。
##    箭頭沿著邊緣滑開，不會蓋到搖桿、按鈕、排名板、時間牌、場上的人與頭上的血條、名字，彼此也不重疊。
##  - 縮圈：自己在安全區（或已經預告的下一圈）外面、而最近的安全地點在畫面外時，自己身邊有一支往那裡指的箭頭。
## 掛在 GameHUD 底下，由 GameManager 建立。

const MAX_ARROWS := 4
## 樣子是新介面（Kit，2026-12-27 B 粗描邊卡通）：亮色的面、一圈深色粗描邊、底下露出一截厚度。
## 箭頭中心離螢幕邊（或瀏海）多遠、箭頭多大（從中心到尖端，像素）、描邊多粗、底下的厚度。
const EDGE_INSET := 34.0
const ARROW_SIZE := 17.0
const OUTLINE := Kit.BORDER
const DEPTH := 4.0
## 一個箭頭占的方塊邊長：跟別的東西至少隔開這麼多。
const ARROW_BOX := 44.0
## 離按鈕、搖桿和牌子再多留的空（像素）。
const HUD_GAP := 12.0
## 兩個箭頭之間再多留的空（像素）。
const ARROW_GAP := 8.0
## 被擋住時沿著邊緣一次挪多少（像素）。
const SLIDE_STEP := 16.0
## 縮圈箭頭：離自己多遠（像素）、多大；安全地點在圈內多深（公尺）；最近的安全地點離畫面邊多近就算看不到。
const ZONE_ARROW_DISTANCE := 92.0
const ZONE_ARROW_SIZE := 24.0
const ZONE_INSET := 1.0
const ZONE_VIEW_MARGIN := 40.0
## HUD 上沒有按鈕、但一樣不能蓋到的東西（節點名稱）：排名板、右上成績、技能書、時間下面的兩行字、歡呼條。
const BLOCKER_NAMES: Array[StringName] = [&"Ranking", &"Score", &"BookList", &"Notice", &"RespawnLabel", &"CareerHud", &"CrowdMeter"]

## 這一幀的對手箭頭：{ "character", "at": Vector2, "angle": float }。由近到遠。
var arrows: Array[Dictionary] = []
## 這一幀的縮圈箭頭往哪指（畫面方向，長度 1）；不用畫就是零向量。
var zone_direction := Vector2.ZERO

var _rig: CameraRig
var _camera: Camera3D
var _characters: Array[SlimeCharacter] = []
var _player: SlimeCharacter
var _zone: SafeZone
var _match: MatchManager
var _overlay: WorldOverlay
var _blockers: Array[Control] = []


func setup(gm: GameManager) -> void:
	_rig = gm.camera_rig
	_camera = _rig.camera
	_characters = gm.characters
	_player = gm.player
	_zone = gm.safe_zone
	_match = gm.match_manager
	_overlay = gm.hud.find_child("WorldOverlay", true, false) as WorldOverlay
	_blockers = _find_blockers(gm.hud)
	assert(_overlay != null and not _blockers.is_empty(), "EdgeArrows：HUD 上找不到血條層或按鈕")


func _ready() -> void:
	assert(_camera != null, "EdgeArrows 要先呼叫 setup() 再加進場景")
	name = "EdgeArrows"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 鏡頭與角色都動完才算，箭頭才不會慢一幀。
	process_priority = 20


func _process(_delta: float) -> void:
	arrows.clear()
	zone_direction = Vector2.ZERO
	if _match.is_running():
		_place_arrows()
		_aim_at_zone()
	queue_redraw()


func _draw() -> void:
	for arrow in arrows:
		var character: SlimeCharacter = arrow["character"]
		_draw_arrow(arrow["at"], arrow["angle"], ARROW_SIZE, character.body_color)
	if zone_direction != Vector2.ZERO:
		var at := _camera.unproject_position(_player.visual.middle_point()) + zone_direction * ZONE_ARROW_DISTANCE
		var color := KitColors.WHITE if _zone.is_inside(_player.global_position) else KitColors.face(KitColors.Tone.RED)
		_draw_arrow(at, zone_direction.angle(), ZONE_ARROW_SIZE, color)
		_draw_arrow(at - zone_direction * ZONE_ARROW_SIZE * 0.9, zone_direction.angle(), ZONE_ARROW_SIZE * 0.8, color)


## HUD 上不能蓋到的東西：搖桿與圓形按鈕（有 radius 或 base_radius 的）、一般按鈕、時間牌、BLOCKER_NAMES。
static func _find_blockers(hud: GameHUD) -> Array[Control]:
	var found: Array[Control] = [hud._timer_label]
	for node in hud.find_children("*", "Control", true, false):
		var control := node as Control
		if hud._result.is_ancestor_of(control):
			continue
		if "radius" in control or "base_radius" in control or control is TouchButton or control.name in BLOCKER_NAMES:
			found.append(control)
	return found


func _place_arrows() -> void:
	var view := get_viewport_rect()
	# 鏡頭跟著誰，就照誰量遠近（自己出局後鏡頭會改跟別人）。
	var viewer := _rig.target as SlimeCharacter
	if viewer == null:
		return
	var hidden: Array[SlimeCharacter] = []
	var taken: Array[Rect2] = []
	for control in _blockers:
		if control.is_visible_in_tree():
			taken.append(control.get_global_rect().grow(HUD_GAP))
	for character in _characters:
		# 身體藏著的人（圍攻還沒進場的）不指。
		if not character.is_alive() or not character.visual.visible:
			continue
		if _overlay.is_on_screen(character):
			taken.append(_overlay.tag_rect(character))
			# 跳起來的人名牌可能出了畫面、頭還在邊上，所以身體另外算一塊。
			taken.append(_overlay.body_rect(character))
		elif character != viewer:
			hidden.append(character)
	hidden.sort_custom(func(a: SlimeCharacter, b: SlimeCharacter) -> bool:
		return viewer.flat_distance_to(a.global_position) < viewer.flat_distance_to(b.global_position)
	)
	var frame := view.grow_individual(-SafeArea.left, -SafeArea.top, -SafeArea.right, -SafeArea.bottom).grow(-EDGE_INSET)
	for character in hidden.slice(0, MAX_ARROWS):
		var target := _camera.unproject_position(character.visual.middle_point())
		var at := free_edge_point(frame, target, taken)
		if at == Vector2.INF:
			continue
		taken.append(_box_at(at).grow(ARROW_GAP))
		arrows.append({"character": character, "at": at, "angle": (target - at).angle()})


## 從畫面中心往 target 看，跟 frame 邊緣的交點；被 taken 擋到就沿著邊緣往兩邊找最近的空位。整圈都滿了回傳 INF。
static func free_edge_point(frame: Rect2, target: Vector2, taken: Array[Rect2]) -> Vector2:
	var center := frame.get_center()
	var direction := target - center
	var half := frame.size * 0.5
	var scale_to_edge := minf(half.x / maxf(absf(direction.x), 0.001), half.y / maxf(absf(direction.y), 0.001))
	var start := _along_of(frame, center + direction * scale_to_edge)
	var length := (frame.size.x + frame.size.y) * 2.0
	for i in ceili(length / SLIDE_STEP):
		var shift := ceilf(i * 0.5) * SLIDE_STEP * (1.0 if i % 2 == 0 else -1.0)
		var at := _point_along(frame, fposmod(start + shift, length))
		var box := _box_at(at)
		var free := true
		for other in taken:
			if other.intersects(box):
				free = false
				break
		if free:
			return at
	return Vector2.INF


static func _box_at(at: Vector2) -> Rect2:
	return Rect2(at - Vector2.ONE * ARROW_BOX * 0.5, Vector2.ONE * ARROW_BOX)


## 邊緣上的一點換成「從左上角順時針走了多遠」。
static func _along_of(frame: Rect2, point: Vector2) -> float:
	var local := point - frame.position
	var size_ := frame.size
	if local.y <= 0.5:
		return local.x
	if local.x >= size_.x - 0.5:
		return size_.x + local.y
	if local.y >= size_.y - 0.5:
		return size_.x + size_.y + (size_.x - local.x)
	return size_.x * 2.0 + size_.y + (size_.y - local.y)


static func _point_along(frame: Rect2, along: float) -> Vector2:
	var size_ := frame.size
	if along < size_.x:
		return frame.position + Vector2(along, 0.0)
	along -= size_.x
	if along < size_.y:
		return frame.position + Vector2(size_.x, along)
	along -= size_.y
	if along < size_.x:
		return frame.position + Vector2(size_.x - along, size_.y)
	return frame.position + Vector2(0.0, size_.y - (along - size_.x))


func _aim_at_zone() -> void:
	if not _player.is_alive():
		return
	var here := _player.global_position
	var center := _zone.center
	var radius := _zone.radius
	if _zone.has_next:
		center = _zone.next_center
		radius = _zone.next_radius
	if ArenaBounds.oval_contains(center, radius, here):
		return
	var safe_point := ArenaBounds.oval_clamp(center, radius, here, ZONE_INSET)
	var on_screen := _camera.unproject_position(safe_point)
	if get_viewport_rect().grow(-ZONE_VIEW_MARGIN).has_point(on_screen):
		return
	zone_direction = (on_screen - _camera.unproject_position(here)).normalized()


## 一個箭頭：center 是中心、angle 是往哪指。內側帶一個缺口，看得出方向。
func _draw_arrow(center: Vector2, angle: float, arrow_size: float, color: Color) -> void:
	var points := PackedVector2Array()
	for corner: Vector2 in [Vector2(1.0, 0.0), Vector2(-0.8, 0.85), Vector2(-0.4, 0.0), Vector2(-0.8, -0.85)]:
		points.append(center + (corner * arrow_size).rotated(angle))
	var loop := points.duplicate()
	loop.append(points[0])
	loop.append(points[1])
	# 先畫往下錯開的一份深色（厚度），再畫描邊與面。
	var drop := Transform2D(0.0, Vector2(0.0, DEPTH))
	draw_polyline(drop * loop, KitColors.OUTLINE, OUTLINE * 2.0, true)
	draw_colored_polygon(drop * points, KitColors.OUTLINE)
	draw_polyline(loop, KitColors.OUTLINE, OUTLINE * 2.0, true)
	draw_colored_polygon(points, color)
