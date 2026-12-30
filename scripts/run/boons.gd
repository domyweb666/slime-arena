class_name Boons
extends RefCounted
## 跳斬的強化（RunData.BOONS）：就是原本的五本技能書，一趟最多帶兩個（打贏第一、二大關的頭目各選一個）。這支負責把這一趟帶的套到玩家身上，以及給畫面查名字、說明、顏色、圖。
## 一場對戰裡的效果在 BoonEffect（掛在玩家底下的節點）；書本身的效果在 JumpSlash（瞬發、二段、連鎖）與 DamageSystem（震盪、致命），這裡不另外寫一份。
## 強化的圖放 assets/run/boons/<id>.png（大張，選強化那一頁）與 <id>_s.png（小張，帶著的那個小牌子）；還沒有圖就先用技能書的小圖示頂著。

const ART_DIR := "res://assets/run/boons/"


## 畫面與開場收到的「帶著的強化」可以是一個 id，也可以是一串（RunProgress.boons）：整理成一串認得的 id，空的、不認得的拿掉。
static func as_list(carried: Variant) -> Array[StringName]:
	var ids: Array[StringName] = []
	for id: Variant in (carried if carried is Array else [carried]):
		if (id is StringName or id is String) and is_known(StringName(id)) and not StringName(id) in ids:
			ids.append(StringName(id))
	return ids


## 開場把這一趟帶的每一個強化套到玩家身上。
static func apply_all(character: SlimeCharacter, carried: Variant) -> void:
	for id in as_list(carried):
		apply(character, id)


## 存檔或別的地方來的 id 認不認得。空的不算。
static func is_known(boon_id: StringName) -> bool:
	return not RunData.boon(boon_id).is_empty()


## GameManager 開場時對玩家呼叫（角色已經加進場景）。boon_id 是空的就什麼都不做；不認得的當成沒有，並報錯。
static func apply(character: SlimeCharacter, boon_id: StringName) -> BoonEffect:
	if boon_id == &"":
		return null
	if not is_known(boon_id):
		push_error("[Boons] 沒有這個強化，當成沒帶：%s" % boon_id)
		return null
	return BoonEffect.attach(character, RunData.boon(boon_id))


## 這個角色身上的強化（沒帶是 null）；帶兩個的話是第一個，要指定就給 boon_id。
static func of(character: SlimeCharacter, boon_id := &"") -> BoonEffect:
	for child in character.get_children():
		var effect := child as BoonEffect
		if effect != null and (boon_id == &"" or effect.id == boon_id):
			return effect
	return null


## 致命跳斬不會一下打倒的對手：頭目，還有硬仗帶隊的人。
static func is_big_foe(foe: SlimeCharacter) -> bool:
	return foe.elite_id != "" or (foe.kind != null and RunData.is_boss_kind(foe.kind.id))


static func display_name(boon_id: StringName) -> String:
	return SkillBook.display_name(RunData.boon(boon_id)["book"])


## 選強化那一頁的一句說明（打進羅馬自己的說法；SkillBook.DESCRIPTIONS 是舊模式撿到書時 HUD 寫的）。
static func description(boon_id: StringName) -> String:
	return RunData.boon(boon_id)["line"]


static func color(boon_id: StringName) -> Color:
	return SkillBook.color(RunData.boon(boon_id)["book"])


## 強化的圖。small 是小牌子用的小張。還沒有圖回傳 null（畫面改畫技能書的小圖示 icon()）。
static func texture(boon_id: StringName, small := false) -> Texture2D:
	var path := ART_DIR + "%s%s.png" % [boon_id, "_s" if small else ""]
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


static func icon(boon_id: StringName) -> Texture2D:
	return SkillBook.icon(RunData.boon(boon_id)["book"])
