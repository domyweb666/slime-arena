class_name HealthComponent
extends Node
## 血量。只管數字，不管誰打的、打完要怎樣。

## 突然死亡（血只剩一點、被打一下就倒）時，血條至少畫這麼長（占全長的比例），不然 1/100 的血條根本看不到；
## 顏色在血條本色與奶油白之間閃，一秒閃幾下。頭頂血條（WorldOverlay）與左上血條（GameHUD）共用。
const ONE_HIT_BAR_RATIO := 0.12
const ONE_HIT_BLINK_SPEED := 3.0

var max_hp := 100
var hp := 100
## 突然死亡把血改成一擊就倒（set_one_hit）之後是 true，補滿血（reset）就清掉。
var one_hit := false


func setup(max_value: int) -> void:
	assert(max_value > 0, "血量上限必須大於 0")
	max_hp = max_value
	hp = max_value


## 扣血，回傳是否歸零。
func take_damage(amount: int) -> bool:
	assert(amount >= 0, "傷害不可以是負數")
	hp = maxi(hp - amount, 0)
	return hp == 0


## 回血，不超過上限。突然死亡（一擊就倒）時不回。
func heal(amount: int) -> void:
	assert(amount >= 0, "回血不可以是負數")
	if not one_hit:
		hp = mini(hp + amount, max_hp)


func reset() -> void:
	hp = max_hp
	one_hit = false


func ratio() -> float:
	return float(hp) / float(max_hp)


## 突然死亡：血直接變成 value（上限不變，血條看得出只剩一點）。
func set_one_hit(value: int) -> void:
	assert(value > 0 and value <= max_hp, "突然死亡的血量要在 1～血量上限之間：%d" % value)
	hp = value
	one_hit = true


## 突然死亡血條閃爍的進度（0～1，用真實時間，慢動作時也照常閃）。
static func one_hit_blink() -> float:
	var seconds := float(Time.get_ticks_msec()) / 1000.0
	return 0.5 + 0.5 * sin(seconds * TAU * ONE_HIT_BLINK_SPEED)
