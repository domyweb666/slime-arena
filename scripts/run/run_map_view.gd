class_name RunMapView
extends RefCounted
## 路線圖要畫的東西，整理成一包字典（view model）。路線圖（scripts/ui/run/run_map.gd）只讀這一包，不自己去翻 RunData.STATIONS、不自己算走到哪。
## 要換路線圖的排法只動 run_map.gd；要改「哪一站看得到、寫什麼字」改這裡。只讀 progress，不改它。
##
## build(progress) 回傳：
##   acts 一趟幾大關、act 現在在第幾大關（0 起算）、act_name「第二大關」、venue_name 眼前這一步的場地名、
##   step 眼前是這一大關的第幾步（1 起算）、steps 一大關幾步、order 整趟的第幾站（1 起算）、
##   can_choose 現在能不能選站（在路線圖上）、notice 要給玩家看的提醒（存檔壞了之類，沒事是空的）、
##   hp、max_hp、helmets（手上可以花的頭盔）、
##   rail  這一大關每一步一格（steps 格）：{step, status（&"done" 走過、&"now" 眼前、&"todo" 還沒到）, boss, stops}
##   now   眼前這一步的站（一筆或兩筆，照上下路排）
##   before 剛走過的那一站（這一趟還沒走過任何一站是空字典；可能是上一大關的頭目）
##   after 再來那一步的站（眼前是整趟最後一站就是空的；可能是下一大關的第一步）
##   prev_boss、next_boss 上一大關、下一大關的頭目站（沒有是空字典）
## 上面每一個「站」（stop）都是同一種字典：
##   id、name（畫面上寫的名字；還沒揭曉的寫「對戰」「硬仗」）、kind（RunData.StationKind）、entry（RunData.STATIONS 的那一筆，給 RunTile 畫圖示用）、
##   act、step、order、lane、
##   hidden 還沒揭曉（每趟抽的站與怪事，走到才知道）、walked 走過了、skipped 那一步走了另一條、can_go 現在可以進、
##   boss 頭目站、beaten 這個頭目以前打倒過、hard 硬仗、fight 要不要打、
##   tag 牌左上的小標（「要打 4 個人」「不用打」）、rule 一句話（規則或這一站在幹嘛；還沒揭曉的寫走到才知道）、
##   foes 對手（{id, name, count}，同一種合成一格；不用打或還沒揭曉是空的）、allied 對手是不是同一隊、
##   gains 贏了或進去拿得到什麼（一串短句，每句一個小標）、
##   goods 商人的價目（{name, price, can_pay}；不是商人是空的）、
##   event 怪事（{name, line, options}；不是怪事或還沒揭曉是空字典）、
##   rest 休息（{hp, after, gain}；不是休息是空字典）、
##   enter_text 進場鈕上的字（「進場」「休息」「進去」）


static func build(progress: RunProgress) -> Dictionary:
	var order := progress.step()
	var act := RunData.act_at(order)
	var first := act * RunData.STEPS_PER_ACT + 1
	var walked_count := progress.path.size()
	var done := walked_count >= RunData.STEPS
	var rail: Array[Dictionary] = []
	for at in range(first, first + RunData.STEPS_PER_ACT):
		var status := &"todo"
		if at <= walked_count:
			status = &"done"
		elif at == order:
			status = &"now"
		rail.append({"step": RunData.step_at(at), "status": status, "boss": RunData.step_at(at) == RunData.STEPS_PER_ACT, "stops": _stops(progress, at)})
	var before := {}
	if walked_count > 0:
		before = _stop(progress, RunData.station(progress.path[-1]))
	return {
		"acts": RunData.ACTS, "act": act, "act_name": RunData.ACT_NAMES[act], "venue_name": RunData.venue_at(order)["name"],
		"step": RunData.step_at(order), "steps": RunData.STEPS_PER_ACT, "order": order,
		"can_choose": progress.state == RunProgress.State.MAP, "notice": progress.notice,
		"hp": progress.hp, "max_hp": progress.max_hp(), "helmets": progress.helmets_total,
		"rail": rail, "now": ([] as Array[Dictionary]) if done else _stops(progress, order), "before": before,
		"after": _stops(progress, order + 1) if order < RunData.STEPS else ([] as Array[Dictionary]),
		"prev_boss": _stop(progress, progress.boss_station(act - 1)) if act > 0 else {},
		"next_boss": _stop(progress, progress.boss_station(act + 1)) if act < RunData.ACTS - 1 else {},
	}


## 每一趟抽的站，還沒走到就先不說裡面是什麼：同一格有好幾種的對戰、怪事。頭目一開始就看得到。
static func is_hidden(progress: RunProgress, entry: Dictionary) -> bool:
	if RunData.order_of(entry) <= progress.step() or entry["kind"] == RunData.StationKind.BOSS:
		return false
	return entry["kind"] == RunData.StationKind.EVENT or RunData.variants_of(entry).size() > 1


static func _stops(progress: RunProgress, order: int) -> Array[Dictionary]:
	var stops: Array[Dictionary] = []
	for entry in progress.lineup(order):
		stops.append(_stop(progress, entry))
	return stops


static func _stop(progress: RunProgress, entry: Dictionary) -> Dictionary:
	var id: StringName = entry["id"]
	var order := RunData.order_of(entry)
	var kind: RunData.StationKind = entry["kind"]
	var fight := RunData.is_fight(entry)
	var boss := kind == RunData.StationKind.BOSS
	var hidden := is_hidden(progress, entry)
	var walked: bool = id in progress.path
	var stop := {
		"id": id, "name": entry["name"], "kind": kind, "entry": entry,
		"act": entry["act"], "step": entry["step"], "order": order, "lane": entry["lane"],
		"hidden": hidden, "walked": walked, "skipped": order <= progress.path.size() and not walked,
		"can_go": progress.choices().has(entry), "boss": boss, "beaten": boss and progress.has_beaten(entry["kinds"][0]),
		"hard": entry.get("hard", false), "fight": fight,
		"tag": "要打 %d 個人" % (entry["fighters"] - 1) if fight else "不用打", "rule": entry["line"],
		"foes": [] as Array[Dictionary], "allied": entry.get("allied", false), "gains": [] as Array[String],
		"goods": [] as Array[Dictionary], "event": {}, "rest": {}, "enter_text": "進場",
	}
	if hidden:
		_fill_hidden(progress, entry, stop)
		return stop
	match kind:
		RunData.StationKind.REST:
			var gain := mini(roundi(progress.max_hp() * RunData.REST_HEAL), progress.max_hp() - progress.hp)
			stop["rest"] = {"hp": progress.hp, "after": progress.hp + gain, "gain": gain}
			(stop["gains"] as Array[String]).append("補 %d 滴血" % gain if gain > 0 else "血是滿的，不用補")
			stop["enter_text"] = "休息"
		RunData.StationKind.SHOP:
			stop["rule"] = "拿頭盔換東西，你有 %d 個" % progress.helmets_total
			for good in RunData.GOODS:
				var price := str(good["price"])
				if good.has("price_legend"):
					price = "%d～%d" % [good["price"], good["price_legend"]]
				(stop["goods"] as Array[Dictionary]).append({"name": good["name"], "price": price, "can_pay": progress.helmets_total >= good["price"]})
			stop["enter_text"] = "進去"
		RunData.StationKind.EVENT:
			var data := progress.event(entry["act"])
			stop["event"] = {"name": data["name"], "line": data["line"], "options": data["options"]}
			stop["enter_text"] = "進去"
		_:
			_fill_fight(progress, entry, stop)
	return stop


## 還沒揭曉的站：只說得出是哪一類。
static func _fill_hidden(progress: RunProgress, entry: Dictionary, stop: Dictionary) -> void:
	if not RunData.is_fight(entry):
		stop["rule"] = "走到這一站才知道遇到誰"
		return
	var all_of := func(field: String) -> bool:
		return RunData.variants_of(entry).all(func(other: Dictionary) -> bool: return other.get(field, false))
	stop["name"] = "硬仗" if all_of.call("hard") else "對戰"
	stop["tag"] = "要打"
	stop["rule"] = "走到這一站才知道是哪一場"
	var gains: Array[String] = stop["gains"]
	gains.append("選一張牌，有稀有" if all_of.call("rare") else "三張牌選一張")
	gains.append("補 %d 滴血" % roundi(progress.max_hp() * RunData.ACT_TUNING[entry["act"]]["heal"]))


## 要打的站：對手是誰、贏了拿什麼。
static func _fill_fight(progress: RunProgress, entry: Dictionary, stop: Dictionary) -> void:
	var foes: Array[Dictionary] = stop["foes"]
	for kind_id: StringName in entry["kinds"]:
		var found := foes.filter(func(foe: Dictionary) -> bool: return foe["id"] == kind_id)
		if found.is_empty():
			foes.append({"id": kind_id, "name": RunData.kind(kind_id)["name"], "count": 1})
		else:
			found[0]["count"] += 1
	var gains: Array[String] = stop["gains"]
	var heal := RunData.heal_of(entry)
	var heal_words := "補滿血" if heal >= 1.0 else "補 %d 滴血" % roundi(progress.max_hp() * heal)
	if entry["kind"] == RunData.StationKind.BOSS:
		if RunData.order_of(entry) == RunData.STEPS:
			gains.append("打贏就通關")
		else:
			gains.append(heal_words)
			if entry.get("boon", false):
				gains.append("選一個強化")
		gains.append("%d 個頭盔" % RunData.LOOT_BOSS)
		return
	if not entry.get("no_card", false):
		gains.append("選一張牌，有稀有" if entry["rare"] else "三張牌選一張")
	gains.append(heal_words)
	if entry["helmets"] > 0:
		gains.append("%d 個頭盔" % entry["helmets"])
