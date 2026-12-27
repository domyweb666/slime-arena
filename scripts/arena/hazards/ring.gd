extends Hazard
## 小擂台：開場毒圈就縮好了（直徑是場地的 zone_scale 倍、圓心在場地中心），之後不再縮。站在圈外照平常一直扣血。
## 牆很遠，撞牆的牌用不太到。出生點在圈外的人開場先站進圈裡。數字在 RunData.HAZARDS 的 ring；圈怎麼固定在 SafeZone.hold_at。

## 開場離圈邊至少多遠。
const START_MARGIN := 1.2


func setup(gm: GameManager) -> void:
	super(gm)
	var zone := gm.safe_zone
	zone.hold_at(RunData.hazard(&"ring")["zone_scale"])
	for character in gm.characters:
		character.global_position = ArenaBounds.oval_clamp(zone.center, zone.radius, character.global_position, START_MARGIN)
	gm.camera_rig.snap_to_target()
