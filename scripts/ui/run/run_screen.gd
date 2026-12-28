class_name RunScreen
extends Node3D
## 「打進羅馬」的主場景：後面是真的場地（這一站在哪個場地就是哪個），前面照進度（RunProgress.state）換頁：
## 路線圖、選牌、選強化、休息、商人、怪事、故事、結算。這裡只管流程與換場景，每一頁長什麼樣在各自的檔。
## 畫面是新介面（Kit，2026-12-27 B 粗描邊卡通）；最下面幾個 static 是各頁共用的小東西。
## 對戰打完、開始畫面按「打進羅馬」都回到這裡。

const ARENA_SCENE := preload("res://scenes/arena/Arena.tscn")
const MATCH_SCENE_PATH := "res://scenes/main/Main.tscn"
const START_SCENE_PATH := "res://scenes/main/Start.tscn"
## 每一頁離畫面邊緣多遠（有瀏海的那一邊會再讓開瀏海）、東西彼此隔多遠。
const MARGIN := Vector2(28.0, 14.0)
const GAP_SMALL := 8
const GAP := 12
const GAP_LARGE := 20
## 米白面板上次要的字。
const INK_SUB := KitColors.CARD_TEXT
## 右上角那條血多大。
const STATUS_HP_SIZE := Vector2(224.0, 38.0)

## 剛打贏的那一場拿到、還沒給他看過的成就（Achievements.LIST 的那幾行）。普通站打贏沒有場上慶祝，GameHUD 換過來之前放進來；
## 這裡 _ready 拿去給選牌頁秀一次就清掉，不會留到下一場。頭目站在場上慶祝那一頁秀過了，不會放進來。
static var fresh_achievements: Array[Dictionary] = []

var progress: RunProgress
## 現在這一頁：RunMap、RunPick、RunBoon、RunRest、RunShop、RunEvent、RunStory 或 RunResult。
var page: Control

var _canvas: CanvasLayer


func _ready() -> void:
	progress = RunProgress.current()
	ArenaBounds.set_diameter(RunData.venue_at(progress.step())["diameter"])
	add_child(ARENA_SCENE.instantiate())
	var camera_rig := CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	_canvas = CanvasLayer.new()
	add_child(_canvas)
	# 場地上蓋一層半透明的深紫，每一頁都疊在這上面。
	_canvas.add_child(Kit.backdrop(false))
	show_page()
	var fresh := fresh_achievements.duplicate()
	fresh_achievements.clear()
	if page is RunPick and not fresh.is_empty():
		(page as RunPick).show_fresh(fresh)


## 照現在的進度換一頁。
func show_page() -> void:
	# 該放故事就先放（每段只放第一次）；故事頁還沒做好（RunStory.READY）就不放、也不記成看過。
	var story := progress.pending_story()
	if RunStory.READY and story != &"":
		var told := RunStory.new(story)
		told.done.connect(func() -> void:
			progress.mark_story(story)
			show_page()
		)
		_swap(told)
		return
	match progress.state:
		RunProgress.State.PICK:
			var pick := RunPick.new(progress)
			pick.card_picked.connect(_on_card_picked)
			_swap(pick)
		RunProgress.State.BOON:
			var boons := RunBoon.new(progress)
			boons.boon_picked.connect(_on_boon_picked)
			_swap(boons)
		RunProgress.State.SHOP:
			var shop := RunShop.new(progress)
			shop.closed.connect(_on_shop_closed)
			_swap(shop)
		RunProgress.State.EVENT:
			var happened := RunEvent.new(progress)
			happened.option_chosen.connect(_on_event_chosen)
			happened.closed.connect(show_page)
			_swap(happened)
		RunProgress.State.RESULT:
			var result := RunResult.new(progress)
			result.again_requested.connect(func() -> void:
				progress.start_again()
				show_page()
			)
			result.home_requested.connect(_change.bind(START_SCENE_PATH))
			_swap(result)
		_:
			var map := RunMap.new(progress)
			map.station_chosen.connect(_on_station_chosen)
			map.home_requested.connect(_change.bind(START_SCENE_PATH))
			_swap(map)


func _swap(next: Control) -> void:
	if page != null:
		_canvas.remove_child(page)
		page.queue_free()
	page = next
	_canvas.add_child(page)


func _on_station_chosen(id: StringName) -> void:
	if not progress.enter(id):
		push_error("[RunScreen] 現在不能去這一站：%s" % id)
		return
	match progress.state:
		RunProgress.State.FIGHT:
			_change(MATCH_SCENE_PATH)
		RunProgress.State.SHOP, RunProgress.State.EVENT:
			show_page()
		_:
			# 休息：血已經補好，先給他看補了多少再回路線圖。
			var rest := RunRest.new(progress)
			rest.closed.connect(show_page)
			_swap(rest)


func _on_card_picked(id: StringName) -> void:
	if not progress.pick(id):
		push_error("[RunScreen] 這張牌不能拿：%s" % id)
		return
	show_page()


func _on_boon_picked(id: StringName) -> void:
	if not progress.pick_boon(id):
		push_error("[RunScreen] 這個強化不能拿：%s" % id)
		return
	show_page()


func _on_shop_closed() -> void:
	if not progress.leave_shop():
		push_error("[RunScreen] 不在商人站，沒辦法離開")
		return
	show_page()


## 怪事選了：先結算存好，同一頁換成「結果」給他看，按了「繼續」（closed）才換頁。
func _on_event_chosen(option: int, card: StringName) -> void:
	if not progress.choose_event(option, card):
		push_error("[RunScreen] 怪事的這個選項不能選：%d" % option)
		return
	var happened := page as RunEvent
	if happened == null:
		show_page()
		return
	happened.show_outcome(option, card)


func _change(path: String) -> void:
	var error := get_tree().change_scene_to_file(path)
	if error != OK:
		push_error("[RunScreen] 換不了場景 %s：%s" % [path, error_string(error)])


## 休息、結算共用：避開瀏海、置中的一欄。
static func make_column(parent: Control) -> VBoxContainer:
	parent.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var safe := CenterContainer.new()
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(safe)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", GAP_LARGE)
	safe.add_child(column)
	keep_safe(parent, safe)
	return column


## inside 鋪滿這一頁、避開瀏海，轉向時重擺一次。
static func keep_safe(owner_page: Control, inside: Control) -> void:
	var inset := func() -> void: SafeArea.inset(inside, MARGIN)
	SafeArea.changed.connect(inset)
	owner_page.tree_exiting.connect(func() -> void: SafeArea.changed.disconnect(inset))
	inset.call()


## 米白的面板（上面放深色字）。pad 是裡面的東西離描邊多遠。
static func make_panel(pad := Vector2(20.0, 16.0)) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override(&"panel", Kit.box(KitColors.Tone.CREAM, Kit.BIG_RADIUS, Kit.BIG_DEPTH, 0.0, Kit.BIG_BORDER, pad))
	return panel


## 米白面板上的字：深色、不描邊。
static func ink_label(text: String, font_size: int, color := KitColors.OUTLINE) -> Label:
	return Kit.label(text, font_size, color, 0)


## 圖一張，照比例縮進 picture_size。
static func picture(source: Texture2D, picture_size: Vector2) -> TextureRect:
	var made := TextureRect.new()
	made.texture = source
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	made.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	made.custom_minimum_size = picture_size
	made.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return made


## 頭盔圖加數字。on_light 是放在米白面板上（深色字）。
static func helmet_count(count: int, side: float, font_size: int, on_light := false) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", GAP_SMALL)
	row.add_child(picture(RunTile.HELMET, Vector2.ONE * side))
	row.add_child(ink_label(str(count), font_size) if on_light else Kit.label(str(count), font_size, KitColors.NUMBER))
	return row


## 右上角那一組：血條加手上可以花的頭盔（路線圖、商人、怪事共用）。hp_from 給了就是血剛從那個數字變成現在這樣，條子會亮一段，要動就自己叫 bar.play()。
static func status(run: RunProgress, hp_from := -1) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", GAP_LARGE)
	var bar := RunHpBar.create(run.hp, run.max_hp(), STATUS_HP_SIZE, 22, hp_from)
	bar.name = "Hp"
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	var helmets := helmet_count(run.helmets_total, 46.0, 30)
	helmets.name = "Helmets"
	row.add_child(helmets)
	return row


## 面板裡置中的一行深色字。
static func add_line(column: Control, text: String, font_size := 26, color := KitColors.OUTLINE) -> Label:
	var line := ink_label(text, font_size, color)
	column.add_child(line)
	return line


## 存檔出問題時的那一行提醒：直接壓在深色底上，太長會換行。
static func notice_label(text: String) -> Label:
	var notice := Kit.label(text, 20, KitColors.DANGER_TEXT)
	notice.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	return notice
