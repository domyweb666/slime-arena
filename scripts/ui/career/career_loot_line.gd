class_name CareerLootLine
extends HBoxContainer
## 試玩版結算左邊那一塊：這場拿到幾個頭盔、怎麼來的、接下來打第幾關。

const ICON_SIDE := 84.0
const COUNT_SIZE := 60
const WORDS_SIZE := 24


func _init(loot: CareerMatch) -> void:
	name = "CareerLoot"
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_constant_override(&"separation", LeagueStyle.GAP)
	add_child(LeagueStyle.picture(LeagueStyle.texture("helmet_loot"), Vector2.ONE * ICON_SIDE))
	var count := _outlined("+%d" % loot.loot(), COUNT_SIZE, ResultSkin.current().gold, true)
	count.name = "Count"
	add_child(count)
	var words := VBoxContainer.new()
	words.mouse_filter = MOUSE_FILTER_IGNORE
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override(&"separation", 0)
	add_child(words)
	var how := "打倒對手 +%d" % loot.takedown_loot
	if loot.win_loot > 0:
		how += "，贏了 +%d" % loot.win_loot
	if loot.extra_loot > 0:
		how += "，上場 +%d" % loot.extra_loot
	words.add_child(_outlined(how, WORDS_SIZE, ResultSkin.current().text))
	words.add_child(_outlined(_next_words(loot), WORDS_SIZE, ResultSkin.current().text))


func _next_words(loot: CareerMatch) -> String:
	if loot.win_loot == 0:
		return "重打第 %d 關，頭盔都留著" % (loot.stage + 1)
	if loot.stage == CareerData.STAGES.size() - 1:
		return "後面的場地還在做"
	return "接下來是第 %d 關" % (loot.stage + 2)


## 壓在場地上的字要描邊。
func _outlined(text: String, font_size: int, color: Color, title := false) -> Label:
	var made := LeagueStyle.label(text, font_size, color, title)
	made.add_theme_constant_override(&"outline_size", GameResult.TEXT_OUTLINE)
	made.add_theme_color_override(&"font_outline_color", ResultSkin.current().shade)
	return made
