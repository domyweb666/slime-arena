class_name EnemyKind
extends Node
## 對手的種類。這支是基底，也就是新兵：什麼都不改，就是一般電腦。
## 加一種：另開一支 extends EnemyKind 的檔，覆寫下面的鉤子，在 BEHAVIORS 加一行；血量、名字寫在 RunData.KINDS。
## 有重做造型的（FoeLook.KINDS）顏色、體型、名字都照 FoeLook；其他的（新兵、瘋牛）不設 foe_kind，照原本的樣子。

## 種類 → 行為腳本的路徑。沒寫在這裡的就用基底（一般電腦）。用路徑不用 preload：子類別繼承這支，preload 會互相等。
const BEHAVIORS: Dictionary[StringName, String] = {
	&"shield": "res://scripts/run/kinds/shield_kind.gd",
	&"bomber": "res://scripts/run/kinds/bomber_kind.gd",
	&"bull": "res://scripts/run/kinds/bull_kind.gd",
	&"big": "res://scripts/run/kinds/big_kind.gd",
	&"monkey": "res://scripts/run/kinds/monkey_kind.gd",
	&"lancer": "res://scripts/run/kinds/lancer_kind.gd",
	# 第二段的七種：先是空的（照新兵打；帶隊的人與頭目的招式先用舊聯賽的），做頭目的人填。
	&"net": "res://scripts/run/kinds/net_kind.gd",
	&"spin": "res://scripts/run/kinds/spin_kind.gd",
	&"crack": "res://scripts/run/kinds/crack_kind.gd",
	&"triple": "res://scripts/run/kinds/triple_kind.gd",
	&"wall": "res://scripts/run/kinds/wall_kind.gd",
	&"spear": "res://scripts/run/kinds/spear_kind.gd",
	&"champion": "res://scripts/run/kinds/champion_kind.gd",
}

var id := &""
var character: SlimeCharacter
## 這一種自己的跳斬本來就打幾折（已經算進 stats.slash_damage 的那一份；沒打折是 1）。網手、炸彈兵、瘋牛在 begin 寫。
## 站上的折扣（RunMatch.soften_foes）跟這個取比較低的那一個，不相乘：網手自己 6 折、大關也 6 折，就是 6 折，不是 3.6 折。
var slash_scale := 1.0
## 這一站對手的跳斬打幾折（RunMatch.soften_foes 寫進來；沒打折是 1）。矛兵的一般跳斬在落地才打自己的折，要看這個。
var station_scale := 1.0


## 把 character 變成這一種。要在加進場景之前呼叫（血量、造型都在那時候定）。
static func apply(target: SlimeCharacter, kind_id: StringName) -> EnemyKind:
	assert(not target.is_inside_tree(), "EnemyKind.apply 要在角色加進場景之前呼叫")
	assert(target.kind == null, "已經是一種對手了：%s" % target.kind)
	var data := RunData.kind(kind_id)
	if data.is_empty() and not BEHAVIORS.has(kind_id) and not FoeLook.is_kind(kind_id):
		push_error("[EnemyKind] 不認得的對手：%s，先當新兵" % kind_id)
	if target.stats == null:
		target.stats = LeagueData.base_stats()
	if data.get("hp", 0) > 0:
		target.stats.max_hp = data["hp"]
	if FoeLook.is_kind(kind_id):
		target.foe_kind = kind_id
		target.body_color = FoeLook.color(kind_id)
		target.stats.body_scale = FoeLook.body_scale(kind_id)
		target.display_name = FoeLook.display_name(kind_id)
	var made: EnemyKind = (load(BEHAVIORS[kind_id]) as GDScript).new() if BEHAVIORS.has(kind_id) else EnemyKind.new()
	made.name = "EnemyKind"
	made.id = kind_id
	made.character = target
	target.kind = made
	target.add_child(made)
	return made


# ---------- 每一種自己寫 ----------

## 角色整個建好了（血量、招式、外觀都在）。_ready 比這個早，那時候角色身上還是空的。
func begin() -> void:
	pass


## 電腦每幀動腦之前問一次（只在能動的時候）。要自己走就呼叫 ai.go(方向) 再回傳 true，這一幀就不跑一般的打法。
func think(_ai: AIController, _delta: float) -> bool:
	return false


## 跳斬可以放了，現在要不要打；false 就照冷卻中那樣繞圈、閃躲（瘦猴等兩次都存滿）。
func ready_to_attack() -> bool:
	return true


## 電腦想砸中 point，該往哪裡跳。
func aim_point(point: Vector3) -> Vector3:
	return point


## 起跳準備、滯空、落地硬直乘幾倍；落地硬直要另外算的覆寫 recovery_scale。
func cast_pace() -> float:
	return 1.0


func recovery_scale() -> float:
	return cast_pace()


## 被打飛、撞飛、推開、彈開的距離乘幾倍（被拉過去的不算）。
func knock_taken() -> float:
	return 1.0


## 往 target 跳的這一下，落地會打到哪塊地；null 是照原本的圓圈。起跳那一刻算一次，警示、判定、電腦閃避都用它。
func landing_area(_target: Vector3) -> MoveArea:
	return null


## 落地打人。null 是照原本打一圈；knock 是打飛幾公尺，負的用設定的 knockback_distance。
func land_attack(_center: Vector3, _radius: float, _damage: int, _knock: float) -> DamageSystem.AttackResult:
	return null


## 正面擋得下 attacker 從 point 打過來的跳斬與招式：不扣血，跳過來的人被彈開 bounce_distance 公尺。被人撞到不問這個。
func blocks_from(_point: Vector3, _attacker: SlimeCharacter) -> bool:
	return false


func bounce_distance() -> float:
	return Cfg.data.shield_bounce_distance


## 站著、走路時一秒最多轉幾度；0 是不限。
func turn_speed_deg() -> float:
	return 0.0


## 倒下了，勝負已經算完。killer 可以是 null。
func on_died(_killer: SlimeCharacter) -> void:
	pass
