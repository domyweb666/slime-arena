class_name GameHUD
extends CanvasLayer
## 對戰中的畫面資訊。
## 上方：剩餘時間、勝利條件（11 殺或活到最後）、自己的擊殺與剩幾條命、血量、持有的技能書、所有人的排名（含命數與出局）。
## 下方：左移動搖桿、右跳斬搖桿（上面顯示 CD）、跳斬搖桿左下方的道具鈕、離開安全區的警告。
## 中間：擊殺／被擊殺／出局／撿到書／撿到道具／縮圈／不再復活的提示、復活倒數或出局觀戰。對戰結束後換成結算畫面。
## 道具鈕只在撿取模式有道具時出現（GameConfig.pickup_mode）。
## 右上角是暫停鈕（對戰進行中才有），排名欄排在它左邊。
## 有瀏海的手機照 SafeArea 往內讓，轉向後重擺一次（_apply_safe_area）。

signal restart_requested
signal home_requested
signal pause_requested

const JOYSTICK_SCENE := preload("res://scenes/ui/VirtualJoystick.tscn")
const RESULT_SCENE := preload("res://scenes/ui/GameResult.tscn")

## 兩支搖桿與道具鈕的位置比照荒野亂鬥（2026-12-19 多米）：中心在畫面寬、高的幾成；大小是畫面高的幾成。
## 移動搖桿在左下；跳斬搖桿在右邊、比移動搖桿高（拇指自然放的位置）；道具鈕在跳斬搖桿的左下方。
const MOVE_STICK_CENTER := Vector2(0.145, 0.77)
const AIM_STICK_CENTER := Vector2(0.845, 0.635)
const ITEM_BUTTON_CENTER := Vector2(0.72, 0.745)
## 搖桿底盤（外圈）半徑、移動搖桿中心鈕半徑、跳斬鈕半徑、道具鈕半徑。
const STICK_BASE_RADIUS_RATIO := 0.13
const MOVE_KNOB_RADIUS_RATIO := 0.058
const AIM_KNOB_RADIUS_RATIO := 0.07
const ITEM_BUTTON_RADIUS_RATIO := 0.065
const TOP_MARGIN := 18.0
const SIDE_MARGIN := 28.0
## 暫停鈕（圓的）多大、跟排名欄隔多遠。
const PAUSE_BUTTON_SIZE := 64.0
const PAUSE_BUTTON_GAP := 20.0
## 暫停圖示：兩條直線的寬、高、中間空多少。
const PAUSE_BAR_SIZE := Vector2(8.0, 26.0)
const PAUSE_BAR_GAP := 9.0
const BANNER_TIME := 1.4
const RESULT_DELAY := 1.2
const KILL_COLOR := Color(1.0, 0.86, 0.3)
const DEATH_COLOR := Color(1.0, 0.4, 0.35)
const HP_BAR_SIZE := Vector2(220.0, 16.0)
const ZONE_COLOR := Color(1.0, 0.55, 0.85)
const ZONE_SHRINK_TEXT := "安全區開始縮小"
## 預告下一圈時的提示，%d 是幾秒後開始縮。
const ZONE_ANNOUNCE_TEXT := "下一圈出現了（白線），%d 秒後開始縮，圈外直接死"
## 圈外即死，人只有在空中（跳斬、被擊飛）時才會在圈外活著：提醒他落地前要回到圈內。
const ZONE_WARNING_TEXT := "在圈外落地會直接死"
const ZONE_DEATH_TEXT := "掉在安全區外"
## 被打出圈死掉（算打飛他的人的擊殺）：%s 是對方名字。
const RING_OUT_KILL_TEXT := "把 %s 打出圈！"
const RING_OUT_DEATH_TEXT := "被 %s 打出圈"
## 掉進地洞（地板塌陷的坑）死掉：自己掉進去；被打進去的算打飛他的人的擊殺，%s 是對方名字。
const PIT_DEATH_TEXT := "掉進地洞"
const PIT_KILL_TEXT := "把 %s 打進地洞！"
const PIT_KILLED_TEXT := "被 %s 打進地洞"
## 勝利條件，%d 是目標殺數。
const GOAL_TEXT := "先拿 %d 殺，或活到最後"
## 到了不再復活的那一圈：那一刻縮圈也剛好開始，兩個提示合成一句（誰先發都一樣）。
const RESPAWN_CLOSED_TEXT := "安全區開始縮小，死了不再復活"
const SPECTATE_TEXT := "你出局了，觀戰中"
const OUT_COLOR := Color(0.6, 0.62, 0.68)
## 圈外警告離畫面底部多高（在兩支搖桿中間偏上）。
const ZONE_WARNING_BOTTOM := 150.0
const ZONE_WARNING_HEIGHT := 44.0
## 文字左邊的小圖示。字照舊是 Label（自動測試靠名字和文字找它們），圖示是掛在 Label 底下的 TextureRect。
const KILL_ICON_PATH := "ui/icon_kill.png"
const CROWN_ICON_PATH := "ui/icon_crown.png"
const OUT_ICON_PATH := "ui/icon_out.png"
const ZONE_ICON_PATH := "ui/icon_zone.png"
## 圖示邊長，大約跟那一行的字一樣高。
const KILLS_ICON_SIZE := 36.0
const BOOK_ICON_SIZE := 26.0
const RANK_ICON_SIZE := 26.0
const ZONE_ICON_SIZE := 34.0
## 圖示跟字之間留的空隙（字有 8 的描邊，往外吃 4，所以要比 4 大）。
const ICON_GAP := 6.0
## 排名欄每一行字左邊的頭像（圖由 GameResult.avatar_of 挑），比 24 的字略大。
const RANK_AVATAR_SIZE := 28.0

## 橫幅底板：紫色緞帶加金邊，左右兩端是捲起來的緞帶尾巴和星星，中間是素色長條。
## 用三宮格橫向撐開：兩端照原樣畫，只拉中間，所以底板寬度跟著字變。
const BANNER_TEXTURE_PATH := "ui/banner.png"
## 原圖 768x124：兩端各切 110（緞帶尾巴加底板圓角），高度照原圖不切（橫幅高度直接用圖的高度，像素版的圖高可以不一樣）。
const BANNER_SLICE_X := 110.0
## 字離底板左右外緣多遠：讓字落在金邊裡面，不壓到兩端的緞帶。
const BANNER_PAD_X := 112.0
## 上下留白：底板下緣有緞帶摺邊，紫色區域偏上，所以下面多留一點，字看起來才在正中間。
const BANNER_PAD_TOP := 14.0
const BANNER_PAD_BOTTOM := 24.0
## 橫幅上緣離畫面頂端多高（在時間和勝利條件下面）。
const BANNER_TOP := 118.0
const BANNER_FONT_SIZE := 56
## 字太長、底板會超出畫面時，字縮小到放得下，最小不低於這個。
const BANNER_MIN_FONT_SIZE := 32

var move_stick: TouchStick
var aim_stick: TouchStick
var item_button: ItemButton
var pause_button: TouchButton

var _cfg: GameConfig
var _match: MatchManager
var _respawn: RespawnManager
var _player: SlimeCharacter
var _zone: SafeZone
var _root: Control
## 上方資訊的外框：四邊已經讓開瀏海。
var _safe: Control
var _top_center: Control
var _overlay: WorldOverlay
var _timer_label: Label
var _kills_label: Label
var _hp_fill: ColorRect
var _book_labels: Array[Label] = []
var _book_icons: Array[TextureRect] = []
var _rank_labels: Array[Label] = []
var _rank_icons: Array[TextureRect] = []
var _rank_avatars: Array[TextureRect] = []
var _banner: Label
var _respawn_label: Label
var _zone_warning: Label
var _zone_icon: TextureRect
var _result: GameResult
var _banner_tween: Tween


func _ready() -> void:
	_cfg = Cfg.data
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_overlay = WorldOverlay.new()
	_overlay.name = "WorldOverlay"
	_root.add_child(_overlay)

	_safe = Control.new()
	_safe.name = "Safe"
	_safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_safe)

	_build_top_center()
	_build_top_left()
	_build_top_right()
	_build_center()
	_build_sticks()
	_build_pause_button()
	_apply_safe_area()
	SafeArea.changed.connect(_apply_safe_area)

	_result = RESULT_SCENE.instantiate() as GameResult
	_result.restart_requested.connect(func() -> void: restart_requested.emit())
	_result.home_requested.connect(func() -> void: home_requested.emit())
	_root.add_child(_result)


## 由 GameManager 在所有東西建好之後呼叫。
func setup(
	match_manager: MatchManager,
	respawn_manager: RespawnManager,
	player: SlimeCharacter,
	characters: Array[SlimeCharacter],
	camera: Camera3D,
	safe_zone: SafeZone,
	stealth: StealthSystem,
) -> void:
	_match = match_manager
	_respawn = respawn_manager
	_player = player
	_zone = safe_zone
	_overlay.setup(camera, characters, player, stealth)
	_match.match_ended.connect(_on_match_ended)
	_zone.shrink_started.connect(_on_zone_shrink_started)
	_zone.next_zone_announced.connect(_on_next_zone_announced)
	_match.death_resolved.connect(_on_death_resolved)
	_match.respawn_closed.connect(_on_respawn_closed)
	GameEvents.book_acquired.connect(_on_book_acquired)
	GameEvents.item_acquired.connect(_on_item_acquired)
	GameEvents.bomb_damaged.connect(_on_bomb_damaged)


func _process(_delta: float) -> void:
	if _match == null:
		return
	pause_button.visible = _match.is_running()
	_update_timer()
	_update_player_info()
	_update_ranking()
	_update_cooldown()
	_update_item_button()
	_update_respawn()
	_update_zone_warning()
	_update_finisher()
	_update_one_hit_bar()


func _update_timer() -> void:
	if _match.state == MatchManager.State.SUDDEN_DEATH:
		_timer_label.text = SUDDEN_DEATH_TIMER_TEXT
		return
	var seconds := ceili(_match.time_left)
	@warning_ignore("integer_division")
	_timer_label.text = "%d:%02d" % [seconds / 60, seconds % 60]


func _update_player_info() -> void:
	var life_text := "剩 %d 條命" % _match.lives_left(_player)
	if _match.is_eliminated(_player):
		life_text = "出局"
	elif not _match.respawn_open():
		life_text = "不能再復活"
	_kills_label.text = "擊殺 %d / %d｜%s" % [_player.kills, _cfg.kill_target, life_text]
	_hp_fill.size.x = HP_BAR_SIZE.x * _player.health.ratio()
	var books := _player.inventory.list()
	for i in _book_labels.size():
		var label := _book_labels[i]
		label.visible = i < books.size()
		if not label.visible:
			continue
		label.text = SkillBook.display_name(books[i])
		label.add_theme_color_override(&"font_color", SkillBook.color(books[i]))
		_book_icons[i].texture = SkillBook.icon(books[i])


func _update_ranking() -> void:
	var ranking := _match.get_ranking()
	for i in _rank_labels.size():
		var label := _rank_labels[i]
		label.visible = i < ranking.size()
		if not label.visible:
			continue
		var character := ranking[i]
		var icon := _rank_icons[i]
		var out := _match.is_eliminated(character)
		if out:
			label.text = "%d. %s　%d　出局" % [i + 1, character.display_name, character.kills]
			label.add_theme_color_override(&"font_color", OUT_COLOR)
		else:
			label.text = "%d. %s　%d　♥%d" % [i + 1, character.display_name, character.kills, _match.lives_left(character)]
			label.add_theme_color_override(&"font_color", character.body_color.lerp(Color.WHITE, 0.35))
		# 由右往左排：字、頭像（緊貼字）、皇冠或骷髏（在頭像左邊）。對不到頭像的就不畫，圖示直接貼字。
		var icon_right := _text_left(label) - ICON_GAP
		var avatar := _rank_avatars[i]
		var face := GameResult.avatar_of(character)
		if face != null:
			_place_icon(avatar, icon_right, face)
			icon_right -= RANK_AVATAR_SIZE + ICON_GAP
		else:
			avatar.hide()
		# 出局的人掛骷髏；第一名頭上戴皇冠，大家都還沒殺人時不算誰領先，不戴。
		if out:
			_place_icon(icon, icon_right, Art.tex(OUT_ICON_PATH))
		elif i == 0 and character.kills > 0:
			_place_icon(icon, icon_right, Art.tex(CROWN_ICON_PATH))
		else:
			icon.hide()


func _update_cooldown() -> void:
	var slash := _player.slash
	# 手上有免冷卻的額外出手（二段、連鎖）時，搖桿直接顯示可用。
	var waiting := 0.0 if slash.has_followup() else slash.cooldown_left
	aim_stick.cooldown_seconds = waiting
	aim_stick.cooldown_ratio = waiting / _cfg.slash_cooldown


## 道具鈕：模式沒有道具或對戰結束就收起來；有道具時顯示是哪一個。
func _update_item_button() -> void:
	item_button.visible = _cfg.items_enabled() and _match.is_running()
	if not item_button.visible:
		item_button.release_touch()
	item_button.item_type = _player.items.held


func _update_respawn() -> void:
	if _match.is_eliminated(_player):
		_respawn_label.visible = _match.is_running()
		_respawn_label.text = SPECTATE_TEXT
		return
	var waiting := _respawn.time_until_respawn(_player)
	_respawn_label.visible = waiting > 0.0 and _match.is_running()
	if _respawn_label.visible:
		_respawn_label.text = "%.1f 秒後復活" % waiting


## 玩家活著在圈外的期間（圈外即死，所以只會是人在空中的時候），一直顯示警告。
func _update_zone_warning() -> void:
	_zone_warning.visible = (
		_match.is_running() and _player.is_alive() and not _zone.is_inside(_player.global_position)
	)
	if _zone_warning.visible:
		# 字置中、寬度跟著畫面變，所以每次顯示時重新對齊圖示。
		_show_icon_before_text(_zone_warning, _zone_icon, Art.tex(ZONE_ICON_PATH))


func _on_death_resolved(victim: SlimeCharacter, killer: SlimeCharacter, eliminated: bool) -> void:
	# 出局時在後面補一句，讓大家知道場上還剩幾個人。
	var out_text := ""
	if eliminated:
		out_text = "，出局" if victim == _player else "，%s 出局，剩 %d 人" % [victim.display_name, _match.survivors().size()]
	var ring_out := victim.zone_death and killer != null
	var pit_kill := victim.pit_death and killer != null
	if killer == _player:
		var kill_text := "擊殺 %s！"
		if ring_out:
			kill_text = RING_OUT_KILL_TEXT
		elif pit_kill:
			kill_text = PIT_KILL_TEXT
		_show_banner(kill_text % victim.display_name + out_text.trim_prefix("，"), KILL_COLOR)
	elif victim == _player and killer != null:
		var death_text := "被 %s 擊殺"
		if ring_out:
			death_text = RING_OUT_DEATH_TEXT
		elif pit_kill:
			death_text = PIT_KILLED_TEXT
		_show_banner(death_text % killer.display_name + out_text, DEATH_COLOR)
	elif victim == _player and victim == _bomb_victim:
		_show_banner(BOMB_DEATH_TEXT + out_text, DEATH_COLOR)
	elif victim == _player and victim.pit_death:
		# 沒有擊殺者：是自己掉進地洞。
		_show_banner(PIT_DEATH_TEXT + out_text, DEATH_COLOR)
	elif victim == _player:
		# 沒有擊殺者：是自己掉在安全區外。
		_show_banner(ZONE_DEATH_TEXT + out_text, DEATH_COLOR)
	elif eliminated:
		var how := ""
		if ring_out:
			how = RING_OUT_DEATH_TEXT % killer.display_name + "，"
		elif pit_kill:
			how = PIT_KILLED_TEXT % killer.display_name + "，"
		_show_banner("%s %s出局，剩 %d 人" % [victim.display_name, how, _match.survivors().size()], OUT_COLOR.lightened(0.3))


func _on_book_acquired(character: SlimeCharacter, book_type: int) -> void:
	if character != _player:
		return
	var type := book_type as SkillBook.Type
	_show_banner(
		"取得 %s：%s" % [SkillBook.display_name(type), SkillBook.description(type)],
		SkillBook.color(type),
	)


## 玩家撿到道具：橫幅寫是什麼，道具鈕跳一下。
func _on_item_acquired(character: SlimeCharacter, item_type: int) -> void:
	if character != _player:
		return
	var type := item_type as PowerItem.Type
	_show_banner(
		"取得 %s：%s" % [PowerItem.display_name(type), PowerItem.description(type)],
		PowerItem.color(type),
	)
	item_button.pop()


func _on_zone_shrink_started() -> void:
	if not _match.respawn_open():
		_show_banner(RESPAWN_CLOSED_TEXT, DEATH_COLOR)
		return
	_show_banner(ZONE_SHRINK_TEXT, ZONE_COLOR)


func _on_next_zone_announced(seconds: float) -> void:
	_show_banner(ZONE_ANNOUNCE_TEXT % roundi(seconds), Color.WHITE)


func _on_respawn_closed() -> void:
	_show_banner(RESPAWN_CLOSED_TEXT, DEATH_COLOR)


## 放掉手上壓著的搖桿與道具鈕（暫停、對戰結束時）：停住的期間收不到「手指放開」，不放掉會卡在那個方向。
## 不算放開搖桿，所以不會跳出去。恢復後要重新按一次才會動。
func release_touches() -> void:
	move_stick.release_touch()
	aim_stick.release_touch()
	item_button.release_touch()


func _on_match_ended(winner: SlimeCharacter) -> void:
	release_touches()
	move_stick.hide()
	aim_stick.hide()
	# 用真實時間等一下再跳結算，讓最後一擊的演出播完。決勝特寫已經播完了，就直接跳。
	# 用掛在自己身上的 tween 等，不用 await：這段時間場景被換掉的話它跟著消失，不會醒來報錯。
	if _match.ended_by_finale:
		_show_result(winner)
		return
	var wait := create_tween().set_ignore_time_scale(true)
	wait.tween_interval(RESULT_DELAY)
	wait.tween_callback(_show_result.bind(winner))


func _show_result(winner: SlimeCharacter) -> void:
	_result.show_result(winner, _match.get_ranking())


## 畫面中上方跳一行大字（墊著緞帶底板）：先放大彈一下，停一會再淡出。
func _show_banner(text: String, color: Color) -> void:
	if _banner_tween != null:
		_banner_tween.kill()
	_banner.text = text
	_banner.add_theme_color_override(&"font_color", color)
	_fit_banner()
	_banner.scale = Vector2.ONE * 1.6
	_banner.modulate.a = 1.0
	_banner.show()
	_banner_tween = create_tween()
	_banner_tween.tween_property(_banner, ^"scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tween.tween_interval(BANNER_TIME)
	_banner_tween.tween_property(_banner, ^"modulate:a", 0.0, 0.3)
	_banner_tween.tween_callback(_banner.hide)


## 橫幅底板跟著字的長度縮放、左右置中；字長到底板會超出畫面時，把字縮小到放得下。
func _fit_banner() -> void:
	var font := _banner.get_theme_font(&"font")
	var pad := BANNER_PAD_X * 2.0
	var room := _safe.size.x - pad
	var text_width := font.get_string_size(_banner.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, BANNER_FONT_SIZE).x
	var font_size := BANNER_FONT_SIZE
	if text_width > room:
		font_size = maxi(BANNER_MIN_FONT_SIZE, floori(BANNER_FONT_SIZE * room / text_width))
	_banner.add_theme_font_size_override(&"font_size", font_size)
	# 大小直接用最小尺寸算，不等下一幀排版，彈出的縮放中心才會落在底板正中間。
	var banner_size := _banner.get_combined_minimum_size()
	_banner.offset_left = -banner_size.x * 0.5
	_banner.offset_right = banner_size.x * 0.5
	_banner.offset_top = SafeArea.top + BANNER_TOP
	_banner.offset_bottom = SafeArea.top + BANNER_TOP + banner_size.y
	_banner.pivot_offset = banner_size * 0.5


func _build_top_center() -> void:
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", -4)
	_root.add_child(column)
	_top_center = column
	_timer_label = _make_label(52, Color.WHITE)
	_timer_label.text = "3:00"
	column.add_child(_timer_label)
	var goal := _make_label(20, Color(0.9, 0.92, 1.0))
	goal.text = GOAL_TEXT % _cfg.kill_target
	column.add_child(goal)


func _build_top_left() -> void:
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 6)
	_safe.add_child(column)
	_kills_label = _make_label(34, KILL_COLOR)
	_kills_label.name = "KillsLabel"
	_kills_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	column.add_child(_kills_label)
	_add_left_icon(_kills_label, Art.tex(KILL_ICON_PATH), KILLS_ICON_SIZE)

	var hp_back := ColorRect.new()
	hp_back.color = Color(0.05, 0.05, 0.08, 0.85)
	hp_back.custom_minimum_size = HP_BAR_SIZE
	column.add_child(hp_back)
	_hp_fill = ColorRect.new()
	_hp_fill.color = WorldOverlay.PLAYER_BAR_COLOR
	_hp_fill.size = HP_BAR_SIZE
	hp_back.add_child(_hp_fill)

	# 血條下方：自己持有的技能書，一本一行，用書的顏色，左邊是那本書的小圖示。
	var book_list := VBoxContainer.new()
	book_list.name = "BookList"
	book_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	book_list.add_theme_constant_override(&"separation", -2)
	column.add_child(book_list)
	for i in SkillBook.all_types().size():
		var label := _make_label(22, Color.WHITE)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.hide()
		book_list.add_child(label)
		_book_labels.append(label)
		_book_icons.append(_add_left_icon(label, null, BOOK_ICON_SIZE))


func _build_top_right() -> void:
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	column.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	# 最右邊讓給暫停鈕。
	column.position.x = -PAUSE_BUTTON_SIZE - PAUSE_BUTTON_GAP
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 0)
	_safe.add_child(column)
	for i in _cfg.ai_count + 1:
		var label := _make_label(24, Color.WHITE)
		label.name = "Rank%d" % (i + 1)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		column.add_child(label)
		_rank_labels.append(label)
		# 頭像緊貼在字的左邊，第一名的皇冠、出局的骷髏再畫在頭像左邊（字靠右、長度會變，位置每幀算）。
		_rank_avatars.append(_make_icon(label, RANK_AVATAR_SIZE))
		_rank_icons.append(_make_icon(label, RANK_ICON_SIZE))


func _build_center() -> void:
	# 橫幅：錨點釘在畫面上緣正中間，寬度在 _fit_banner 跟著字算（兩邊一起長，保持置中）。
	_banner = _make_label(BANNER_FONT_SIZE, Color.WHITE)
	_banner.name = "Banner"
	_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner.custom_minimum_size.y = Art.tex(BANNER_TEXTURE_PATH).get_height()
	_banner.add_theme_stylebox_override(&"normal", _make_banner_style())
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.hide()
	_root.add_child(_banner)

	_respawn_label = _make_label(32, Color.WHITE)
	_respawn_label.name = "RespawnLabel"
	_respawn_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_respawn_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_respawn_label.hide()
	_root.add_child(_respawn_label)

	_zone_warning = _make_label(30, ZONE_COLOR)
	_zone_warning.name = "ZoneWarning"
	_zone_warning.text = ZONE_WARNING_TEXT
	_zone_warning.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_zone_warning.hide()
	_root.add_child(_zone_warning)
	_zone_warning.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_zone_warning.offset_left = 0.0
	_zone_warning.offset_right = 0.0
	_zone_warning.offset_top = -ZONE_WARNING_BOTTOM - ZONE_WARNING_HEIGHT
	_zone_warning.offset_bottom = -ZONE_WARNING_BOTTOM
	_zone_icon = _make_icon(_zone_warning, ZONE_ICON_SIZE)


func _build_sticks() -> void:
	# 大小照畫面高度算（專案的縮放模式是 canvas_items＋expand，手機橫向時這個高度固定是 720）。
	var screen_height := get_viewport().get_visible_rect().size.y
	var base_radius := screen_height * STICK_BASE_RADIUS_RATIO
	move_stick = JOYSTICK_SCENE.instantiate() as TouchStick
	move_stick.name = "MoveStick"
	move_stick.base_radius = base_radius
	move_stick.knob_radius = screen_height * MOVE_KNOB_RADIUS_RATIO
	_root.add_child(move_stick)
	# 浮動搖桿：左半邊螢幕按哪裡，移動搖桿就在哪裡；右半邊是跳斬。
	move_stick.float_from = 0.0
	move_stick.float_to = 0.5
	move_stick.follow_finger = true

	aim_stick = JOYSTICK_SCENE.instantiate() as TouchStick
	aim_stick.name = "AimStick"
	aim_stick.accent = Color(1.0, 0.8, 0.3)
	aim_stick.caption = "跳斬"
	aim_stick.jump_knob = true
	aim_stick.base_radius = base_radius
	aim_stick.knob_radius = screen_height * AIM_KNOB_RADIUS_RATIO
	_root.add_child(aim_stick)

	# 道具鈕在跳斬搖桿的觸控範圍裡，靠 aim_stick.excluded 讓兩邊不會搶同一根手指。
	item_button = ItemButton.new()
	item_button.name = "ItemButton"
	item_button.radius = screen_height * ITEM_BUTTON_RADIUS_RATIO
	_root.add_child(item_button)
	item_button.visible = _cfg.items_enabled()
	aim_stick.float_from = 0.5
	aim_stick.float_to = 1.0
	aim_stick.excluded = [item_button]


## 右上角的暫停鈕：深色圓底、兩條直線，長相跟道具空框同一套。
func _build_pause_button() -> void:
	pause_button = TouchButton.create("", TouchButton.Look.BARE, Vector2.ONE * PAUSE_BUTTON_SIZE, 24)
	pause_button.name = "PauseButton"
	pause_button.draw.connect(_draw_pause_button)
	pause_button.pressed.connect(func() -> void: pause_requested.emit())
	_safe.add_child(pause_button)
	pause_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pause_button.offset_left = -PAUSE_BUTTON_SIZE
	pause_button.offset_right = 0.0
	pause_button.offset_top = 0.0
	pause_button.offset_bottom = PAUSE_BUTTON_SIZE


func _draw_pause_button() -> void:
	var center := pause_button.size * 0.5
	var radius := PAUSE_BUTTON_SIZE * 0.5
	pause_button.draw_circle(center, radius, FlatPalette.INK, true, -1.0, true)
	pause_button.draw_circle(center, radius - 3.0, FlatPalette.WALL, true, -1.0, true)
	for side: float in [-1.0, 1.0]:
		var bar_center := center + Vector2(side * (PAUSE_BAR_GAP + PAUSE_BAR_SIZE.x) * 0.5, 0.0)
		pause_button.draw_rect(Rect2(bar_center - PAUSE_BAR_SIZE * 0.5, PAUSE_BAR_SIZE), FlatPalette.INK)


## 照現在的安全區把貼邊的東西重擺一次（開場、視窗大小變、手機轉向）。
func _apply_safe_area() -> void:
	SafeArea.inset(_safe, Vector2(SIDE_MARGIN, TOP_MARGIN))
	_top_center.offset_top = SafeArea.margin_top(TOP_MARGIN)
	_place_centered(move_stick, MOVE_STICK_CENTER, move_stick.base_radius)
	# 跳斬搖桿被推開多少，道具鈕就跟著挪多少，兩顆的相對位置不變、不會疊在一起。
	var aim_push := _place_centered(aim_stick, AIM_STICK_CENTER, aim_stick.base_radius)
	_place_centered(item_button, ITEM_BUTTON_CENTER, item_button.radius, aim_push)
	if _finisher_label != null:
		_place_finisher_label()


## 把已經在樹裡的圓形控制項放到畫面的 center_ratio（寬、高的幾成）：錨點釘在那一點，四邊各往外 radius。
## 用比例錨點，不同解析度、不同長寬比都在同一個相對位置；會被瀏海或 Home 橫條擋到才往內推。
## shift 是先挪多少再看擋不擋得到；回傳最後總共挪了多少。
func _place_centered(control: Control, center_ratio: Vector2, radius: float, shift := Vector2.ZERO) -> Vector2:
	control.anchor_left = center_ratio.x
	control.anchor_right = center_ratio.x
	control.anchor_top = center_ratio.y
	control.anchor_bottom = center_ratio.y
	var wanted := SafeArea.canvas_size * center_ratio
	var push := SafeArea.keep_circle_inside(wanted + shift, radius) - wanted
	control.offset_left = push.x - radius
	control.offset_right = push.x + radius
	control.offset_top = push.y - radius
	control.offset_bottom = push.y + radius
	return push


## 在 label 底下掛一個上下置中的小圖示（還沒決定左右位置，先藏起來）。
func _make_icon(label: Label, icon_size: float) -> TextureRect:
	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.anchor_top = 0.5
	icon.anchor_bottom = 0.5
	icon.offset_top = -icon_size * 0.5
	icon.offset_bottom = icon_size * 0.5
	icon.offset_right = icon_size
	icon.hide()
	label.add_child(icon)
	return icon


## 靠左對齊的 label：圖示固定貼在最左邊，字往右讓出圖示的寬度。
func _add_left_icon(label: Label, texture: Texture2D, icon_size: float) -> TextureRect:
	var icon := _make_icon(label, icon_size)
	icon.texture = texture
	icon.show()
	var margin := StyleBoxEmpty.new()
	margin.content_margin_left = icon_size + ICON_GAP
	label.add_theme_stylebox_override(&"normal", margin)
	return icon


## 置中或靠右對齊的 label：量出字的左緣，把圖示放在它左邊。
func _show_icon_before_text(label: Label, icon: TextureRect, texture: Texture2D) -> void:
	_place_icon(icon, _text_left(label) - ICON_GAP, texture)


## 置中或靠右對齊的 label，字的左緣在 label 裡的 x。
func _text_left(label: Label) -> float:
	var font := label.get_theme_font(&"font")
	var font_size := label.get_theme_font_size(&"font_size")
	var text_width := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
	if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		return (label.size.x - text_width) * 0.5
	return label.size.x - text_width


## 把 _make_icon 做的圖示放到右緣在 right 的位置（label 裡的 x），換上圖、顯示出來。
func _place_icon(icon: TextureRect, right: float, texture: Texture2D) -> void:
	var icon_size := icon.offset_bottom - icon.offset_top
	icon.offset_left = right - icon_size
	icon.offset_right = right
	icon.texture = texture
	icon.show()


func _make_banner_style() -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = Art.tex(BANNER_TEXTURE_PATH)
	style.texture_margin_left = BANNER_SLICE_X
	style.texture_margin_right = BANNER_SLICE_X
	# 中間是素色長條，拉長不會變形；上下不切，高度維持原圖。
	style.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	style.content_margin_left = BANNER_PAD_X
	style.content_margin_right = BANNER_PAD_X
	style.content_margin_top = BANNER_PAD_TOP
	style.content_margin_bottom = BANNER_PAD_BOTTOM
	return style


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_constant_override(&"outline_size", 8)
	label.add_theme_color_override(&"font_outline_color", Color(0.05, 0.05, 0.08))
	return label


# ---------- 必殺球與三連斬 ----------

## 必殺球要出現時的提示。
const ORB_WARNING_TEXT := "必殺球要出現了"
## 玩家打破必殺球、別人打破必殺球（%s 是名字）時的提示。
const FINISHER_GAINED_TEXT := "取得必殺：三連斬！"
const FINISHER_OTHER_TEXT := "%s 拿到必殺：三連斬"
## 跳斬搖桿上方的三連斬狀態：剩幾斬、剩幾秒。
const FINISHER_STATUS_TEXT := "三連斬　剩 %d 斬｜%.1f 秒"
## 狀態字的底邊離跳斬搖桿上緣多高、字多大。
const FINISHER_LABEL_GAP := 14.0
const FINISHER_LABEL_HEIGHT := 40.0
const FINISHER_FONT_SIZE := 28
## 卡通模式的提示色（粉紅）；平塗模式用色票 PINK、狀態字用 AMBER。
const ORB_CARTOON_COLOR := Color(1.0, 0.55, 0.88)
const FINISHER_CARTOON_COLOR := Color(1.0, 0.85, 0.3)

var _finisher_label: Label


## 由 GameManager 在 setup() 之後呼叫：接上必殺球的提示，建三連斬狀態字。
func setup_finisher(director: FinisherOrbDirector) -> void:
	director.orb_warned.connect(func(_point: Vector3) -> void: _show_banner(ORB_WARNING_TEXT, _orb_color()))
	director.orb_broken.connect(_on_orb_broken)
	_finisher_label = _make_label(FINISHER_FONT_SIZE, _finisher_color())
	_finisher_label.name = "FinisherLabel"
	_finisher_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_finisher_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_finisher_label.hide()
	_root.add_child(_finisher_label)
	_place_finisher_label()


func _place_finisher_label() -> void:
	# 右緣貼畫面右邊、上下釘在跳斬搖桿中心那一條線，再往上移到搖桿上緣。
	_finisher_label.anchor_left = 1.0
	_finisher_label.anchor_right = 1.0
	_finisher_label.anchor_top = AIM_STICK_CENTER.y
	_finisher_label.anchor_bottom = AIM_STICK_CENTER.y
	var stick_top := -aim_stick.custom_minimum_size.y * 0.5
	var side := SafeArea.margin_right(SIDE_MARGIN)
	_finisher_label.offset_right = -side
	_finisher_label.offset_left = -side - aim_stick.custom_minimum_size.x * 2.0
	_finisher_label.offset_bottom = stick_top - FINISHER_LABEL_GAP
	_finisher_label.offset_top = stick_top - FINISHER_LABEL_GAP - FINISHER_LABEL_HEIGHT


## 玩家有三連斬：搖桿上方寫剩幾斬、剩幾秒，跳斬搖桿顯示可用（三連斬不看冷卻）。
func _update_finisher() -> void:
	if _finisher_label == null:
		return
	var finisher := _player.slash.finisher
	_finisher_label.visible = finisher.is_active() and _match.is_running()
	if not _finisher_label.visible:
		return
	_finisher_label.text = FINISHER_STATUS_TEXT % [finisher.strikes_left, finisher.time_left]
	aim_stick.cooldown_seconds = 0.0
	aim_stick.cooldown_ratio = 0.0


func _on_orb_broken(_orb: FinisherOrb, breaker: SlimeCharacter) -> void:
	if breaker == null:
		return
	if breaker == _player:
		_show_banner(FINISHER_GAINED_TEXT, _finisher_color())
		return
	_show_banner(FINISHER_OTHER_TEXT % breaker.display_name, _orb_color())


func _orb_color() -> Color:
	return FlatPalette.PINK if Art.is_flat() else ORB_CARTOON_COLOR


func _finisher_color() -> Color:
	return FlatPalette.AMBER if Art.is_flat() else FINISHER_CARTOON_COLOR


# ---------- 突然死亡 ----------

## 玩家被炸彈炸倒時的提示。
const BOMB_DEATH_TEXT := "被炸彈炸倒"
## 突然死亡時計時器的位置寫這個（時間已經停在 0）。
const SUDDEN_DEATH_TIMER_TEXT := "突然死亡"
## 一擊就倒時，左上血條右邊寫的字、字多大、離血條多遠。
const ONE_HIT_TEXT := "一擊就倒"
const ONE_HIT_FONT_SIZE := 22
const ONE_HIT_GAP := 10.0

var _one_hit_label: Label
## 最近一個被炸彈炸到的人（炸彈先發 bomb_damaged 才死，死亡提示用它分辨是被炸死還是被圈扣死）。
var _bomb_victim: SlimeCharacter


## 突然死亡（血變成一擊就倒）：左上血條留一小段看得到、顏色閃奶油白，右邊寫「一擊就倒」。
## 字第一次用到才建（掛在血條底板上）。
func _update_one_hit_bar() -> void:
	var one_hit := _player.health.one_hit and _player.is_alive()
	if _one_hit_label == null:
		if not one_hit:
			return
		_one_hit_label = _make_label(ONE_HIT_FONT_SIZE, FlatPalette.FX_RED)
		_one_hit_label.name = "OneHitLabel"
		_one_hit_label.text = ONE_HIT_TEXT
		_one_hit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_one_hit_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_one_hit_label.position = Vector2(HP_BAR_SIZE.x + ONE_HIT_GAP, (HP_BAR_SIZE.y - ONE_HIT_FONT_SIZE * 1.5) * 0.5)
		_hp_fill.get_parent().add_child(_one_hit_label)
	_one_hit_label.visible = one_hit and _match.is_running()
	if not one_hit:
		_hp_fill.color = WorldOverlay.PLAYER_BAR_COLOR
		return
	_hp_fill.size.x = maxf(_hp_fill.size.x, HP_BAR_SIZE.x * HealthComponent.ONE_HIT_BAR_RATIO)
	_hp_fill.color = WorldOverlay.PLAYER_BAR_COLOR.lerp(FlatPalette.CREAM, HealthComponent.one_hit_blink())


func _on_bomb_damaged(victim: SlimeCharacter, _damage: int) -> void:
	_bomb_victim = victim


# ---------- 頒獎台 ----------

## 由 GameManager 在 setup() 之後呼叫：結算頒獎台要問命數（MatchManager）與整場統計（趣味獎）。
func setup_podium(stats: MatchStats) -> void:
	_result.setup(_match, stats)

