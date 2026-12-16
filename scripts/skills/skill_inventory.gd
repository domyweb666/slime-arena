class_name SkillInventory
extends Node
## 角色身上持有的技能書（掛在 SlimeCharacter 底下，從 character.inventory 拿）。
## 可以同時持有多本，同一本不能重複。死亡時由角色清空。

var _character: SlimeCharacter
var _books: Array[SkillBook.Type] = []


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "SkillInventory 必須掛在 SlimeCharacter 底下")


func has_book(type: SkillBook.Type) -> bool:
	return _books.has(type)


## 拿到一本書。已經有同一本就什麼都不做，回傳 false。
func add(type: SkillBook.Type) -> bool:
	if has_book(type):
		return false
	_books.append(type)
	GameEvents.book_acquired.emit(_character, type)
	return true


func remove(type: SkillBook.Type) -> void:
	_books.erase(type)


func clear() -> void:
	_books.clear()


## 目前持有的書，照撿到的順序。回傳的是副本，改它不會動到身上的書。
func list() -> Array[SkillBook.Type]:
	return _books.duplicate()
