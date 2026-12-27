class_name Boons
extends RefCounted
## 跳斬的強化（RunData.BOONS）：就是原本的五本技能書，一趟帶一個。這支負責把這一趟帶的那個套到玩家身上，以及給畫面查名字與說明。
## 效果本身在 JumpSlash（瞬發、二段、連鎖）與 DamageSystem（震盪、致命），這裡不另外寫一份。
## 現在是替身：直接照技能書原本的效果給。致命跳斬如果整場都有等於每一下都必殺，所以先照「一場只有一次」給，數字與給法由做強化的人定。


## GameManager 開場時對玩家呼叫（角色已經加進場景）。boon_id 是空的就什麼都不做。
static func apply(character: SlimeCharacter, boon_id: StringName) -> void:
	if boon_id == &"":
		return
	var data := RunData.boon(boon_id)
	assert(not data.is_empty(), "沒有這個強化：%s" % boon_id)
	var book: SkillBook.Type = data["book"]
	if book == SkillBook.Type.LETHAL:
		character.inventory.add(book)
	else:
		character.inventory.keep_for_match([book])


static func display_name(boon_id: StringName) -> String:
	return SkillBook.display_name(RunData.boon(boon_id)["book"])


static func description(boon_id: StringName) -> String:
	return SkillBook.DESCRIPTIONS[RunData.boon(boon_id)["book"]]
