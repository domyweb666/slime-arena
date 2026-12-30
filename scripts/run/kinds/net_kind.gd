extends EnemyKind
## 網手（小兵，由舊聯賽的漁夫改）：丟網之外也會跳斬（比別人輕），網快好了就留給網。先亮一條紅條 0.6 秒，網往前飛 7 公尺，網住第一個碰到的人（自己人也算）：
## 1 秒不能跳斬、跑速剩 75%，還是可以跑。丟完站著收網 1 秒。躲法：看到紅條往旁邊跑，或躲到別的對手後面。
## 血量、名字在 RunData.KINDS。造型先用一般大劍客頂著，靠顏色與名字認（正式造型另外做）。

const Throw := preload("res://scripts/run/kinds/net_throw.gd")
## 小兵版改的參數，其他（紅條 0.6 秒、網住 1 秒、跑速 75%、射程 7 公尺、收網 1 秒）照 EliteData 的漁夫。
## 網只是讓人跳不起來，不太痛；丟得比漁夫勤，不然一場丟不到兩次。
const CHANGES := {"damage": 10, "wait": Vector2(5.0, 7.0)}
## 他的跳斬只有平常的幾成痛：招牌是網，網住再被別人砸才是痛的地方。
const SLASH_SCALE := 0.6
## 網的冷卻剩不到這麼多秒（或正在丟）就不起跳，留給網。
const SLASH_BEFORE_THROW := 1.2
## 青色：TeamPalette 裡五種有造型的對手都沒用到的顏色。
const COLOR_INDEX := 7

var move: SignatureMove


## 角色進場景那一刻（他自己還沒建好）：名字、顏色要在造型建起來之前定。
func _enter_tree() -> void:
	character.display_name = RunData.kind(id)["name"]
	character.body_color = TeamPalette.COLORS[COLOR_INDEX]


func begin() -> void:
	assert(character.signature == null, "網手是小兵，不要排進這一站的 elites")
	var data: Dictionary = EliteData.entry("net")["move"].duplicate()
	data.merge(CHANGES, true)
	data["script"] = Throw
	move = SignatureMove.create("net", data)
	character.signature = move
	character.add_child(move)
	character.stats.slash_damage = roundi(character.stats.slash_damage * SLASH_SCALE)
	slash_scale = SLASH_SCALE


func ready_to_attack() -> bool:
	return not move.is_casting() and move.cooldown_left > SLASH_BEFORE_THROW
