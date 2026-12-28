extends Hazard
## 懸賞：開場一個對手頭上戴金冠、腳下一圈金色。玩家打倒他多拿 helmets 個頭盔，懸賞就領走了。
## 別的對手打倒他，金冠換到那個人頭上；沒有人打倒他（死在圈外）就換到離他最近的對手。
## 電腦愛打戴金冠的人（SlimeCharacter.target_pull）。數字在 RunData.HAZARDS 的 bounty。金冠用程式拼（HazardMesh），金色不是紅色：不是要躲的東西。
## 金冠浮在頭頂正上方，名牌（WorldOverlay）讓到金冠上面、名字上方多一塊「懸賞」的牌子：是誰由這裡告訴 WorldOverlay.bounty。

const HazardMesh := preload("res://scripts/arena/hazards/hazard_mesh.gd")
const HeadTop := preload("res://scripts/ui/head_top.gd")

const GOLD := Color(1.0, 0.75, 0.2, 0.0)
const GOLD_DARK := Color(0.78, 0.5, 0.1, 0.0)
const GEM := Color(0.85, 0.12, 0.2, 0.0)
const CROWN_RADIUS := 0.34
## 金冠浮在頭頂（HeadTop 從模型量的，每個角色自己的高度）上面多高、放大幾倍、一秒轉幾圈、上下飄多少。高度加上放大後的金冠要比 WorldOverlay.BOUNTY_CROWN_ROOM 讓出來的矮。
## 放大幾倍是個子高的人戴的；矮的照 HeadTop.worn_size 縮小（瘦猴戴原本的大小，跳起來金冠會蓋住額頭到眼睛）。
## 頭上最高的東西不在正中間的（瘋牛的兩支角）在地上往下坐 HeadTop.dip，金冠才是戴在兩角之間的頭頂，不是浮在角尖那麼高。
const CROWN_LIFT := 0.12
const CROWN_SCALE := 1.35
const TURNS_PER_SECOND := 0.35
const BOB := 0.07
const RING_HEIGHT := 0.034
const RING_RATIO := 1.7

## 現在誰戴著；懸賞領走了、或沒有對手了就是 null。
var wearer: SlimeCharacter
## 玩家因為懸賞多拿了幾個頭盔（測試與量測用）。
var paid := 0

var _data: Dictionary = RunData.hazard(&"bounty")
var _crown: Node3D
var _ring: GroundRing
var _overlay: WorldOverlay
var _age := 0.0


func _ready() -> void:
	_build()


func setup(gm: GameManager) -> void:
	super(gm)
	_overlay = gm.hud.find_child("WorldOverlay", true, false) as WorldOverlay
	assert(_overlay != null, "懸賞：找不到頭上名牌那一層（WorldOverlay），沒辦法標出被懸賞的人")
	var foes := gm.characters.filter(func(who: SlimeCharacter) -> bool: return who != gm.player)
	if not foes.is_empty():
		give_to(foes[randi() % foes.size()])
	GameEvents.character_died.connect(_on_character_died)


## 金冠換給 who；null 就是沒有人戴了。
func give_to(who: SlimeCharacter) -> void:
	if is_instance_valid(wearer):
		wearer.target_pull = 0.0
	wearer = who
	if _overlay != null:
		_overlay.bounty = who
	if who != null:
		who.target_pull = _data["pull"]
		_ring.set_radius(who.solid_radius() * RING_RATIO)
	_follow()


func _on_character_died(victim: SlimeCharacter, killer: SlimeCharacter) -> void:
	if victim != wearer:
		return
	if killer == _gm.player:
		var bonus: int = _data["helmets"]
		paid += bonus
		if _gm.run_match != null:
			_gm.run_match.loot += bonus
			_gm.run_match.loot_gained.emit(bonus, victim)
		SpriteVfx.spawn(self, "star-burst-pickup", to_local(victim.global_position + Vector3.UP * 1.6), 3.0)
		Sfx.play(&"pickup", 0.0, 0.8)
		give_to(null)
		return
	var next := killer if killer != null and killer.is_alive() and killer != victim else null
	if next == null:
		for other in _gm.characters:
			if other != _gm.player and other.is_alive() and (next == null or victim.flat_distance_to(other.global_position) < victim.flat_distance_to(next.global_position)):
				next = other
	give_to(next)


func _process(delta: float) -> void:
	_age += delta
	_follow()


func _follow() -> void:
	var shown := is_instance_valid(wearer) and wearer.is_alive() and wearer.visible
	_crown.visible = shown
	_ring.visible = shown
	if not shown:
		return
	var feet := to_local(wearer.global_position)
	_ring.position = Vector3(feet.x, RING_HEIGHT, feet.z)
	var top := feet + Vector3.UP * (wearer.visual_height + HeadTop.height(wearer))
	# 跳起來的動作頭會後仰、抬得比站直高：離地之後金冠跟著真正的頭走，才不會擋在臉前面、被頭穿過去。
	# 在地上彎腰低頭（網手平常就駝著）也一樣，不然金冠會浮在頭上方。
	top = top.lerp(to_local(HeadTop.point(wearer)), maxf(HeadTop.air(wearer), HeadTop.stoop(wearer)))
	_crown.position = top + Vector3.UP * (CROWN_LIFT - HeadTop.dip(wearer) + BOB * sin(_age * 3.0))
	_crown.rotation.y = _age * TAU * TURNS_PER_SECOND
	_crown.scale = Vector3.ONE * CROWN_SCALE * HeadTop.worn_size(wearer)


func _build() -> void:
	var made := HazardMesh.new()
	made.trunk(Vector3.ZERO, Vector3.UP * 0.2, CROWN_RADIUS, CROWN_RADIUS, GOLD, GOLD_DARK, 10)
	for i in 5:
		var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 5.0) * (CROWN_RADIUS - 0.03)
		made.trunk(out + Vector3.UP * 0.18, out * 1.12 + Vector3.UP * 0.52, 0.13, 0.0, GOLD, GOLD_DARK, 4)
		made.trunk(out * 1.02 + Vector3.UP * 0.06, out * 1.14 + Vector3.UP * 0.06, 0.06, 0.03, GEM, GEM, 4)
	_crown = made.instance("Crown")
	_crown.hide()
	add_child(_crown)
	_ring = GroundRing.new()
	_ring.name = "Ring"
	_ring.set_ring_width(0.16)
	_ring.set_colors(FlatPalette.GOLD, Color(FlatPalette.GOLD, 0.22))
	_ring.hide()
	add_child(_ring)
