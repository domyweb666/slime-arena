class_name SkillInventory
extends Node
## 角色身上持有的技能書（掛在 SlimeCharacter 底下，從 character.inventory 拿）。
## 可以同時持有多本，同一本不能重複。死亡時由角色清空。
## 聯賽的招式卡是整場都有的書（_kept）：死了也在。已經有的那一本，場上再出現也撿不起來，留給別人；其他本照撿，死了照樣只掉撿來的。

var _character: SlimeCharacter
var _books: Array[SkillBook.Type] = []
var _kept: Array[SkillBook.Type] = []


func _ready() -> void:
	_character = get_parent() as SlimeCharacter
	assert(_character != null, "SkillInventory 必須掛在 SlimeCharacter 底下")


func has_book(type: SkillBook.Type) -> bool:
	return _books.has(type) or _kept.has(type)


## 這幾本整場都有（GameManager 開場時給）。
func keep_for_match(types: Array[SkillBook.Type]) -> void:
	_kept = types.duplicate()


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


## 目前持有的書：整場都有的在前面，再來照撿到的順序。回傳的是副本，改它不會動到身上的書。
func list() -> Array[SkillBook.Type]:
	return _kept + _books
