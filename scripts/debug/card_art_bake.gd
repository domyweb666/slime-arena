extends "res://scripts/debug/run_test.gd"
## 「打進羅馬」牌面圖的烘圖（開發用，正常遊玩不會載入）：開一場真的比賽，把地板、看台、介面收掉，
## 讓主角真的跳斬、對手真的被砸飛，在牌生效的那一瞬間拍下來。每一格拍黑底、白底各一張，
## 之後 scripts/debug/card_art_compose.py 用兩張的差算出透明度，裁成牌面圖。
## 真的打拍不出來的（連彈三次、撞倒一串）是擺拍：先讓人真的被打飛，定格之後再把人擺到要的位置、姿勢，
## 一樣東西拍一層（_layers），路線由後製照 _note 記下的畫面座標畫上去。
## 用法（要開視窗，--headless 拍不到）：
##   godot --path . res://scenes/debug/CardArtBake.tscn -- --autotest-run            全部（二十張牌、五個強化、五件怪事）
##   godot --path . res://scenes/debug/CardArtBake.tscn -- --autotest-run --card=wall_hurt   只拍一張（用逗號隔開可以拍幾張）
## 拍完跑 python scripts/debug/card_art_compose.py。
## 加一張牌：在 CARDS 加一筆（擺位、鏡頭、什麼時候拍），在 card_art_compose.py 的 PICKS 選要用哪一格。

const DrawnFrame := preload("res://scripts/debug/drawn_frame.gd")
const PerkVfx := preload("res://scripts/run/perk_vfx.gd")
const RAW_DIR := "res://.autotest/card_art/raw/"
const CARD_FLAG := "--card="
const WINDOW := Vector2i(1600, 1200)
## 留下來的那一段牆，左右各幾度。
const WALL_HALF_DEG := 30.0
const FAR := Vector3(0, 0, 60)

var _gm: GameManager
var _camera: Camera3D
var _wall_source: MeshInstance3D
var _wall_chunk: MeshInstance3D
var _c: Array[SlimeCharacter] = []
## 牆上有木樁的那一段朝哪（從圓心看）：拍撞牆的牌都用這一段。
var _wall_dir := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(25.0))
## 這一張拍到現在，撞了幾次牆、幾次人。
var _walls := 0
var _crashes := 0
## 這一張要從哪幾個角度拍：[名字, 鏡頭位置, 看哪裡, 視角]。挑哪個角度在 card_art_compose.py 決定。
var _views: Array = []
## 自己擺上去、不會自己消失的特效（擺拍用）。
var _marks: Array[Node3D] = []
## 有人被飛過來的人撞到時要做的事（給 flyer、被撞的人）。
var _on_crash := Callable()
## 收掉的地板、看台（怪事的圖要當背景，用 _backdrop 叫回來）。
var _dressing: Array[Node3D] = []
## 怪事的圖：場地的哪一邊當背景（從圓心看出去的方向）、擺上去的人與東西。
var _event_dir := Vector3.RIGHT
var _props: Array[Node3D] = []
## 戴上強化之前，玩家的圈多大、一下扣多少（強化會改，拍完還原）。
var _radius_before := 0.0
var _damage_before := 0


func _run() -> void:
	var only := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(CARD_FLAG):
			only = argument.trim_prefix(CARD_FLAG)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(RAW_DIR))
	get_window().size = WINDOW
	var rules := _rules(7)
	rules.classic_pickups = false
	rules.enemy_kinds = [&"recruit", &"recruit", &"recruit", &"big", &"monkey", &"recruit"]
	_gm = await _open_match(rules)
	_c = _gm.characters
	await get_tree().create_timer(2.5).timeout
	_strip()
	GameEvents.wall_bounced.connect(func(_who: SlimeCharacter) -> void: _walls += 1)
	GameEvents.crash_hit.connect(_count_crash)
	for id: String in CARDS:
		if id in only.split(",") or (only.is_empty() and id != "probe"):
			print("[cardart] 拍 %s" % id)
			await call(CARDS[id])
			await _calm()
	print("[cardart] 拍完")
	get_tree().quit(0)


func _count_crash(flyer: SlimeCharacter, victim: SlimeCharacter, _by: SlimeCharacter, _lethal: bool) -> void:
	_crashes += 1
	if _on_crash.is_valid():
		_on_crash.call(flyer, victim)


# ---------- 每一張怎麼拍 ----------

const CARDS: Dictionary[String, StringName] = {
	"wall_hurt": &"_shoot_wall_hurt",
	"wall_daze": &"_shoot_wall_daze",
	"wall_blast": &"_shoot_wall_blast",
	"wall_triple": &"_shoot_wall_triple",
	"crash_hurt": &"_shoot_crash_hurt",
	"crash_far": &"_shoot_crash_far",
	"crash_chain": &"_shoot_crash_chain",
	"crash_quake": &"_shoot_crash_quake",
	"combo_quick": &"_shoot_combo_quick",
	"combo_store": &"_shoot_combo_store",
	"combo_streak": &"_shoot_combo_streak",
	"combo_four": &"_shoot_combo_four",
	"trap_echo": &"_shoot_trap_echo",
	"trap_decoy": &"_shoot_trap_decoy",
	"trap_pull": &"_shoot_trap_pull",
	"trap_fire": &"_shoot_trap_fire",
	"risk_outside": &"_shoot_risk_outside",
	"risk_last": &"_shoot_risk_last",
	"risk_giant": &"_shoot_risk_giant",
	"boon_instant": &"_shoot_boon_instant",
	"boon_double": &"_shoot_boon_double",
	"boon_shock": &"_shoot_boon_shock",
	"veteran": &"_shoot_veteran",
	"gambler": &"_shoot_gambler",
	"gift": &"_shoot_gift",
	"trader": &"_shoot_trader",
	"follower": &"_shoot_follower",
	# 下面三張會真的打倒人，排最後（被打倒的人後面的牌用不到）。
	"risk_feast": &"_shoot_risk_feast",
	"boon_lethal": &"_shoot_boon_lethal",
	"boon_chain": &"_shoot_boon_chain",
	"probe": &"_shoot_probe",
	"event_probe": &"_shoot_event_probe",
}


## 撞牆更痛：一個人被砸上牆，牆上裂開、石塊往外噴。
func _shoot_wall_hurt() -> void:
	_stage([&"wall_hurt"], {_c[0]: _w(5.6, -4.6), _c[1]: _w(2.0, -1.7)})
	_wall_at(_wall_dir, 22.0)
	_look(_w(10.5, -0.8, 4.6), _w(1.5, -0.8, 0.9), 40.0)
	await _slash(_w(2.7, -2.4))
	await _until(func() -> bool: return _walls >= 1, 6.0)
	_hold([_c[1]], 2.0)
	await _burst("wall_hurt", [0.02, 0.04, 0.06, 0.09, 0.12])
	# 小圖用的特寫：同一刻，鏡頭湊到撞牆的人前面。
	_look(_w(6.0, 0.9, 2.6), _w(0.4, -1.0, 1.5), 36.0)
	await _snap("wall_hurt_close")
	_hold([_c[1]], 0.0)


## 撞牆會暈：撞完牆的人頭上轉星星。
func _shoot_wall_daze() -> void:
	_stage([&"wall_daze"], {_c[0]: _w(5.6, -4.6), _c[1]: _w(2.7, -1.5)})
	_wall_at(_wall_dir, 22.0)
	_look(_w(10.5, 0.0, 4.6), _w(1.5, 0.0, 0.9), 40.0)
	await _slash(_w(3.4, -2.2))
	await _until(func() -> bool: return _walls >= 1, 6.0)
	await _burst("wall_daze", [0.04, 0.08, 0.12, 0.18, 0.26, 0.4, 0.6, 0.85])


## 撞牆爆炸：撞牆的人炸開，旁邊的人被炸飛。
func _shoot_wall_blast() -> void:
	_stage([&"wall_blast"], {_c[0]: _w(5.6, -4.6), _c[1]: _w(2.0, -1.7), _c[2]: _w(2.5, 1.7), _c[5]: _w(3.0, -0.2)})
	_wall_at(_wall_dir, 22.0)
	_look(_w(12.5, -0.3, 5.6), _w(1.6, -0.3, 1.3), 42.0)
	await _slash(_w(2.7, -2.4))
	await _until(func() -> bool: return _walls >= 1, 6.0)
	_hold([_c[1]], 2.0)
	await _burst("wall_blast", [0.0, 0.015, 0.03, 0.045, 0.06, 0.08])
	_hold([_c[1]], 0.0)


## 連彈三次（擺拍）：真的彈三次要拉很遠才拍得到，人會很小。這裡只真的撞第一下，定格之後把同一個人
## 依序擺到幾個位置各拍一層（後製疊成殘影），牆上的靶一環、兩環、三環是照牌的特效擺的。
## 路線：主角砸 → 牆上第一個靶 → 彈出來 → 第二個靶 → 彈出來 → 第三個靶 → 飛走。
const TRIPLE_HITS: Array[float] = [-1.0, 0.6, 2.2]
## 被砸飛的人擺在哪：[層名, 沿牆, 離牆, 離地, 往前倒幾度]。b、d 是從第一、第二個靶彈出來到最遠的地方，f 是第三下之後飛走。
## 離牆要夠遠，從上面看下去人才不會擋到牆上的靶。
const TRIPLE_POSES: Array = [["vb", -0.2, 3.4, 0.35, 48.0], ["vd", 1.4, 3.4, 0.35, 48.0], ["vf", 3.0, 3.3, 0.4, 55.0]]


func _shoot_wall_triple() -> void:
	_stage([&"wall_triple"], {_c[0]: _w(5.8, -5.0), _c[1]: _w(2.3, -2.1)})
	_wall_at(_wall_dir, 30.0)
	# 三種俯角（32、38、45 度）：越高，牆前面的地（人彈出來的地方）露得越多、人離靶越開。
	_views = [
		["M", _w(9.6, 0.15, 5.5), _w(2.0, 0.15, 0.7), 40.0],
		["H", _w(9.1, 0.15, 6.2), _w(2.0, 0.15, 0.7), 40.0],
		["T", _w(8.4, 0.15, 7.1), _w(2.0, 0.15, 0.7), 40.0],
	]
	_look(_views[0][1], _views[0][2], _views[0][3])
	await _slash(_w(3.0, -2.8))
	await _until(func() -> bool: return _walls >= 1, 6.0)
	_hold([_c[1]], 600.0)
	# 等真的特效都播完，再擺靶、把主角挪到畫面左前方。
	await get_tree().create_timer(1.8, false).timeout
	_clear_trail(_c[1])
	_c[0].global_position = _rim(-2.9, 3.2)
	_c[0].facing = _along(-2.9)
	await get_tree().create_timer(0.6, false).timeout
	var points: Dictionary[String, Vector3] = {"start": _rim(-2.2, 3.0, 1.2)}
	for i in TRIPLE_HITS.size():
		var at := _rim(TRIPLE_HITS[i], 0.0)
		var normal := -at.normalized()
		PerkVfx.wall_triple(_gm, at, normal, i + 1)
		_keep_mark(_gm.get_child(_gm.get_child_count() - 1) as Node3D, true)
		points["hit%d" % (i + 1)] = at + normal * 0.12 + Vector3.UP * 1.1
	for pose: Array in TRIPLE_POSES:
		points[pose[0]] = _rim(pose[1], pose[2], pose[3] + 0.9)
	await _layers("wall_triple", "bg", [], true, true)
	await _layers("wall_triple", "p", [_c[0]])
	for pose: Array in TRIPLE_POSES:
		_c[1].global_position = _rim(pose[1], pose[2])
		_pose(_c[1], pose[3], _along(pose[1]), pose[4])
		await get_tree().process_frame
		await _layers("wall_triple", pose[0], [_c[1]])
	_note("wall_triple", points)
	_clear_marks()
	_pose(_c[1], 0.0, Vector3.RIGHT, 0.0)
	_hold([_c[1]], 0.0)


## 撞人更痛：砸飛的人撞上另一個，撞到的地方一顆尖刺爆開。
func _shoot_crash_hurt() -> void:
	_stage([&"crash_hurt"], {_c[0]: Vector3(-5.8, 0, 0.5), _c[1]: Vector3(-2.0, 0, 0), _c[2]: Vector3(1.3, 0, 0)})
	_no_wall()
	_look(Vector3(-0.3, 2.2, 8.4), Vector3(-0.3, 1.1, 0), 38.0)
	await _slash(Vector3(-2.8, 0, 0))
	await _until(func() -> bool: return _crashes >= 1, 6.0)
	_hold([_c[1], _c[2]], 2.0)
	await _burst("crash_hurt", [0.02, 0.04, 0.06, 0.09, 0.12])
	_hold([_c[1], _c[2]], 0.0)


## 撞了還飛：撞到人照樣往下一個人飛，地上三個箭頭。三個對手排得近，鏡頭才拉得近。
## 整段不到 0.1 秒，所以第一個被撞的人當場定格（留在原地、往後仰），砸飛的人飛到兩個人中間也定格，再拍。
func _shoot_crash_far() -> void:
	_stage([&"crash_far"], {_c[0]: Vector3(-5.8, 0, 0.5), _c[1]: Vector3(-2.2, 0, 0), _c[2]: Vector3(-0.5, 0, -0.35), _c[3]: Vector3(2.5, 0, 0.45)})
	_no_wall()
	_views = [
		["A", Vector3(-0.4, 3.4, 8.8), Vector3(-0.4, 0.8, 0), 40.0],
		["B", Vector3(-0.4, 4.6, 8.3), Vector3(-0.4, 0.7, 0), 40.0],
	]
	_look(_views[0][1], _views[0][2], _views[0][3])
	_on_crash = func(_flyer: SlimeCharacter, victim: SlimeCharacter) -> void: victim.hit_stop.time_left = 600.0
	await _slash(Vector3(-3.0, 0, 0))
	await _until(func() -> bool: return _crashes >= 1, 6.0)
	_pose(_c[2], 0.18, Vector3(1, 0, -0.3), 28.0)
	for stop: float in [0.2, 0.8]:
		await _until(func() -> bool: return _c[1].global_position.x >= stop or _crashes >= 2, 3.0)
		_hold([_c[1]], 600.0)
		print("[cardart] 撞了還飛，飛到 %.2f（撞了 %d 個）" % [_c[1].global_position.x, _crashes])
		await _layers("crash_far", "at%d" % roundi(stop * 10.0), _c)
		if stop > 0.5:
			# 主角砸下去的光還很亮，等它收掉再拍一次（地上的箭頭還在）。
			await get_tree().create_timer(0.14, false).timeout
			await _layers("crash_far", "at%d_later" % roundi(stop * 10.0), _c)
		_hold([_c[1]], 0.0)
	await _until(func() -> bool: return _crashes >= 2, 6.0)
	await _burst("crash_far_next", [0.0, 0.02, 0.04])
	_on_crash = Callable()
	_pose(_c[2], 0.0, Vector3.RIGHT, 0.0)
	_hold([_c[2], _c[3]], 0.0)


## 撞倒一串（擺拍）：真的打是一瞬間疊成一團。這裡真的一個撞一個（撞到人的那個當場定格），四個都撞完、
## 特效播完之後再擺成一排：越早被撞的倒得越斜，像骨牌；地上的金線照牌的特效擺，火花是遊戲真的打中火花。
const CHAIN_X: Array[float] = [-2.9, -1.35, 0.2, 1.75]
## 擺成一排之後每個人站哪。
const CHAIN_ROW: Array[float] = [-2.25, -0.9, 0.45, 1.75]
## 兩種擺法：[名字, 每個人離地多高, 每個人往前倒幾度]。
const CHAIN_POSES: Array = [
	["fly", [0.7, 0.75, 0.48, 0.1], [70.0, 58.0, 40.0, 14.0]],
	["domino", [0.28, 0.22, 0.14, 0.05], [62.0, 48.0, 32.0, 14.0]],
]


func _shoot_crash_chain() -> void:
	var row: Array[SlimeCharacter] = [_c[1], _c[2], _c[3], _c[6]]
	var places: Dictionary[SlimeCharacter, Vector3] = {_c[0]: Vector3(-6.6, 0, 0.4)}
	for i in row.size():
		places[row[i]] = Vector3(CHAIN_X[i], 0, 0)
	_stage([&"crash_chain"], places)
	_no_wall()
	_views = [
		["A", Vector3(-1.25, 3.0, 8.6), Vector3(-1.25, 0.8, 0), 40.0],
		["B", Vector3(-1.25, 4.4, 8.0), Vector3(-1.25, 0.6, 0), 40.0],
	]
	_look(_views[0][1], _views[0][2], _views[0][3])
	_on_crash = func(flyer: SlimeCharacter, _victim: SlimeCharacter) -> void: flyer.hit_stop.time_left = 600.0
	await _slash(Vector3(-3.7, 0, 0))
	await _until(func() -> bool: return _crashes >= 3, 6.0)
	_on_crash = Callable()
	await get_tree().create_timer(0.03, false).timeout
	_hold(row, 600.0)
	# 等真的特效播完，把人排好，金線照排好的位置擺。
	await get_tree().create_timer(1.6, false).timeout
	for i in row.size():
		_clear_trail(row[i])
		row[i].global_position = Vector3(CHAIN_ROW[i], 0, 0)
	for i in range(1, row.size()):
		PerkVfx.crash_chain(_gm, Vector3(CHAIN_ROW[i - 1] + 0.35, 0, 0.1), Vector3(CHAIN_ROW[i] + 0.35, 0, 0.1))
		_keep_mark(_gm.get_child(_gm.get_child_count() - 1) as Node3D, false)
	for pose: Array in CHAIN_POSES:
		for i in row.size():
			_pose(row[i], pose[1][i], Vector3.RIGHT, pose[2][i])
		await get_tree().process_frame
		await _layers("crash_chain", pose[0], _c, false, true)
		# 每個被撞的人身上一顆打中火花（遊戲真的打中就是放這個），放出來馬上拍。
		for i in range(1, row.size()):
			GameEvents.character_hit.emit(row[i], row[i - 1], 0, false)
		await get_tree().create_timer(0.03, false).timeout
		await _layers("crash_chain", pose[0] + "_spark", _c, false, true)
		await get_tree().create_timer(1.2, false).timeout
	_clear_marks()
	for who in row:
		_pose(who, 0.0, Vector3.RIGHT, 0.0)
	_hold(row, 0.0)


## 全場震飛：撞到人的那一刻三圈往外推，全場對手都飛出去。
func _shoot_crash_quake() -> void:
	_stage([&"crash_quake"], {
		_c[0]: Vector3(-5.4, 0, 1.8), _c[1]: Vector3(-1.9, 0, 0.9), _c[2]: Vector3(0.2, 0, 0.2),
		_c[3]: Vector3(2.9, 0, -1.4), _c[4]: Vector3(-0.4, 0, -2.9), _c[6]: Vector3(2.6, 0, 2.0),
	})
	_no_wall()
	_look(Vector3(0.2, 9.0, 10.5), Vector3(0.2, 0, -0.2), 50.0)
	await _slash(Vector3(-2.6, 0, 1.15))
	await _until(func() -> bool: return _crashes >= 1, 6.0)
	await _burst("crash_quake", [0.1, 0.18, 0.26, 0.34, 0.42, 0.5, 0.58, 0.66])


# ---------- 連跳、陷阱、玩命三派 ----------

## 回得更快：剛落地（圈還在），人已經又跳起來、快砸到旁邊那個人。落地那一格後製疊在後面。兩個落點排得近，人才大。
func _shoot_combo_quick() -> void:
	_stage([&"combo_quick"], {_c[0]: Vector3(-5.4, 0, 0.4), _c[1]: Vector3(1.2, 0, 0)})
	_no_wall()
	_look(Vector3(-1.0, 3.4, 11.0), Vector3(-1.0, 2.0, 0), 40.0)
	await get_tree().create_timer(0.7, false).timeout
	await _hops("combo_quick", [Vector3(-2.6, 0, 0.3)])
	await _free()
	_c[0].slash.cooldown_left = 0.0
	_c[0].slash._start_cast(Vector3(0.5, 0, 0.1))
	await _burst("combo_quick_air", [0.44, 0.5, 0.54, 0.58, 0.62, 0.66, 0.7])


## 多存一跳：連跳三下，三次落地後製並排。
func _shoot_combo_store() -> void:
	_stage([&"combo_store"], {_c[0]: Vector3(-6.6, 0, 0.3)})
	_no_wall()
	_look(Vector3(0.0, 3.8, 11.0), Vector3(0.0, 0.9, 0), 40.0)
	await get_tree().create_timer(0.7, false).timeout
	await _hops("combo_store", [Vector3(-3.5, 0, 0.3), Vector3(0.0, 0, 0.3), Vector3(3.5, 0, 0.3)])


## 越砸越痛：已經連續砸中三下，這一下被砸的人頭上三個金色箭頭。
func _shoot_combo_streak() -> void:
	_stage([&"combo_streak"], {_c[0]: Vector3(-5.2, 0, 0.4), _c[1]: Vector3(-1.0, 0, 0)})
	_c[0].perks.set(&"_streak", Perks.STREAK_MOST)
	_no_wall()
	_look(Vector3(-1.3, 2.7, 8.2), Vector3(-1.3, 1.3, 0), 40.0)
	await _slash(Vector3(-1.7, 0, 0.1))
	await _landed()
	await get_tree().create_timer(0.03, false).timeout
	_hold([_c[1]], 2.0)
	await _burst("combo_streak", [0.0, 0.03, 0.06, 0.1, 0.15])
	_hold([_c[1]], 0.0)


## 存四跳：連跳四下，一下砸一個人，四次落地後製並排。落點在人的鏡頭這一側，人才會往後飛、不會飛進下一格。
const FOUR_X: Array[float] = [-4.5, -1.5, 1.5, 4.5]


func _shoot_combo_four() -> void:
	var row: Array[SlimeCharacter] = [_c[1], _c[2], _c[3], _c[6]]
	var places: Dictionary[SlimeCharacter, Vector3] = {_c[0]: Vector3(-7.4, 0, 0.9)}
	var spots: Array[Vector3] = []
	for i in row.size():
		places[row[i]] = Vector3(FOUR_X[i] + 0.3, 0, -0.5)
		spots.append(Vector3(FOUR_X[i], 0, 0.5))
	_stage([&"combo_four"], places)
	_no_wall()
	_look(Vector3(0.0, 4.4, 12.6), Vector3(0.0, 0.9, 0), 40.0)
	await get_tree().create_timer(0.7, false).timeout
	await _hops("combo_four", spots)


## 再震一次：砸中人之後 1 秒，原地再震一小圈（那一跳的七成）。第一下真的砸中人（那個人定在原地），
## 大劍客砸完走到旁邊，被砸中的人擺回圈中間；1 秒到了金色那一小圈炸開，他再被震一次。
const ECHO_SPOT := Vector3(0.4, 0, 0.1)


func _shoot_trap_echo() -> void:
	_stage([&"trap_echo"], {_c[0]: Vector3(-4.8, 0, 0.5), _c[1]: Vector3(1.2, 0, -0.1)})
	_no_wall()
	_look(Vector3(-1.2, 3.6, 9.0), Vector3(-1.2, 1.0, 0), 40.0)
	await _slash(ECHO_SPOT)
	await _landed()
	await get_tree().create_timer(0.03, false).timeout
	_hold([_c[1]], 600.0)
	var echoes: Array = _c[0].perks.get(&"_echoes")
	assert(not echoes.is_empty(), "再震一次沒排上：這一下沒砸中人")
	await _free()
	_c[0].stand_at(Vector3(-2.9, 0, 0.7), ECHO_SPOT)
	_clear_trail(_c[1])
	_c[1].global_position = ECHO_SPOT + Vector3(0.15, 0, -0.1)
	await _snap("trap_echo_wait")
	await _until(func() -> bool: return echoes.is_empty(), 3.0)
	_hold([_c[1]], 2.0)
	await _burst("trap_echo", [0.0, 0.03, 0.06, 0.1, 0.15, 0.2, 0.24, 0.28])
	_hold([_c[1]], 0.0)


## 留個假人：大劍客跳走，起跳的地方留一個假的自己（主角的模型，金色半透明）；對手被騙，砸在假人上，真的大劍客已經站在旁邊。
## 兩個人都跳得近，人才大。假人本來只站 1 秒、一律面向鏡頭；這裡叫它別淡掉、轉個角度（看得出頭上那一片羽毛），等對手砸下來。
const DECOY_TURN_DEG := -40.0
## 對手飛到幾成的時候各拍一張。
const DECOY_DIVES: Array[float] = [0.75, 0.8, 0.84, 0.88]


func _shoot_trap_decoy() -> void:
	var from := Vector3(-0.4, 0, 0.3)
	var to := Vector3(2.5, 0, 0.5)
	_stage([&"trap_decoy"], {_c[0]: from, _c[1]: Vector3(-3.8, 0, 0.6)})
	_no_wall()
	_look(Vector3(0.0, 3.4, 10.4), Vector3(0.0, 1.8, 0), 40.0)
	await get_tree().create_timer(0.7, false).timeout
	_c[0].slash._start_cast(to)
	await _until(func() -> bool: return _c[0].perks.get(&"_decoy") != null, 3.0)
	var stand_in := _c[0].perks.get(&"_decoy") as Node3D
	assert(stand_in != null, "假人沒放出來")
	stand_in.set_process(false)
	stand_in.rotation_degrees.y = DECOY_TURN_DEG
	_c[0].perks.set(&"_decoy_left", 600.0)
	await _landed()
	await _free()
	_c[0].stand_at(to, Vector3(0.5, 0, 4.0))
	# 大劍客落地的圈跟塵土先散掉。
	await get_tree().create_timer(0.6, false).timeout
	await _snap("trap_decoy_before")
	# 對手快砸到假人的那幾刻（假人還在、腳下是對手的紅圈）。
	_c[1].slash._start_cast(from)
	for i in DECOY_DIVES.size():
		await _until(func() -> bool: return _c[1].state == SlimeCharacter.State.AIRBORNE and _c[1].slash.air_progress() >= DECOY_DIVES[i], 3.0)
		await _snap("trap_decoy_dive%d" % i)
	await _landed(_c[1])
	await _burst("trap_decoy", [0.0, 0.03, 0.06, 0.1])


## 吸過來：落地沒砸到人，兩圈金色往中間縮，附近三個人被拖到腳邊。
func _shoot_trap_pull() -> void:
	_stage([&"trap_pull"], {_c[0]: Vector3(-5.4, 0, 0.4), _c[1]: Vector3(2.4, 0, -1.6), _c[2]: Vector3(2.0, 0, 1.9), _c[3]: Vector3(-3.4, 0, -1.4)})
	_no_wall()
	_look(Vector3(-0.4, 7.0, 9.4), Vector3(-0.4, 0.3, 0), 44.0)
	await _slash(Vector3(-0.4, 0, 0))
	await _landed()
	await _burst("trap_pull", [0.2, 0.35, 0.45, 0.5, 0.51, 0.52, 0.53, 0.54, 0.56, 0.6])


## 一路放火：從起跳點到落點燒成一條（自己放的是金色火苗），站在路上的兩個對手被燒。跳得短一點，鏡頭才拉得近。
func _shoot_trap_fire() -> void:
	_stage([&"trap_fire"], {_c[0]: Vector3(-3.2, 0, 0.3), _c[1]: Vector3(-1.6, 0, 0.35), _c[2]: Vector3(-3.0, 0, 0.0)})
	_no_wall()
	_look(Vector3(-1.0, 3.8, 8.4), Vector3(-1.0, 0.7, 0), 40.0)
	await _slash(Vector3(1.3, 0, 0.3))
	await _landed()
	await _burst("trap_fire", [0.1, 0.2, 0.3, 0.45, 0.6, 0.8, 1.0, 1.2])


## 圈外回血：站在圈外的毒霧裡砸中人，身上冒綠色十字。圈先縮小、固定住，拍完放回整個場地。
func _shoot_risk_outside() -> void:
	_stage([&"risk_outside"], {_c[0]: Vector3(-7.0, 0, 0.4), _c[1]: Vector3(-4.0, 0, 0)})
	_no_wall()
	var lethal := _gm.safe_zone.lethal
	_gm.safe_zone.lethal = false
	_gm.safe_zone.hold_at(0.3)
	_gm.safe_zone.visible = true
	_look(Vector3(-3.4, 3.2, 8.8), Vector3(-3.4, 1.1, 0), 40.0)
	await _slash(Vector3(-4.7, 0, 0.1))
	await _landed()
	await _burst("risk_outside", [0.03, 0.08, 0.14, 0.2, 0.3])
	_gm.safe_zone.visible = false
	_gm.safe_zone.hold_at(1.0)
	_gm.safe_zone.lethal = lethal


## 打倒回血：把人打倒，身上冒綠色十字。會真的打倒一個人，所以排在最後面拍。
func _shoot_risk_feast() -> void:
	_stage([&"risk_feast"], {_c[0]: Vector3(-5.2, 0, 0.4), _c[1]: Vector3(-1.0, 0, 0)})
	_c[1].health.setup(10)
	_no_wall()
	_look(Vector3(-0.9, 2.7, 8.4), Vector3(-0.9, 1.3, 0), 40.0)
	await _slash(Vector3(-1.7, 0, 0.1))
	await _landed()
	await _burst("risk_feast", [0.2, 0.25, 0.3, 0.36, 0.42, 0.5])


## 擋下致命一擊：只剩一點血的大劍客被砸中，身上一顆金色尖刺光，旁邊的人被彈開。
func _shoot_risk_last() -> void:
	_stage([&"risk_last"], {_c[0]: Vector3(0.0, 0, 0.3), _c[1]: Vector3(-4.2, 0, 0.3), _c[2]: Vector3(2.0, 0, -0.9)})
	_c[0].health.setup(5)
	# 大劍客轉過來面向鏡頭這一側（不然只看得到背後）。
	_c[0].stand_at(Vector3(0.0, 0, 0.3), Vector3(-2.0, 0, 3.5))
	_no_wall()
	_look(Vector3(0.0, 3.2, 9.0), Vector3(0.0, 1.2, 0), 40.0)
	await get_tree().create_timer(0.7, false).timeout
	_c[1].slash._start_cast(Vector3(-1.2, 0, 0.3))
	await _landed(_c[1])
	await _burst("risk_last", [0.0, 0.03, 0.06, 0.1, 0.15, 0.2])


## 超大一跳：一個大圈（平常的 1.25 倍）罩住三個對手。三個人先定住一下，圈長出來的時候人還在圈裡。
func _shoot_risk_giant() -> void:
	_stage([&"risk_giant"], {_c[0]: Vector3(-6.4, 0, 0.6), _c[1]: Vector3(-2.0, 0, -0.6), _c[2]: Vector3(1.8, 0, -0.9), _c[3]: Vector3(0.5, 0, 2.0)})
	_no_wall()
	_look(Vector3(0.0, 7.4, 9.6), Vector3(0.0, 0.3, 0), 44.0)
	await _slash(Vector3(-0.1, 0, 0.1))
	await _landed()
	await get_tree().create_timer(0.02, false).timeout
	_hold([_c[1], _c[2], _c[3]], 2.0)
	await _burst("risk_giant", [0.0, 0.03, 0.06, 0.1, 0.14, 0.2])
	_hold([_c[1], _c[2], _c[3]], 0.0)


# ---------- 五個強化 ----------

## 瞬發：一按就到。主角身後一串殘影，人已經砸在對手身上。
func _shoot_boon_instant() -> void:
	_stage([], {_c[0]: Vector3(-4.4, 0, 0.3), _c[1]: Vector3(2.0, 0, 0)})
	_no_wall()
	_wear_boon(&"boon_instant")
	_look(Vector3(-0.4, 2.6, 9.4), Vector3(-0.4, 1.2, 0), 40.0)
	await _slash(Vector3(1.2, 0, 0))
	await _burst("boon_instant", [0.1, 0.12, 0.14, 0.16, 0.18, 0.2, 0.22])
	_drop_boon()


## 二段：第一跳落地（小圈），馬上再跳一下（大圈）。兩次落地各拍幾格，後製把第一次疊在後面。
func _shoot_boon_double() -> void:
	_stage([], {_c[0]: Vector3(-6.4, 0, 0.4), _c[1]: Vector3(1.5, 0, -0.4), _c[2]: Vector3(2.1, 0, 0.9)})
	_no_wall()
	_wear_boon(&"boon_double")
	_look(Vector3(-0.6, 3.6, 10.6), Vector3(-0.6, 0.9, 0), 40.0)
	await _slash(Vector3(-3.6, 0, 0.3))
	await _landed()
	await _burst("boon_double_a", [0.02, 0.06, 0.1])
	await _free()
	_c[0].slash._start_cast(Vector3(1.1, 0, 0.3))
	await _landed()
	await _burst("boon_double_b", [0.02, 0.05, 0.08, 0.11, 0.14])
	_drop_boon()


## 震盪（擺拍）：真的砸下去，被砸中的兩個人當場定格，擺到主角旁邊站著暈（頭上的星星是牌「撞牆會暈」同一個特效；
## 遊戲裡震盪暈住的人頭上沒有星星，這裡借來用，不然看不出是暈）。
const SHOCK_SPOTS: Array[Vector3] = [Vector3(1.9, 0, -0.7), Vector3(2.5, 0, 1.0)]


func _shoot_boon_shock() -> void:
	_stage([], {_c[0]: Vector3(-5.2, 0, 0.4), _c[1]: Vector3(-1.2, 0, -0.2), _c[2]: Vector3(-0.4, 0, 0.9)})
	_no_wall()
	_wear_boon(&"boon_shock")
	_look(Vector3(-0.3, 3.2, 8.6), Vector3(-0.3, 1.0, 0), 40.0)
	await _slash(Vector3(-1.6, 0, 0.3))
	await _landed()
	await get_tree().create_timer(0.03, false).timeout
	var hit: Array[SlimeCharacter] = [_c[1], _c[2]]
	_hold([_c[0], _c[1], _c[2]], 600.0)
	for i in hit.size():
		_clear_trail(hit[i])
		hit[i].global_position = _c[0].global_position + SHOCK_SPOTS[i]
		_pose(hit[i], 0.0, SHOCK_SPOTS[i], 14.0)
		PerkVfx.daze(hit[i])
	await _burst("boon_shock", [0.02, 0.05, 0.08, 0.12, 0.16, 0.22])
	for who in hit:
		_pose(who, 0.0, Vector3.RIGHT, 0.0)
	_hold([_c[0], _c[1], _c[2]], 0.0)
	_drop_boon()


## 致命：第一下砸中小兵，直接倒。會真的打倒一個人，所以排在最後面拍。
func _shoot_boon_lethal() -> void:
	_stage([], {_c[0]: Vector3(-5.2, 0, 0.4), _c[6]: Vector3(-1.0, 0, 0)})
	_no_wall()
	_wear_boon(&"boon_lethal")
	_look(Vector3(-0.9, 2.6, 8.4), Vector3(-0.9, 1.1, 0), 40.0)
	await _slash(Vector3(-1.7, 0, 0.1))
	await _landed()
	await _burst("boon_lethal", [0.18, 0.2, 0.22, 0.24, 0.26, 0.29])
	_drop_boon()


## 連鎖：打倒左邊那個人（落點在他右邊，他往左飛、倒在地上），馬上一按就到、撲向右邊那個。
## 會真的打倒一個人，所以排在最後面拍。
func _shoot_boon_chain() -> void:
	_stage([], {_c[0]: Vector3(-6.4, 0, 0.5), _c[3]: Vector3(-3.2, 0, -0.1), _c[2]: Vector3(0.8, 0, 0.2)})
	_c[3].health.setup(10)
	_no_wall()
	_wear_boon(&"boon_chain")
	_look(Vector3(-2.0, 4.0, 12.5), Vector3(-2.0, 1.4, 0), 40.0)
	await _slash(Vector3(-2.4, 0, 0.3))
	await _landed()
	await _free()
	_c[0].slash._start_cast(Vector3(0.2, 0, 0.2))
	await _burst("boon_chain", [0.0, 0.02, 0.04, 0.06, 0.08, 0.1, 0.12, 0.15])
	_drop_boon()


# ---------- 五件怪事 ----------
# 怪事的圖有背景：把場地的一角叫回來，人是模型直接擺姿勢（_actor），不是場上那幾個會動的角色。

## 老兵：穿舊盔甲的大劍客（主角的造型，布料換成灰的），站在旗子跟火盆前面。
func _shoot_veteran() -> void:
	_event_at(180.0)
	_actor(FoeLook.hero_id(), Color("8d8478"), &"idle", 0.4, _e(3.0, 0.3), _e(7.0, -1.6), 1.1)
	_look(_e(9.6, 0.0, 1.5), _e(3.0, 0.25, 1.45), 38.0)
	await _photo("event_veteran")
	_event_done()


## 賭徒：瘦猴舉手叫囂，後面站兩個人（賭你打不倒兩個）。
func _shoot_gambler() -> void:
	_event_at(120.0)
	_actor("monkey", FoeLook.color(&"monkey"), &"victory", 0.6, _e(3.2, -0.5), _e(7.0, 0.3), 1.15)
	_actor("", TeamPalette.COLORS[1], &"idle", 0.2, _e(1.9, 1.0), _e(7.0, 0.0))
	_actor("", TeamPalette.COLORS[2], &"idle", 0.9, _e(1.6, 2.3), _e(7.0, 0.0))
	_look(_e(10.2, 0.4, 1.6), _e(3.0, 0.4, 1.5), 38.0)
	await _photo("event_gambler")
	_event_done()


## 貴族的禮物：地上一隻雞腿、一面戰鼓，後面是看台上的人。
func _shoot_gift() -> void:
	_event_at(60.0)
	_prop(&"chicken", _e(3.0, 1.2), 1.5)
	_prop(&"drum", _e(2.8, 2.7), 1.5)
	_look(_e(7.2, 1.95, 1.0), _e(2.0, 1.95, 0.9), 38.0)
	await _photo("event_gift")
	_event_done()


## 換牌的人：背著一大桶東西的人（炸彈兵的造型），站在門口。
func _shoot_trader() -> void:
	_event_at(240.0)
	_actor("bomber", FoeLook.color(&"bomber"), &"idle", 0.3, _e(3.2, 0.2), _e(7.0, 2.6), 1.15)
	_look(_e(9.8, 0.0, 1.5), _e(3.0, 0.3, 1.45), 38.0)
	await _photo("event_trader")
	_event_done()


## 想跟你走的新兵：新兵舉著劍追上來，主角在前面回頭（背對鏡頭）。
func _shoot_follower() -> void:
	_event_at(300.0)
	_actor("", TeamPalette.COLORS[2], &"victory", 0.6, _e(2.9, 0.5), _e(7.0, -0.4), 0.95)
	_actor(FoeLook.hero_id(), TeamPalette.player_color(), &"idle", 0.0, _e(5.0, -1.0), _e(2.9, 0.5), 1.0)
	_look(_e(10.4, -0.3, 1.7), _e(3.0, -0.2, 1.4), 38.0)
	await _photo("event_follower")
	_event_done()


func _shoot_event_probe() -> void:
	_stage([], {})
	_no_wall()
	_backdrop(true)
	for i in 6:
		var toward := Vector3.RIGHT.rotated(Vector3.UP, -TAU * i / 6.0)
		_look(toward * (ArenaBounds.radius - 7.0) + Vector3.UP * 1.3, toward * (ArenaBounds.radius + 1.0) + Vector3.UP * 1.7, 45.0)
		await _photo("event_probe_%d" % i)
	_backdrop(false)


func _shoot_probe() -> void:
	_stage([], {})
	_wall_at(Vector3.RIGHT, 180.0)
	_look(Vector3(0, 24, 0.01), Vector3.ZERO, 50.0)
	await _snap("probe_top")
	for i in 12:
		var toward := Vector3.RIGHT.rotated(Vector3.UP, -TAU * i / 12.0)
		_look(Vector3(0, 1.8, 0) - toward * 2.0, toward * 8.0 + Vector3.UP * 0.8, 55.0)
		await _snap("probe_%02d" % i)


# ---------- 工具 ----------

## 介面、地板、看台、縮圈都收掉；只剩角色、特效，還有另外切出來的一段牆。
func _strip() -> void:
	for node in _gm.find_children("*", "CanvasLayer", true, false):
		(node as CanvasLayer).visible = false
	for node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(node as CanvasLayer).visible = false
	_gm.safe_zone.visible = false
	var dressing := _gm.arena.get_node("ArenaDressing") as Node3D
	for child in dressing.get_children():
		if child is Node3D and (child as Node3D).visible:
			_dressing.append(child as Node3D)
			(child as Node3D).visible = false
	_wall_source = dressing.find_child("Wall", true, false) as MeshInstance3D
	for character in _c:
		var ring := character.visual.get("_foot_ring") as Node3D
		if ring != null:
			ring.visible = false
	for child in _gm.get_children():
		if child is AimIndicator:
			(child as Node3D).visible = false
	get_window().scaling_3d_scale = 1.0
	get_viewport().msaa_3d = Viewport.MSAA_4X
	_camera = Camera3D.new()
	_camera.name = "CardCamera"
	_camera.near = 0.1
	_camera.far = 200.0
	_gm.add_child(_camera)
	_camera.make_current()
	print("[cardart] 場上的東西：%s" % [_gm.get_children().map(func(node: Node) -> String: return "%s(%s)" % [node.name, node.get_class()])])
	print("[cardart] 場地的東西：%s" % [dressing.get_children().map(func(node: Node) -> String: return "%s(%s)" % [node.name, node.get_class()])])


## 全部站好、血補滿、牌換成 cards（玩家拿）。沒寫位置的人藏起來、設成打不到（牌挑對手時不會挑到他）。
func _stage(cards: Array[StringName], places: Dictionary[SlimeCharacter, Vector3]) -> void:
	seed(20261227)
	_walls = 0
	_crashes = 0
	var spare := 0
	for character in _c:
		character.perks.clear()
		var on_stage := places.has(character)
		var at: Vector3 = places.get(character, FAR + Vector3(2.0 * spare, 0, 0))
		spare += int(not on_stage)
		character.stand_at(at, _c[0].global_position if character != _c[0] else Vector3.ZERO)
		character.health.setup(1000)
		character.invuln_left = 0.0 if on_stage else 9999.0
		character.visible = on_stage
	for id in cards:
		_c[0].perks.add(id)


## 牆那一段的座標：離牆 depth 公尺、沿著牆往鏡頭這邊 side 公尺、離地 height 公尺。
func _w(depth: float, side: float, height := 0.0) -> Vector3:
	var along := Vector3(-_wall_dir.z, 0.0, _wall_dir.x)
	return _wall_dir * (ArenaBounds.radius - depth) + along * side + Vector3.UP * height


## 牆上的點：沿著牆（彎的）往鏡頭右邊 side 公尺、離牆 depth 公尺、離地 height 公尺。_w 把牆當直的，離中間遠了會插進牆裡。
func _rim(side: float, depth: float, height := 0.0) -> Vector3:
	return _wall_dir.rotated(Vector3.UP, -side / ArenaBounds.radius) * (ArenaBounds.radius - depth) + Vector3.UP * height


## 在 _rim 的 side 那裡，沿著牆往右是哪個方向。
func _along(side: float) -> Vector3:
	var out := _wall_dir.rotated(Vector3.UP, -side / ArenaBounds.radius)
	return Vector3(-out.z, 0.0, out.x)


func _look(from: Vector3, at: Vector3, fov: float) -> void:
	_camera.fov = fov
	_camera.look_at_from_position(from, at)


## 只留朝 toward 那個方向的一段牆（左右各 WALL_HALF_DEG 度）。整顆石頭、整根木樁一起留或一起拿掉，邊緣才不會切一半。
func _wall_at(toward: Vector3, half_deg := WALL_HALF_DEG) -> void:
	if _wall_chunk != null:
		_wall_chunk.queue_free()
		_wall_chunk = null
	var source := _wall_source.mesh
	var to_world := _wall_source.global_transform
	var middle := atan2(toward.z, toward.x)
	var limit := deg_to_rad(half_deg)
	var chunk := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
		# 位置一樣的頂點算同一顆，連在一起的三角形是同一塊。
		var parent: PackedInt32Array = PackedInt32Array(range(points.size()))
		var seen: Dictionary[Vector3i, int] = {}
		for i in points.size():
			var key := Vector3i((points[i] * 500.0).round())
			if seen.has(key):
				parent[i] = seen[key]
			else:
				seen[key] = i
		var find := func(i: int) -> int:
			while parent[i] != i:
				parent[i] = parent[parent[i]]
				i = parent[i]
			return i
		for t in range(0, indices.size(), 3):
			var a: int = find.call(indices[t])
			for k in [1, 2]:
				var b: int = find.call(indices[t + k])
				if a != b:
					parent[b] = a
		# 每一塊的角度範圍。
		var low: Dictionary[int, float] = {}
		var high: Dictionary[int, float] = {}
		for i in points.size():
			var at := to_world * points[i]
			var angle := wrapf(atan2(at.z, at.x) - middle, -PI, PI)
			var root: int = find.call(i)
			low[root] = minf(low.get(root, angle), angle)
			high[root] = maxf(high.get(root, angle), angle)
		var kept := PackedInt32Array()
		for t in range(0, indices.size(), 3):
			var root: int = find.call(indices[t])
			var whole: bool = high[root] - low[root] < limit
			var inside := false
			if whole:
				inside = absf((low[root] + high[root]) * 0.5) < limit
			else:
				var center := to_world * ((points[indices[t]] + points[indices[t + 1]] + points[indices[t + 2]]) / 3.0)
				inside = absf(wrapf(atan2(center.z, center.x) - middle, -PI, PI)) < limit
			if inside:
				kept.append_array([indices[t], indices[t + 1], indices[t + 2]])
		if kept.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = kept
		chunk.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		chunk.surface_set_material(chunk.get_surface_count() - 1, source.surface_get_material(surface))
	_wall_chunk = MeshInstance3D.new()
	_wall_chunk.name = "WallChunk"
	_wall_chunk.mesh = chunk
	_wall_chunk.material_override = _wall_source.material_override
	_wall_chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gm.add_child(_wall_chunk)
	_wall_chunk.global_transform = to_world


func _no_wall() -> void:
	if _wall_chunk != null:
		_wall_chunk.queue_free()
		_wall_chunk = null


## 玩家真的跳斬砸在 target（先等大家站好）。
func _slash(target: Vector3) -> void:
	await get_tree().create_timer(0.7, false).timeout
	_walls = 0
	_crashes = 0
	_c[0].slash._start_cast(target)


## 這幾個人原地定格 seconds 秒（真實時間；遊戲本來打中就會頓一下，這裡頓久一點，讓特效長出來）。給 0 就放開。
func _hold(who: Array[SlimeCharacter], seconds: float) -> void:
	for character in who:
		character.hit_stop.time_left = seconds


## 定格中的人擺姿勢：離地多高、往 toward（世界方向）倒幾度。只有被 _hold 住的人擺得住，放開就照遊戲的來。
func _pose(character: SlimeCharacter, height: float, toward: Vector3, degrees: float) -> void:
	var pivot := character.visual.get("_height_pivot") as Node3D
	var core := character.visual.get("_core") as Node3D
	pivot.position.y = height
	core.basis = Basis.IDENTITY if is_zero_approx(degrees) else Basis(Vector3.UP.cross(toward.normalized()).normalized(), deg_to_rad(degrees))


## 牌的特效剛放出來就叫它別動：停在長好的樣子，不會自己消失（拍完用 _clear_marks 收掉）。
## faces：這個特效是面向鏡頭的（牆上的靶），換角度時要跟著轉；貼在地上的給 false。
func _keep_mark(mark: Node3D, faces: bool) -> void:
	mark.set_process(false)
	mark.call(&"_show", 0.5)
	mark.set_meta(&"faces", faces)
	_marks.append(mark)


## 把這個人身後的拖尾、殘影收掉（定格中的人拖尾會一直留在原地）。
func _clear_trail(character: SlimeCharacter) -> void:
	var trail: Node = _gm.get_node("ImpactFeedback").call(&"trail_of", character)
	if trail != null:
		trail.call(&"_clear")


func _clear_marks() -> void:
	for mark in _marks:
		mark.queue_free()
	_marks.clear()


## _views 的每個角度各拍一層，存成 <shot>_<角度>_<layer>。who 是這一層要留下的人，wall、marks 是牆跟自己擺的特效留不留。
## 藏起來的人拖尾會被收掉（CombatTrail），所以分層拍的牌路線要後製畫。
func _layers(shot: String, layer: String, who: Array, wall := false, marks := false) -> void:
	var things: Array[Node3D] = []
	things.assign(_c)
	things.append_array(_marks)
	if _wall_chunk != null:
		things.append(_wall_chunk)
	var stay: Array[Node3D] = []
	stay.assign(who)
	var was: Dictionary[Node3D, bool] = {}
	for thing in things:
		was[thing] = thing.visible
		var kept: bool = thing in stay or (wall and thing == _wall_chunk) or (marks and thing in _marks)
		thing.visible = was[thing] and kept
	for view: Array in _views:
		_look(view[1], view[2], view[3])
		for mark in _marks:
			if mark.get_meta(&"faces"):
				mark.call(&"_face_camera", 0.0)
				mark.call(&"_show", 0.5)
		await _snap("%s_%s_%s" % [shot, view[0], layer])
	for thing in things:
		thing.visible = was[thing]


## 把幾個世界座標在每個角度的畫面上是哪一點記下來（<shot>_<角度>.json），後製畫路線用。
func _note(shot: String, points: Dictionary[String, Vector3]) -> void:
	for view: Array in _views:
		_look(view[1], view[2], view[3])
		var seen := {"size": [get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y]}
		for key in points:
			var at := _camera.unproject_position(points[key])
			seen[key] = [at.x, at.y]
		var file := FileAccess.open(RAW_DIR + "%s_%s.json" % [shot, view[0]], FileAccess.WRITE)
		file.store_string(JSON.stringify(seen))


## 照 delays 每一格拍一次（秒，從現在算）。
func _burst(shot: String, delays: Array) -> void:
	var clock := 0.0
	for i in delays.size():
		var wait: float = delays[i] - clock
		if wait > 0.0:
			await get_tree().create_timer(wait, false).timeout
		clock = delays[i]
		await _snap("%s_%d" % [shot, i])


## 整個遊戲停住，黑底、白底各拍一張。
func _snap(shot: String) -> void:
	var tree := get_tree()
	tree.paused = true
	# 被打的閃白收掉，不然整個人是一片白，看不出是誰。
	for character in _c:
		character.visual.set(&"_flash", 0.0)
		character.visual.call(&"_update_overlay")
	for pair: Array in [["b", Color.BLACK], ["w", Color.WHITE]]:
		RenderingServer.set_default_clear_color(pair[1])
		await tree.process_frame
		await DrawnFrame.wait(tree)
		var path := ProjectSettings.globalize_path(RAW_DIR + "%s_%s.png" % [shot, pair[0]])
		var error := get_viewport().get_texture().get_image().save_png(path)
		if error != OK:
			push_error("[cardart] 存不了 %s" % path)
	# 存檔那一格特別久，直接放開的話下一格會一口氣跳很遠（飛的人直接飛過頭）：先空轉兩格。
	await tree.process_frame
	await tree.process_frame
	tree.paused = false


## 等這個人（沒寫就是玩家）這一跳落地。
func _landed(who: SlimeCharacter = null) -> void:
	var jumper := _c[0] if who == null else who
	await _until(func() -> bool: return jumper.state == SlimeCharacter.State.AIRBORNE, 3.0)
	await _until(func() -> bool: return jumper.state != SlimeCharacter.State.AIRBORNE, 3.0)


## 等玩家收招完、可以再出手。
func _free() -> void:
	await _until(func() -> bool: return _c[0].state == SlimeCharacter.State.FREE, 3.0)


## 玩家照 spots 一個一個跳過去，每次落地後一點點拍一張 <shot>_<第幾跳>；每個落點在畫面上的位置記在 <shot>.json（後製照這個把幾次落地並排）。
func _hops(shot: String, spots: Array[Vector3]) -> void:
	var seen := {"size": [get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y], "spots": []}
	for i in spots.size():
		await _free()
		_c[0].slash.cooldown_left = 0.0
		_c[0].slash._start_cast(spots[i])
		await _landed()
		await get_tree().create_timer(0.05, false).timeout
		await _snap("%s_%d" % [shot, i])
		var at := _camera.unproject_position(spots[i])
		(seen["spots"] as Array).append([at.x, at.y])
	var file := FileAccess.open(RAW_DIR + "%s.json" % shot, FileAccess.WRITE)
	file.store_string(JSON.stringify(seen))


## 玩家帶上這個強化（跟打贏瘋牛之後選的一樣，Boons.apply）。拍完一定要 _drop_boon。
func _wear_boon(id: StringName) -> void:
	_radius_before = _c[0].stats.slash_radius
	_damage_before = _c[0].stats.slash_damage
	_c[0].slash.cooldown_left = 0.0
	Boons.apply(_c[0], id)


func _drop_boon() -> void:
	var effect := Boons.of(_c[0])
	if effect == null:
		return
	effect.free()
	var ring := _c[0].get_node_or_null(^"BoonRing")
	if ring != null:
		ring.free()
	var none: Array[SkillBook.Type] = []
	_c[0].inventory.keep_for_match(none)
	_c[0].stats.slash_radius = _radius_before
	_c[0].stats.slash_damage = _damage_before


## 地板、看台叫回來（怪事的圖）或收掉（牌面圖）。
func _backdrop(shown: bool) -> void:
	for node in _dressing:
		node.visible = shown


## 開始擺一件怪事：場上的角色全收起來，場地叫回來，用朝 degrees 度那一邊的牆當背景（0 度是 +X，逆時針）。
func _event_at(degrees: float) -> void:
	_stage([], {})
	_no_wall()
	_backdrop(true)
	_event_dir = Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(degrees))


func _event_done() -> void:
	for prop in _props:
		prop.free()
	_props.clear()
	_backdrop(false)


## 怪事的座標：離牆 depth 公尺、往鏡頭右邊 side 公尺、離地 height 公尺。
func _e(depth: float, side: float, height := 0.0) -> Vector3:
	var along := Vector3(_event_dir.z, 0.0, -_event_dir.x)
	return _event_dir * (ArenaBounds.radius - depth) + along * side + Vector3.UP * height


## 擺一個不會動的人：id 是主角（FoeLook.hero_id()）或哪一種對手（空的是一般新兵），照現在遊戲裡用的造型；
## color 是布料的顏色，clip、at 是哪個動作的第幾秒，where 站哪、toward 面向哪一點，size 放大幾倍。
func _actor(id: String, color: Color, clip: StringName, at: float, where: Vector3, toward: Vector3, size := 1.0) -> Node3D:
	var own := id == FoeLook.HERO or id == FoeLook.HERO_V2
	var kind := StringName("recruit" if id.is_empty() else id)
	var model := (FoeLook.model(id) if own else FoeLook.current_model(kind)).instantiate() as Node3D
	_gm.add_child(model)
	model.global_position = where
	model.rotation.y = atan2(toward.x - where.x, toward.z - where.z)
	model.scale = Vector3.ONE * size
	var material := GladiatorVisual.team_material(color) if own else FoeLook.current_material(kind, color)
	if id == FoeLook.HERO_V2:
		FoeLook.paint_new_body(material)
	for node in model.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_override = FoeLook.smooth(material) if FoeLook.is_smooth(node) else material
		(node as MeshInstance3D).layers = FighterLight.LAYER
	var player := model.get_node(GladiatorVisual.ANIMATION_PLAYER_PATH) as AnimationPlayer
	player.play(clip)
	player.seek(at, true)
	player.pause()
	model.add_child(DropShadow.create(0.55, 0.0))
	_props.append(model)
	return model


## 擺一樣觀眾丟的東西（雞腿、戰鼓），不會被撿走、不會動。
func _prop(id: StringName, where: Vector3, size: float) -> void:
	var drop := CrowdDrop.create(id, _gm)
	_gm.add_child(drop)
	drop.global_position = where
	drop.scale = Vector3.ONE * size
	drop.set_process(false)
	_props.append(drop)


## 不去背，直接拍一張（怪事的圖有背景）。sky 是看台後面露出來的天。
func _photo(shot: String, sky := Color("f2c98a")) -> void:
	var tree := get_tree()
	tree.paused = true
	RenderingServer.set_default_clear_color(sky)
	await tree.process_frame
	await DrawnFrame.wait(tree)
	var path := ProjectSettings.globalize_path(RAW_DIR + "%s.png" % shot)
	var error := get_viewport().get_texture().get_image().save_png(path)
	if error != OK:
		push_error("[cardart] 存不了 %s" % path)
	tree.paused = false


## 等大家都停下來、特效播完。
func _calm() -> void:
	await _until(func() -> bool: return _c.all(func(character: SlimeCharacter) -> bool: return not character.state in [SlimeCharacter.State.KNOCKBACK, SlimeCharacter.State.STUNNED]), 15.0)
	await get_tree().create_timer(2.0, false).timeout
