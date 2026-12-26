class_name EliteData
extends RefCounted
## 八個菁英對手：名字、出場那句話、血量、體型、算幾殺、招式與參數。規格在 docs/菁英對手規格-2026-12-24.md，要調數字都改這裡。
## 哪個場地有誰寫在 LeagueData.VENUES 的 elites。
## move 是招式的參數，script 是哪一支元件；招式任何角色都能掛（SlimeCharacter.learn_move）。

const ART_DIR := "res://assets/gladiator/elite/"

## hp 是同場對手的幾倍；size 是體型（跟造型檔的放大倍率一樣，tools/art/elite/elite_common.py 的 k）；worth 是打倒他算幾殺。
## warn 警示幾秒、rest 破綻幾秒、wait 兩次出招隔幾秒（從出招那一刻算）。
const ELITES: Array[Dictionary] = [
	{
		"id": "bull", "name": "瘋牛", "line": "他衝過來就停不住，引他去撞牆。", "hp": 1.3, "size": 1.22, "worth": 2,
		"move": {
			"script": preload("res://scripts/elite/moves/charge_move.gd"), "damage": 35, "warn": 0.8, "rest": 0.6, "wall_rest": 1.5,
			"length": 9.0, "width": 1.9, "speed": 17.0, "push": 6.0, "near": 2.5, "far": 8.5, "wait": Vector2(8.0, 12.0),
		},
	},
	{
		"id": "net", "name": "漁夫", "line": "被網住就跳不起來，往旁邊跑。", "hp": 1.3, "size": 1.12, "worth": 2,
		"move": {
			"script": preload("res://scripts/elite/moves/net_move.gd"), "damage": 20, "warn": 0.6, "rest": 1.0, "hold": 1.0, "slow": 0.75,
			"length": 7.0, "width": 2.0, "speed": 24.0, "near": 1.5, "far": 6.0, "wait": Vector2(8.0, 12.0),
		},
	},
	{
		"id": "spin", "name": "陀螺", "line": "他會跳過來轉圈，等他頭暈再砸。", "hp": 1.3, "size": 1.12, "worth": 2,
		"move": {
			"script": preload("res://scripts/elite/moves/spin_move.gd"), "damage": 30, "warn": 0.7, "rest": 1.5, "jumps": 1, "time": 1.8, "every": 0.5,
			"spin_damage": 16, "radius": 2.4, "speed": 2.8, "near": 0.0, "far": 6.5, "wait": Vector2(8.0, 12.0),
		},
	},
	{
		"id": "wall", "name": "鐵牆", "line": "正面砸會被彈開，跳到他背後砸。", "hp": 1.5, "size": 1.18, "worth": 2,
		"move": {
			"script": preload("res://scripts/elite/moves/guard_move.gd"), "damage": 30, "warn": 3.0, "hold_min": 1.5, "red": 0.5, "rest": 0.6, "angle": 120.0,
			"bounce": 5.0, "stagger": 0.8, "radius": 3.4, "push": 4.0, "speed": 3.0, "turn_deg": 120.0, "near": 0.0, "far": 6.0, "wait": Vector2(8.0, 12.0),
		},
	},
	{
		"id": "triple", "name": "三連跳", "line": "他會連跳三次，第三次落地再打。", "hp": 1.5, "size": 1.10, "worth": 2,
		"move": {
			"script": preload("res://scripts/elite/moves/triple_move.gd"), "damage": 34, "warn": 0.5, "rest": 1.2, "jumps": 3, "next_warn": 0.35,
			"near": 0.0, "far": 7.0, "wait": Vector2(8.0, 12.0),
		},
	},
	{
		"id": "crack", "name": "裂地", "line": "裂縫只往前衝，站到旁邊。", "hp": 1.5, "size": 1.22, "worth": 2,
		"move": {
			"script": preload("res://scripts/elite/moves/crack_move.gd"), "damage": 45, "warn": 0.8, "rest": 1.2, "hold": 0.4,
			"length": 10.0, "width": 1.6, "speed": 22.0, "near": 1.0, "far": 9.0, "wait": Vector2(8.0, 12.0),
		},
	},
	{
		"id": "spear", "name": "獵人", "line": "矛丟出來就閃，他去撿矛時砸他。", "hp": 1.5, "size": 1.12, "worth": 2,
		"move": {
			"script": preload("res://scripts/elite/moves/spear_move.gd"), "damage": 35, "warn": 0.6, "rest": 0.4, "unarmed": 6.0, "pick": 0.5,
			"length": 9.0, "width": 1.4, "speed": 30.0, "near": 3.0, "far": 8.0, "wait": Vector2(8.0, 12.0),
		},
	},
	{
		"id": "champion", "name": "不敗冠軍", "line": "沒人打贏過他。震波來了就跳起來。", "hp": 1.65, "size": 1.30, "worth": 3,
		"move": {
			"script": preload("res://scripts/elite/moves/champion_move.gd"), "damage": 28, "warn": 0.5, "rest": 1.5, "jumps": 3, "next_warn": 0.35,
			"wave_damage": 22, "wave_warn": 0.6, "wave_radius": 7.0, "wave_speed": 8.5, "hurt_wait": 0.7,
			"near": 0.0, "far": 7.0, "wait": Vector2(8.0, 12.0),
		},
	},
]

## 找不到就是空的。
static func entry(id: String) -> Dictionary:
	for elite in ELITES:
		if elite["id"] == id:
			return elite
	return {}


## 把同場對手的屬性改成這個菁英的：血更多、體型更大。
static func apply_stats(stats: FighterStats, id: String) -> void:
	var elite := entry(id)
	assert(not elite.is_empty(), "不認得的菁英：%s" % id)
	stats.max_hp = roundi(stats.max_hp * float(elite["hp"]))
	stats.body_scale = elite["size"]


## 造型做好了就有這個檔；沒有就先用放大的一般大劍客。
static func model(id: String) -> PackedScene:
	return _art(ART_DIR + id + ".glb") as PackedScene


## 頭像；還沒做好是 null，要用的地方自己畫替代的。
static func icon(id: String) -> Texture2D:
	return _art(ART_DIR + "icons/" + id + ".png") as Texture2D


static func _art(path: String) -> Resource:
	if ResourceLoader.exists(path):
		return load(path)
	print_verbose("[EliteData] 還沒有 %s，先用替代的" % path)
	return null
