class_name RunMap
extends Control
## 路線圖：四站由左到右，現在能去的可以按，走過的與還沒到的按不了。上面寫血量、頭盔、手上的牌。
## 先求能走完整趟，樣子之後再做。

signal station_chosen(id: StringName)
signal home_requested

const STATION_SIZE := Vector2(230.0, 88.0)

var progress: RunProgress
## 站的 id → 按鈕；只有現在能去的。
var buttons: Dictionary[StringName, TouchButton] = {}
var home_button: TouchButton


func _init(run: RunProgress) -> void:
	progress = run


func _ready() -> void:
	var column := RunScreen.make_column(self)
	var title := LeagueStyle.banner("打進羅馬")
	title.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(title)
	if not progress.notice.is_empty():
		RunScreen.add_line(column, progress.notice, 22, LeagueStyle.GOLD)
	var hp := "血 %d／%d　頭盔 %d" % [progress.hp, progress.max_hp(), progress.helmets]
	if progress.healed > 0:
		hp += "　（剛補了 %d）" % progress.healed
	RunScreen.add_line(column, hp)
	if not progress.perks.is_empty():
		RunScreen.add_line(column, "手上的牌：" + "、".join(progress.perks.map(func(id: StringName) -> String: return RunData.perk(id)["name"])), 22)

	var open := progress.choices()
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", LeagueStyle.GAP_LARGE)
	column.add_child(row)
	for step in range(1, RunData.STEPS + 1):
		var stack := VBoxContainer.new()
		stack.alignment = BoxContainer.ALIGNMENT_CENTER
		stack.add_theme_constant_override(&"separation", LeagueStyle.GAP)
		row.add_child(stack)
		RunScreen.add_line(stack, "第 %d 站" % step, 22, LeagueStyle.SUB)
		for entry in RunData.choices(step):
			stack.add_child(_make_station(entry, entry in open))
	for entry in open:
		var people := "%d 個人，" % entry["fighters"] if RunData.is_fight(entry) else ""
		RunScreen.add_line(column, "%s：%s%s" % [entry["name"], people, entry["line"]], 24)

	home_button = LeagueStyle.button("回主畫面", false, Vector2(220.0, 72.0), 26)
	home_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	home_button.pressed.connect(func() -> void: home_requested.emit())
	column.add_child(home_button)


func _make_station(entry: Dictionary, can_go: bool) -> Control:
	var id: StringName = entry["id"]
	if can_go:
		var button := LeagueStyle.button(entry["name"], true, STATION_SIZE, 32)
		button.pressed.connect(func() -> void: station_chosen.emit(id))
		buttons[id] = button
		return button
	var words := LeagueStyle.label("%s%s" % [entry["name"], "　打過了" if id in progress.path else ""], 26, LeagueStyle.SUB)
	words.custom_minimum_size = STATION_SIZE
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return words
