class_name GameHUD
extends CanvasLayer
## 對戰中的畫面資訊。
## 中上剩餘時間與下面一行小字，右上「還剩 N 人」與暫停鈕。血量只看頭上的血條。
## 2026-12-25 改成一條命、活到最後一個贏：左上的擊殺排名板、右上自己的擊殺與命都還在更新但不顯示
## （排名板照擊殺排，不再代表誰領先；測試的多命模式還會讀它們）。
## 下方：左移動搖桿、右跳斬搖桿（上面顯示 CD，再上面一排是持有的技能書）、跳斬搖桿左下方的道具鈕。
## 對戰結束後換成結算畫面。
## 樣子是新介面（Kit，2026-12-27 多米選的 B 粗描邊卡通，樣張 .uiux/介面重做-2026-12-27/B-戰鬥.png）：
## 時間是從畫面上緣垂下來的深藍牌子，「還剩 N 人」是紅牌子加黃色大數字，暫停鈕是白色方鈕，
## 搖桿頭是藍色圓鈕、跳斬是黃色大圓鈕，最下面那行提示是深色小牌白字。顏色在 KitColors。
## 畫面中間不放任何字（2026-12-22 多米：不要出現干擾對戰的畫面提示）：以前的緞帶大橫幅與圈外警告都拿掉了。
## 擊殺看右上的數字與特效；開場的勝利條件、縮圈、不再復活、必殺球、撿到的東西有什麼用，
## 寫在時間下面那一行小字，死掉等復活時也寫在那裡。
## 道具鈕只在撿取模式有道具時出現（GameConfig.pickup_mode）。
## 右上角是暫停鈕（對戰進行中才有），自己的成績排在它左邊。
## 有瀏海的手機照 SafeArea 往內讓，轉向後重擺一次（_apply_safe_area）。
## 「打進羅馬」左上多一列小圖：這一趟帶著的牌與強化（HandStrip.row，2026-12-28）；名字與說明在暫停選單。舊模式沒有。
## 「打進羅馬」打完不跳結算，直接回路線圖那邊；只有打贏頭目站（每一大關的最後一步）先放場上慶祝（GameResult），按「繼續」才回去。

signal restart_requested
signal home_requested
## 聯賽的結算：回聯賽畫面（贏了是去選卡）。
signal league_requested
## 「打進羅馬」打完一場，要回路線圖那邊。
signal run_requested
signal pause_requested

const JOYSTICK_SCENE := preload("res://scenes/ui/VirtualJoystick.tscn")
const HandStrip := preload("res://scripts/ui/hand_strip.gd")
const RESULT_SCENE := preload("res://scenes/ui/GameResult.tscn")

## 兩支搖桿與道具鈕的位置比照荒野亂鬥（2026-12-19 多米）：中心在畫面寬、高的幾成；大小是畫面高的幾成。
## 移動搖桿在左下；跳斬搖桿在右邊、比移動搖桿高（拇指自然放的位置）；道具鈕在跳斬搖桿的左下方。
## 2026-12-27 照新介面的樣張改：跳斬鈕大很多（最常按的一顆），兩支搖桿的位置照樣張。
const MOVE_STICK_CENTER := Vector2(0.166, 0.752)
const AIM_STICK_CENTER := Vector2(0.841, 0.635)
const ITEM_BUTTON_CENTER := Vector2(0.705, 0.745)
## 沒帶招式時跳斬搖桿的中心在畫面高的幾成（樣張的位置）。
const AIM_REST_Y := 0.731
## 移動搖桿的底盤半徑、跳斬搖桿外圈的半徑、移動搖桿中心鈕半徑、跳斬鈕半徑、道具鈕半徑。
const STICK_BASE_RADIUS_RATIO := 0.137
const AIM_BASE_RADIUS_RATIO := 0.147
const MOVE_KNOB_RADIUS_RATIO := 0.066
const AIM_KNOB_RADIUS_RATIO := 0.1085
const ITEM_BUTTON_RADIUS_RATIO := 0.065
## 招式鈕：在跳斬搖桿正下方偏左（拇指往下一勾就到），離跳斬搖桿的外圈幾像素。身上沒有招式就不出現。
const SKILL_BUTTON_RADIUS_RATIO := 0.066
const SKILL_BUTTON_ANGLE_DEG := 98.0
const SKILL_BUTTON_GAP := 14.0
## 手指推多遠算推到底（畫面高的幾成）：移動小、換方向快；瞄準大、落點抓得準（原本兩支都是 0.13）。
const MOVE_TRAVEL_RATIO := 0.085
const AIM_TRAVEL_RATIO := 0.18
const TOP_MARGIN := 9.0
const SIDE_MARGIN := 28.0
## 暫停鈕（白色方鈕）多大（含底下的厚度）、跟「還剩 N 人」隔多遠。
const PAUSE_BUTTON_SIZE := Vector2(81.0, 82.0)
const PAUSE_BUTTON_GAP := 20.0
## 暫停圖示：兩條直線的寬、高、圓角、中間空多少。
const PAUSE_BAR_SIZE := Vector2(12.0, 33.0)
const PAUSE_BAR_CORNER := 3.5
const PAUSE_BAR_GAP := 11.0
## 畫面最下面那一行小字：字多大、停幾秒、開場的勝利條件停幾秒。
const NOTICE_FONT_SIZE := 22
## 時間下面那行提示蓋到自己時淡到多透明、淡出淡回各花幾秒。2026-12-24：鏡頭會跟著走，站到上緣時會被它蓋住。
## 只蓋到身體就淡到四分之一；蓋到名牌（名字、血條）是字疊字，整行收掉，而且離它這幾像素就先收、收得快一點，跳過去時才來得及。
const NOTICE_OVERLAP_ALPHA := 0.25
const NOTICE_PLATE_ALPHA := 0.0
const NOTICE_PLATE_GAP := 8.0
const NOTICE_PLATE_FADE_TIME := 0.08
const NOTICE_FADE_TIME := 0.15
const NOTICE_TIME := 2.5
const GOAL_TIME := 6.0
const RESULT_DELAY := 1.2
## 自己倒下而結束：先看自己倒地這麼久才跳結算。
const PLAYER_DOWN_RESULT_DELAY := 1.5
const ZONE_SHRINK_TEXT := "安全區開始縮小"
## 預告下一圈時的提示，%d 是幾秒後開始縮。
const ZONE_ANNOUNCE_TEXT := "%d 秒後縮圈，留在白線裡"
const ZONE_DEATH_TEXT := "掉在安全區外"
## 被打出圈死掉（算打飛他的人的擊殺）：%s 是對方名字。
const RING_OUT_DEATH_TEXT := "被 %s 打出圈"
const KILLED_TEXT := "被 %s 擊殺"
## 勝利條件。
const GOAL_TEXT := "活到最後一個就贏"
## 右上角：場上還沒出局的有幾個人（含自己）。
const LEFT_TEXT := "還剩 %d 人"
## 到了不再復活的那一圈：那一刻縮圈也剛好開始，兩個提示合成一句（誰先發都一樣）。一條命本來就不復活，不提復活。
const RESPAWN_CLOSED_TEXT := "安全區開始縮小，留在白線裡"
const SPECTATE_TEXT := "你出局了，觀戰中"
const KILL_ICON_PATH := "ui/icon_kill.png"
const LIFE_ICON_PATH := "ui/icon_heart.png"
## 右上自己的成績（擊殺、命各一顆石板膠囊）：圖示多大、字多大、膠囊左右內距、兩顆隔多遠。
const SCORE_ICON_SIZE := 42.0
const SCORE_FONT_SIZE := 34
const SCORE_PAD := 12.0
const SCORE_GAP := 12.0
## 「還剩 N 人」那個只給別人讀、不畫出來的 Label 用的字級（小一點，才不會比牌子寬）。
const LEFT_HIDDEN_FONT_SIZE := 16
## 左上排名板：一行多寬多高、板子四邊留多少、字與頭像多大、名字最多佔多寬（太長就縮小字）。
const RANK_ROW_SIZE := Vector2(196.0, 28.0)
const RANK_PADDING := 4.0
const RANK_FONT_SIZE := 20
const RANK_NAME_MIN_FONT_SIZE := 15
const RANK_AVATAR_SIZE := 24.0
const RANK_HEART_SIZE := 20.0
const RANK_NAME_WIDTH := 112.0
## 排名板只列前三名；自己沒排進去就多一行放自己。底下有人時整塊變淡。
const RANK_TOP_ROWS := 3
const RANK_MAX_ROWS := RANK_TOP_ROWS + 1
const RANK_OVERLAP_ALPHA := 0.35
const RANK_OUT_ALPHA := 0.45
## 時間牌多大（含底下的厚度；上緣貼著畫面上緣，再往上的那一截在畫面外）、字多大。
const TIMER_SIZE := Vector2(126.0, 67.0)
const TIMER_FONT_SIZE := 38
## 時間牌的字下面留多少（牌子的下緣、厚度，再加一點）：字才會在面的中間偏下，跟樣張一樣。
const TIMER_TEXT_BOTTOM := 13.0
## 時間牌往畫面上緣外面多畫多少。
const TIMER_GROW_TOP := 60.0
## 最下面那行小字的牌子多高。
const NOTICE_LINE_HEIGHT := 46.0
## 技能書圖示：多大、離跳斬搖桿上緣多遠、後面那塊石板底比圖示每邊大多少。
const BOOK_ICON_SIZE := 52.0
const BOOK_ICON_GAP := 12.0
const BOOK_BACK_GROW := 3.0
## 左上那一列牌的右緣離時間牌至少多遠（時間牌寫「突然死亡」時會變寬，留寬一點才不會碰到）。
const HAND_TIMER_GAP := 46.0

var move_stick: TouchStick
var aim_stick: TouchStick
var item_button: ItemButton
## 身上有招式才出現。
var skill_button: SkillButton
## 這場有沒有帶招式：決定右下角怎麼擺。
var _has_skill := false
## 被網住、暈眩時蓋在按鈕上（變灰加小圖示）。
var aim_blocked: BlockedMark
var skill_blocked: BlockedMark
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
var _lives_label: Label
var _left_label: Label
## 畫出來的「還剩 N 人」牌子（_left_label 只留字給別人讀，不畫）。
var _left_plate: KitCount
var _book_row: HBoxContainer
## 「打進羅馬」這一趟帶著的牌與強化那一列小圖；別的玩法、手上什麼都沒有時是 null。
var hand_row: HBoxContainer
var _hand_perks: Array[StringName] = []
var _hand_boon: Array[StringName] = []
var _book_icons: Array[TextureRect] = []
var _rank_rows: Array[RankRow] = []
var _rank_board: PanelContainer
var _notice: Label
## 畫面最下面中間那一行（提示、復活倒數共用這一格，淡掉時一起淡）。
var _notice_line: Control
## 小字還要停幾秒。
var _notice_left := 0.0
var _notice_is_pickup := false
## 自己這次怎麼死的，等復活時寫在小字那一行。
var _death_text := ""
var _respawn_label: Label
var _result: GameResult
## 畫面上現在列的書、每一行排名現在寫的內容：沒變就不重畫。
var _shown_books: Array[SkillBook.Type] = []
var _shown_ranks: Array[String] = []
var _stunned := false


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
	_overlay.top_plate = _timer_label
	_build_ranking()
	_build_score()
	_build_sticks()
	_build_books()
	_build_pause_button()
	_overlay.corner_plates = [_left_plate, pause_button]
	_apply_safe_area()
	SafeArea.changed.connect(_apply_safe_area)

	_result = RESULT_SCENE.instantiate() as GameResult
	_result.restart_requested.connect(func() -> void: restart_requested.emit())
	_result.home_requested.connect(func() -> void: home_requested.emit())
	_result.league_requested.connect(func() -> void: league_requested.emit())
	_result.run_requested.connect(func() -> void: run_requested.emit())
	_root.add_child(_result)


## 由 GameManager 在所有東西建好之後呼叫。
func setup(
	match_manager: MatchManager,
	respawn_manager: RespawnManager,
	player: SlimeCharacter,
	characters: Array[SlimeCharacter],
	camera: Camera3D,
	safe_zone: SafeZone,
) -> void:
	_match = match_manager
	_respawn = respawn_manager
	_player = player
	_zone = safe_zone
	_overlay.setup(camera, characters, player)
	_show_notice(GOAL_TEXT, KitColors.WHITE, GOAL_TIME)
	_match.match_ended.connect(_on_match_ended)
	_zone.shrink_started.connect(_on_zone_shrink_started)
	_zone.next_zone_announced.connect(_on_next_zone_announced)
	_match.death_resolved.connect(_on_death_resolved)
	_match.respawn_closed.connect(_on_respawn_closed)
	GameEvents.book_acquired.connect(_on_book_acquired)
	GameEvents.item_acquired.connect(_on_item_acquired)
	GameEvents.bomb_damaged.connect(_on_bomb_damaged)
	var run := (get_parent() as GameManager).run
	if run != null:
		_hand_perks = run.perks.duplicate()
		_hand_boon = run.boons.duplicate()
		_place_hand()
	var crowd := (get_parent() as GameManager).crowd
	if crowd != null:
		var meter := CrowdMeter.create(crowd, _timer_label, _overlay, aim_stick, _player, _match)
		_root.add_child(meter)
		# 墊在最底下：名字、血條一律畫在它上面。
		_root.move_child(meter, 0)


func _process(delta: float) -> void:
	if _match == null:
		return
	pause_button.visible = _match.is_running()
	_update_timer()
	_update_player_info()
	_update_ranking()
	_fade_ranking(delta)
	_update_hand(delta)
	_update_cooldown()
	_update_blocked()
	_update_skill_button()
	_update_item_button()
	_update_respawn()
	_update_notice(delta)
	_fade_notice_over_player(delta)
	_update_finisher()
	_update_one_hit()


func _update_timer() -> void:
	if _match.state == MatchManager.State.SUDDEN_DEATH:
		_timer_label.text = SUDDEN_DEATH_TIMER_TEXT
		return
	var seconds := ceili(_match.time_left)
	@warning_ignore("integer_division")
	_timer_label.text = "%d:%02d" % [seconds / 60, seconds % 60]


func _update_player_info() -> void:
	_kills_label.text = UiStyle.skin().score_format % [_player.kills, _match.rules.kill_target]
	var lives := _lives_shown(_player)
	_lives_label.text = str(lives)
	# 剩最後一條命變紅。
	_lives_label.add_theme_color_override(&"font_color", UiStyle.text() if lives > 1 else UiStyle.danger())
	var left := _match.survivors().size()
	_left_label.text = LEFT_TEXT % left
	var words := LEFT_TEXT.split("%d")
	_left_plate.set_parts(words[0].strip_edges(), str(left), words[1].strip_edges())
	_update_books()


## 畫面上寫還剩幾條命：出局是 0；到了不再復活的那一圈，命再多也只剩這一條。
func _lives_shown(character: SlimeCharacter) -> int:
	if _match.is_eliminated(character):
		return 0
	return _match.lives_left(character) if _match.respawn_open() else 1


## 持有的書有變才換圖。
func _update_books() -> void:
	var books := _player.inventory.list()
	if books == _shown_books:
		return
	_shown_books = books.duplicate()
	for i in _book_icons.size():
		_book_icons[i].visible = i < books.size()
		if _book_icons[i].visible:
			_book_icons[i].texture = SkillBook.icon(books[i])


func _update_ranking() -> void:
	var places := _match.get_ranking()
	var ranking: Array[SlimeCharacter] = places.slice(0, RANK_TOP_ROWS)
	if not ranking.has(_player):
		ranking.append(_player)
	for i in _rank_rows.size():
		var row := _rank_rows[i]
		row.visible = i < ranking.size()
		if not row.visible:
			continue
		var character := ranking[i]
		var lives := _lives_shown(character)
		var place := places.find(character) + 1
		var shown_kills := _match.shown_kills(character)
		var stamp := "%d|%s|%d|%d" % [place, character.display_name, shown_kills, lives]
		if _shown_ranks[i] == stamp:
			continue
		_shown_ranks[i] = stamp
		row.show_character(character, lives, place, shown_kills)


## 有人走到排名板底下：變淡，看得到他的名字與血條。
func _fade_ranking(delta: float) -> void:
	var wanted := RANK_OVERLAP_ALPHA if _overlay.covers_someone(_rank_board.get_global_rect()) else 1.0
	_rank_board.modulate.a = move_toward(_rank_board.modulate.a, wanted, delta * (1.0 - RANK_OVERLAP_ALPHA) / NOTICE_FADE_TIME)


## 左上那一列牌：對戰中才有；有人走到底下就變淡（跟排名板一樣）。
func _update_hand(delta: float) -> void:
	if hand_row == null:
		return
	hand_row.visible = _match.is_running()
	var wanted := RANK_OVERLAP_ALPHA if _overlay.covers_someone(hand_row.get_global_rect()) else 1.0
	hand_row.modulate.a = move_toward(hand_row.modulate.a, wanted, delta * (1.0 - RANK_OVERLAP_ALPHA) / NOTICE_FADE_TIME)


func _update_cooldown() -> void:
	var slash := _player.slash
	# 手上有免冷卻的額外出手（二段、連鎖）時，搖桿直接顯示可用。
	# 存兩格（實驗規則）：手上還有一格就照樣顯示可用，格數畫在搖桿頭上方。
	var waiting := 0.0 if slash.has_followup() else slash.ready_in()
	aim_stick.cooldown_seconds = waiting
	aim_stick.cooldown_ratio = waiting / _player.stats.slash_charge_time
	aim_stick.charge_slots = _player.stats.slash_charges
	aim_stick.charges = slash.charges()
	aim_stick.charge_progress = slash.charge_progress()


## 暈眩時跳斬、招式都不能按；被網住只有跳斬不能按。
func _update_blocked() -> void:
	# 一般被打落地那一下很短，不變灰，不然按鈕會一直閃；變灰了就到暈完才恢復。
	var stun := _player.stun_left()
	_stunned = stun > 0.0 and (_stunned or stun > WorldOverlay.STUN_TEXT_MIN_TIME)
	var netted := _player.is_alive() and _player.limits.has(StatusLimits.Kind.NETTED)
	var stunned := BlockedMark.Reason.STUN if _stunned else BlockedMark.Reason.NONE
	skill_blocked.set_reason(stunned)
	aim_blocked.set_reason(BlockedMark.Reason.NET if netted and not _stunned else stunned)


## 招式鈕：身上沒有招式或對戰結束就不出現。
func _update_skill_button() -> void:
	var skill := _player.skill
	if (skill != null) != _has_skill:
		_has_skill = skill != null
		_apply_safe_area()
	skill_button.visible = skill != null and _match.is_running()
	if not skill_button.visible:
		skill_button.release_touch()
		return
	if skill_button.cooldown_seconds > 0.0 and skill.cooldown_left <= 0.0:
		skill_button.pop()
	skill_button.skill_id = skill.id
	skill_button.cooldown_seconds = skill.cooldown_left
	skill_button.cooldown_ratio = skill.cooldown_left / float(skill.data["cooldown"])


## 道具鈕：模式沒有道具或對戰結束就收起來；有道具時顯示是哪一個。
func _update_item_button() -> void:
	item_button.visible = _cfg.items_enabled() and _match.rules.classic_pickups and _match.is_running()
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
		_respawn_label.text = "%s　%.1f 秒後復活" % [_death_text, waiting]


## 小字時間到就收掉；等復活、觀戰時讓給那幾行。
func _update_notice(delta: float) -> void:
	_notice_left = maxf(_notice_left - delta, 0.0)
	_notice.visible = _notice_left > 0.0 and not _respawn_label.visible and _match.is_running()


## 那行提示壓到自己的身體或名牌：淡掉讓自己看得到，離開再淡回來。敵人的名牌反過來，由 WorldOverlay 讓開提示；時間牌不動。
func _fade_notice_over_player(delta: float) -> void:
	var wanted := 1.0
	_overlay.notice_area = Rect2()
	for label: Label in [_notice, _respawn_label]:
		if label.is_visible_in_tree() and _notice_line.modulate.a > NOTICE_PLATE_ALPHA:
			_overlay.notice_area = label.get_global_rect()
	if _player.is_alive():
		for label: Label in [_notice, _respawn_label]:
			if not label.visible:
				continue
			var area := label.get_global_rect()
			if area.grow(NOTICE_PLATE_GAP).intersects(_overlay.tag_rect(_player)):
				wanted = NOTICE_PLATE_ALPHA
			elif _overlay.own_rects().any(func(own: Rect2) -> bool: return area.intersects(own)):
				wanted = minf(wanted, NOTICE_OVERLAP_ALPHA)
	var fade_time := NOTICE_PLATE_FADE_TIME if wanted == NOTICE_PLATE_ALPHA else NOTICE_FADE_TIME
	_notice_line.modulate.a = move_toward(_notice_line.modulate.a, wanted, delta / fade_time)


## 自己死掉：記下怎麼死的（等復活時寫在時間下面）。別人死、自己殺人都不跳字，看數字、排名與特效。
func _on_death_resolved(victim: SlimeCharacter, killer: SlimeCharacter, _eliminated: bool) -> void:
	if victim != _player:
		return
	if killer != null:
		var how := KILLED_TEXT
		if victim.zone_death:
			how = RING_OUT_DEATH_TEXT
		_death_text = how % killer.display_name
	elif victim == _bomb_victim:
		_death_text = BOMB_DEATH_TEXT
	else:
		_death_text = ZONE_DEATH_TEXT


func _on_book_acquired(character: SlimeCharacter, book_type: int) -> void:
	if character != _player:
		return
	var type := book_type as SkillBook.Type
	_show_pickup_notice("%s：%s" % [SkillBook.display_name(type), SkillBook.description(type)])


## 玩家撿到道具：小字寫有什麼用，道具鈕跳一下。
func _on_item_acquired(character: SlimeCharacter, item_type: int) -> void:
	if character != _player:
		return
	var type := item_type as PowerItem.Type
	_show_pickup_notice("%s：%s" % [PowerItem.display_name(type), PowerItem.description(type)])
	item_button.pop()


## 撿到東西的說明不蓋掉縮圈那類重要的小字；上一句也是撿到東西就換新的。
func _show_pickup_notice(text: String) -> void:
	if _notice_left > 0.0 and not _notice_is_pickup:
		return
	_show_notice(text, KitColors.WHITE)
	_notice_is_pickup = true


func _on_zone_shrink_started() -> void:
	if not _match.respawn_open():
		_show_notice(RESPAWN_CLOSED_TEXT, KitColors.DANGER_TEXT)
		return
	_show_notice(ZONE_SHRINK_TEXT, KitColors.SUB_TEXT)


func _on_next_zone_announced(seconds: float) -> void:
	_show_notice(ZONE_ANNOUNCE_TEXT % roundi(seconds), Color.WHITE)


func _on_respawn_closed() -> void:
	_show_notice(RESPAWN_CLOSED_TEXT, KitColors.DANGER_TEXT)


## 放掉手上壓著的搖桿與道具鈕（暫停、對戰結束時）：停住的期間收不到「手指放開」，不放掉會卡在那個方向。
## 不算放開搖桿，所以不會跳出去。恢復後要重新按一次才會動。
func release_touches() -> void:
	move_stick.release_touch()
	aim_stick.release_touch()
	item_button.release_touch()
	skill_button.release_touch()


func _on_match_ended(winner: SlimeCharacter) -> void:
	release_touches()
	move_stick.hide()
	aim_stick.hide()
	skill_button.hide()
	# 用真實時間等一下再跳結算，讓最後一擊的演出播完。決勝特寫已經播完了，就直接跳。
	# 用掛在自己身上的 tween 等，不用 await：這段時間場景被換掉的話它跟著消失，不會醒來報錯。
	if _match.ended_by_finale:
		_show_result(winner)
		return
	var wait := create_tween().set_ignore_time_scale(true)
	wait.tween_interval(PLAYER_DOWN_RESULT_DELAY if _match.ended_by_player_down else RESULT_DELAY)
	wait.tween_callback(_show_result.bind(winner))


func _show_result(winner: SlimeCharacter) -> void:
	# 「打進羅馬」不走這個結算頁：贏了選牌、輸了結算都在路線圖那邊（RunScreen）。
	# 只有打贏頭目站先放場上慶祝，按「繼續」（GameResult 發 run_requested）才過去。
	var game := get_parent() as GameManager
	if game.run != null and not celebrates(game, winner):
		# 普通站打贏沒有場上慶祝：這一場拿到的成就交給那邊的選牌頁秀。
		if winner == game.player and game.achievements != null:
			RunScreen.fresh_achievements.assign(game.achievements.fresh)
		run_requested.emit()
		return
	# 結算是場上慶祝，對戰的介面全部收起來。
	for child in _root.get_children() + get_children():
		if child is CanvasItem and child != _root and child != _result:
			child.hide()
	_result.show_result(get_parent() as GameManager, winner, _match.get_ranking())


## 這一場打完要不要放場上慶祝：「打進羅馬」只有打贏頭目站（每一大關的最後一步）才放；其他玩法每一場都放。
static func celebrates(game: GameManager, winner: SlimeCharacter) -> bool:
	if game.run == null:
		return true
	return game.station["kind"] == RunData.StationKind.BOSS and winner == game.player


## 畫面最下面那一行小字換一句，停 seconds 秒。
func _show_notice(text: String, color: Color, seconds := NOTICE_TIME) -> void:
	_notice.text = text
	_notice.add_theme_color_override(&"font_color", color)
	_notice_left = seconds
	_notice_is_pickup = false


func _build_top_center() -> void:
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(column)
	_top_center = column
	# 時間：從畫面上緣垂下來的一塊深藍牌子，上面兩個角是方的、藏在畫面外。
	_timer_label = Kit.label("3:00", TIMER_FONT_SIZE)
	_timer_label.custom_minimum_size = TIMER_SIZE
	_timer_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var plate := Kit.box(KitColors.Tone.NAVY, 18.5)
	plate.round_top = false
	plate.grow_top = TIMER_GROW_TOP
	plate.content_margin_top = 0.0
	plate.content_margin_bottom = TIMER_TEXT_BOTTOM
	_timer_label.add_theme_stylebox_override(&"normal", plate)
	column.add_child(_timer_label)
	var line := Control.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 放畫面最下面中間（搖桿與技能鈕之間）：低角度鏡頭下，自己的名牌一直在時間牌正下方，寫在那裡會看不到。
	line.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	line.offset_top = -NOTICE_LINE_HEIGHT
	_safe.add_child(line)
	_notice_line = line
	# 深色小牌配白字（顏色由 _show_notice 換）。
	_notice = Kit.plate("", KitColors.Tone.DARK, NOTICE_FONT_SIZE)
	_notice.name = "Notice"
	_respawn_label = Kit.plate("", KitColors.Tone.DARK, NOTICE_FONT_SIZE)
	_respawn_label.name = "RespawnLabel"
	for label: Label in [_notice, _respawn_label]:
		label.hide()
		label.set_anchors_preset(Control.PRESET_CENTER_TOP)
		label.grow_horizontal = Control.GROW_DIRECTION_BOTH
		line.add_child(label)


## 左上排名板：一人一行，前面的數字是第幾名。
func _build_ranking() -> void:
	var panel := PanelContainer.new()
	panel.name = "Ranking"
	_rank_board = panel
	# 一條命、活到最後一個贏：照擊殺排的名次會讓人以為在比擊殺，不顯示（內容照樣更新）。
	panel.hide()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override(&"panel", Kit.box(KitColors.Tone.DARK, Kit.RADIUS, Kit.DEPTH, 0.0, Kit.BORDER, Vector2.ONE * RANK_PADDING))
	_safe.add_child(panel)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 0)
	panel.add_child(column)
	for i in RANK_MAX_ROWS:
		var row := RankRow.new()
		row.name = "Rank%d" % (i + 1)
		column.add_child(row)
		row.build(self)
		_rank_rows.append(row)
		_shown_ranks.append("")


## 右上：「還剩 N 人」一塊紅牌子（數字是黃色大字），排在暫停鈕左邊。
## 自己的擊殺／目標、剩幾條命那兩顆還在（內容照樣更新）但不顯示。
func _build_score() -> void:
	var row := HBoxContainer.new()
	row.name = "Score"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", int(SCORE_GAP))
	_safe.add_child(row)
	row.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	row.offset_right = -PAUSE_BUTTON_SIZE.x - PAUSE_BUTTON_GAP
	row.offset_left = row.offset_right
	row.offset_top = 0.0
	row.offset_bottom = PAUSE_BUTTON_SIZE.y
	_kills_label = _make_label(SCORE_FONT_SIZE, UiStyle.text())
	_kills_label.name = "KillsLabel"
	_lives_label = _make_label(SCORE_FONT_SIZE, UiStyle.text())
	_lives_label.name = "LivesLabel"
	for chip: PanelContainer in [
		_make_score_chip(_make_picture(Art.tex(KILL_ICON_PATH), SCORE_ICON_SIZE), _kills_label),
		_make_score_chip(_make_picture(Art.tex(LIFE_ICON_PATH), SCORE_ICON_SIZE * 0.86), _lives_label),
	]:
		chip.hide()
		row.add_child(chip)
	_left_plate = Kit.count_plate(KitColors.Tone.RED)
	_left_plate.name = "LeftPlate"
	_left_plate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_left_plate)
	# 整句字留在這個 Label 上給別人讀（測試），畫是 _left_plate 分三段畫的，所以這個 Label 的字是透明的。
	_left_label = _make_label(LEFT_HIDDEN_FONT_SIZE, Color.TRANSPARENT)
	_left_label.name = "LeftLabel"
	_left_label.clip_text = true
	_left_plate.add_child(_left_label)
	_left_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## 右上的一顆深色牌子：圖示加數字。
func _make_score_chip(icon: Control, label: Label) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_theme_stylebox_override(&"panel", Kit.box(KitColors.Tone.DARK, Kit.RADIUS, Kit.DEPTH, 0.0, Kit.BORDER, Vector2(SCORE_PAD, 2.0)))
	var parts := HBoxContainer.new()
	parts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parts.add_theme_constant_override(&"separation", UiStyle.skin().score_icon_gap)
	chip.add_child(parts)
	for part: Control in [icon, label]:
		part.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		parts.add_child(part)
	return chip


## 自己持有的技能書：跳斬搖桿上方一排圖示，靠右對齊，書多了往左排。
func _build_books() -> void:
	_book_row = HBoxContainer.new()
	_book_row.name = "BookList"
	_book_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_book_row.alignment = BoxContainer.ALIGNMENT_END
	_book_row.add_theme_constant_override(&"separation", 10)
	_root.add_child(_book_row)
	for type in SkillBook.all_types():
		var icon := _make_picture(null, BOOK_ICON_SIZE)
		icon.hide()
		# 圖示後面墊一塊深色小牌（畫在圖示底下，跟著圖示一起顯示、收起）。
		var back := Panel.new()
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.show_behind_parent = true
		back.add_theme_stylebox_override(&"panel", Kit.flat_box(KitColors.SLOT, 12.0, 3.7, Vector2.ZERO))
		icon.add_child(back)
		back.set_anchors_preset(Control.PRESET_FULL_RECT)
		back.offset_left = -BOOK_BACK_GROW
		back.offset_top = -BOOK_BACK_GROW
		back.offset_right = BOOK_BACK_GROW
		back.offset_bottom = BOOK_BACK_GROW
		_book_row.add_child(icon)
		_book_icons.append(icon)


## 左上「這一趟帶著的牌與強化」：貼著安全區的左上角，最寬排到時間牌左邊，放不下整列一起縮小（HandStrip.row）。
## 安全區變了（轉向）就照新的寬度重排一次。名牌走到它底下會往下讓（跟右上角的牌子一樣）。
func _place_hand() -> void:
	if hand_row != null:
		_overlay.corner_plates.erase(hand_row)
		_safe.remove_child(hand_row)
		hand_row.queue_free()
	var room := SafeArea.canvas_size.x * 0.5 - TIMER_SIZE.x * 0.5 - HAND_TIMER_GAP - SafeArea.margin_left(SIDE_MARGIN)
	hand_row = HandStrip.row(_hand_perks, _hand_boon, room)
	if hand_row == null:
		return
	_safe.add_child(hand_row)
	_overlay.corner_plates.append(hand_row)


func _place_books() -> void:
	var stick := Rect2(aim_stick.position, aim_stick.size)
	var right := minf(stick.end.x, SafeArea.canvas_size.x - SafeArea.margin_right(SIDE_MARGIN))
	var width := (BOOK_ICON_SIZE + 10.0) * _book_icons.size()
	_book_row.size = Vector2(width, BOOK_ICON_SIZE)
	_book_row.position = Vector2(right - width, stick.position.y - BOOK_ICON_GAP - BOOK_ICON_SIZE)


func _build_sticks() -> void:
	# 大小照畫面高度算（專案的縮放模式是 canvas_items＋expand，手機橫向時這個高度固定是 720）。
	var screen_height := get_viewport().get_visible_rect().size.y
	move_stick = JOYSTICK_SCENE.instantiate() as TouchStick
	move_stick.name = "MoveStick"
	move_stick.base_radius = screen_height * STICK_BASE_RADIUS_RATIO
	move_stick.knob_radius = screen_height * MOVE_KNOB_RADIUS_RATIO
	_root.add_child(move_stick)
	# 浮動搖桿：左半邊螢幕按哪裡，移動搖桿就在哪裡；右半邊是跳斬。
	move_stick.float_from = 0.0
	move_stick.float_to = 0.5
	move_stick.follow_finger = true
	move_stick.travel = screen_height * MOVE_TRAVEL_RATIO

	aim_stick = JOYSTICK_SCENE.instantiate() as TouchStick
	aim_stick.name = "AimStick"
	aim_stick.caption = "跳斬"
	aim_stick.jump_knob = true
	aim_stick.travel = screen_height * AIM_TRAVEL_RATIO
	aim_stick.base_radius = screen_height * AIM_BASE_RADIUS_RATIO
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
	skill_button = SkillButton.new()
	skill_button.name = "SkillButton"
	skill_button.radius = screen_height * SKILL_BUTTON_RADIUS_RATIO
	skill_button.visible = false
	_root.add_child(skill_button)
	aim_stick.excluded = [item_button, skill_button]
	aim_blocked = BlockedMark.attach(aim_stick, aim_stick.knob_radius)
	skill_blocked = BlockedMark.attach(skill_button, skill_button.radius)


## 右上角的暫停鈕：白色的方鈕（深色描邊、底下一截厚度），上面兩條深色直線。
func _build_pause_button() -> void:
	pause_button = Kit.small_button("", KitColors.Tone.WHITE, PAUSE_BUTTON_SIZE, 24)
	pause_button.name = "PauseButton"
	pause_button.draw.connect(_draw_pause_button)
	pause_button.pressed.connect(func() -> void: pause_requested.emit())
	_safe.add_child(pause_button)
	pause_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pause_button.offset_left = -PAUSE_BUTTON_SIZE.x
	pause_button.offset_right = 0.0
	pause_button.offset_top = 0.0
	pause_button.offset_bottom = PAUSE_BUTTON_SIZE.y


func _draw_pause_button() -> void:
	var center := (pause_button as KitButton).face_rect().get_center()
	for side: float in [-1.0, 1.0]:
		var bar_center := center + Vector2(side * (PAUSE_BAR_GAP + PAUSE_BAR_SIZE.x) * 0.5, 0.0)
		Kit.fill_round(pause_button, Rect2(bar_center - PAUSE_BAR_SIZE * 0.5, PAUSE_BAR_SIZE), KitColors.OUTLINE, PAUSE_BAR_CORNER)


## 照現在的安全區把貼邊的東西重擺一次（開場、視窗大小變、手機轉向）。
func _apply_safe_area() -> void:
	SafeArea.inset(_safe, Vector2(SIDE_MARGIN, TOP_MARGIN))
	# 時間牌貼著畫面上緣（有瀏海就貼著瀏海下面）。
	_top_center.offset_top = SafeArea.margin_top(0.0)
	_place_centered(move_stick, MOVE_STICK_CENTER, move_stick.base_radius)
	# 跳斬搖桿被推開多少，道具鈕就跟著挪多少，兩顆的相對位置不變、不會疊在一起。
	# 沒帶招式就沒有招式鈕：兩顆往下放到 AIM_REST_Y，下面才不會空一塊。
	var aim_push := _place_centered(aim_stick, AIM_STICK_CENTER, aim_stick.base_radius, Vector2.DOWN * _aim_drop())
	_place_centered(item_button, ITEM_BUTTON_CENTER, item_button.radius, aim_push)
	var below := Vector2.from_angle(deg_to_rad(SKILL_BUTTON_ANGLE_DEG)) * (aim_stick.base_radius + SKILL_BUTTON_GAP + skill_button.radius)
	_place_centered(skill_button, AIM_STICK_CENTER, skill_button.radius, aim_push + below)
	_place_books()
	_place_hand()
	if _finisher_label != null:
		_place_finisher_label()


## 跳斬搖桿比 AIM_STICK_CENTER 往下多少。
func _aim_drop() -> float:
	return 0.0 if _has_skill else (AIM_REST_Y - AIM_STICK_CENTER.y) * SafeArea.canvas_size.y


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


## 固定大小的一張圖。
func _make_picture(texture: Texture2D, side: float) -> TextureRect:
	var picture := TextureRect.new()
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = Vector2.ONE * side
	picture.texture = texture
	return picture


## 預設是不描邊的字（放在石板或膠囊上）；直接壓在場地上的字另外用 UiStyle.outlined_text 加描邊。
func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	UiStyle.plain_text(label, color)
	return label


# ---------- 必殺球與三連斬 ----------

## 必殺球要出現時的提示。
const ORB_WARNING_TEXT := "必殺球要出現了"
## 跳斬搖桿上方的三連斬狀態：剩幾斬、剩幾秒。
const FINISHER_STATUS_TEXT := "三連斬　剩 %d 斬｜%.1f 秒"
## 狀態字的底邊離跳斬搖桿上緣多高（讓開技能書那一排）、字多大。
const FINISHER_LABEL_GAP := BOOK_ICON_GAP + BOOK_ICON_SIZE + 8.0
const FINISHER_LABEL_HEIGHT := 40.0
const FINISHER_FONT_SIZE := 28
## 卡通模式的提示色（粉紅）；平塗模式用色票 PINK、狀態字用 AMBER。
const ORB_CARTOON_COLOR := Color(1.0, 0.55, 0.88)
const FINISHER_CARTOON_COLOR := Color(1.0, 0.85, 0.3)

var _finisher_label: Label


## 由 GameManager 在 setup() 之後呼叫：接上必殺球的提示，建三連斬狀態字。
func setup_finisher(director: FinisherOrbDirector) -> void:
	director.orb_warned.connect(func(_point: Vector3) -> void: _show_notice(ORB_WARNING_TEXT, _orb_color()))
	_finisher_label = _make_label(FINISHER_FONT_SIZE, _finisher_color())
	# 這行字沒有底板，直接壓在場地上：淺色字加深色描邊。
	Kit.style_text(_finisher_label, FINISHER_FONT_SIZE, _finisher_color())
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
	var stick_top := _aim_drop() - aim_stick.custom_minimum_size.y * 0.5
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


func _orb_color() -> Color:
	return UiStyle.skin().chip_zone if Art.is_flat() else ORB_CARTOON_COLOR


func _finisher_color() -> Color:
	return FlatPalette.AMBER if Art.is_flat() else FINISHER_CARTOON_COLOR


# ---------- 突然死亡 ----------

## 玩家被炸彈炸倒時的提示。
const BOMB_DEATH_TEXT := "被炸彈炸倒"
## 突然死亡時計時器的位置寫這個（時間已經停在 0）。
const SUDDEN_DEATH_TIMER_TEXT := "突然死亡"
## 血變成一擊就倒時，時間下面的小字寫這個。
const ONE_HIT_TEXT := "一擊就倒"

var _was_one_hit := false
## 最近一個被炸彈炸到的人（炸彈先發 bomb_damaged 才死，死亡提示用它分辨是被炸死還是被圈扣死）。
var _bomb_victim: SlimeCharacter


## 突然死亡（血變成一擊就倒）：頭上的血條會閃，時間下面的小字再寫一次。
func _update_one_hit() -> void:
	var one_hit := _player.health.one_hit and _player.is_alive()
	if one_hit and not _was_one_hit:
		_show_notice(ONE_HIT_TEXT, KitColors.DANGER_TEXT)
	_was_one_hit = one_hit


func _on_bomb_damaged(victim: SlimeCharacter, _damage: int) -> void:
	_bomb_victim = victim


# ---------- 排名板的一行 ----------

## 頭像、名字、擊殺，都是深色字。自己那行綠底，出局的人整行變淡。
	## 名次、愛心、命數那三格還在（Place、_heart、Lives，內容照樣更新）但不顯示：2026-12-22 多米說對戰中的顯示再精簡。
class RankRow extends Control:
	var place_label: Label
	var name_label: Label
	var kills_label: Label
	var lives_label: Label
	var _own_back: Panel
	var _avatar: TextureRect
	var _heart: TextureRect

	func build(hud: GameHUD) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = RANK_ROW_SIZE
		_own_back = Panel.new()
		_own_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_own_back.add_theme_stylebox_override(&"panel", UiStyle.own_row())
		_put(_own_back, 0.0, RANK_ROW_SIZE.x)
		place_label = _add_label(hud, "Place", 2.0, 24.0, HORIZONTAL_ALIGNMENT_CENTER)
		_avatar = hud._make_picture(null, RANK_AVATAR_SIZE)
		_put(_avatar, 26.0, RANK_AVATAR_SIZE)
		name_label = _add_label(hud, "Name", 56.0, RANK_NAME_WIDTH, HORIZONTAL_ALIGNMENT_LEFT)
		kills_label = _add_label(hud, "Kills", 166.0, 26.0, HORIZONTAL_ALIGNMENT_RIGHT)
		_heart = hud._make_picture(Art.tex(LIFE_ICON_PATH), RANK_HEART_SIZE)
		_put(_heart, 264.0, RANK_HEART_SIZE)
		_heart.hide()
		lives_label = _add_label(hud, "Lives", 288.0, 22.0, HORIZONTAL_ALIGNMENT_LEFT)
		lives_label.hide()

	func show_character(character: SlimeCharacter, lives: int, place: int, shown_kills: int) -> void:
		place_label.text = str(place)
		var out := lives == 0
		_own_back.visible = character.is_local_player
		_avatar.texture = GameResult.avatar_of(character)
		name_label.text = character.display_name
		var font := name_label.get_theme_font(&"font")
		var font_size := RANK_FONT_SIZE
		while font_size > RANK_NAME_MIN_FONT_SIZE and font.get_string_size(name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x > RANK_NAME_WIDTH:
			font_size -= 1
		name_label.add_theme_font_size_override(&"font_size", font_size)
		kills_label.text = str(shown_kills)
		var color := UiStyle.row_text() if character.is_local_player else UiStyle.text()
		for label: Label in [place_label, name_label, kills_label, lives_label]:
			label.add_theme_color_override(&"font_color", color)
		lives_label.text = "出局" if out else str(lives)
		modulate.a = RANK_OUT_ALPHA if out else 1.0

	func _add_label(hud: GameHUD, label_name: String, left: float, width: float, align: HorizontalAlignment) -> Label:
		var label := hud._make_label(RANK_FONT_SIZE, UiStyle.text())
		label.name = label_name
		label.horizontal_alignment = align
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_put(label, left, width)
		return label

	## 放在這一行裡左緣 left、寬 width，上下置中。
	func _put(control: Control, left: float, width: float) -> void:
		if control.get_parent() == null:
			add_child(control)
		var height := RANK_ROW_SIZE.y if not control is TextureRect else width
		control.position = Vector2(left, (RANK_ROW_SIZE.y - height) * 0.5)
		control.size = Vector2(width, height)
