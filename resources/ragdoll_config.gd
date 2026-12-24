class_name RagdollConfig
extends Resource
## 布娃娃的可調數值都在這裡：在 Godot 編輯器點開 resources/ragdoll_config.tres 直接改。
## 只影響外觀，位置、擊飛距離與時間、傷害都不看這裡。

@export_group("開關")
## 整套布娃娃。關掉就回到原本的 hit／death 動作。
@export var enabled := true
## 同時最多幾具在算物理。名額滿了，順位低的改用原本的動作（決勝 > 被打倒 > 掉洞 > 擊飛，同順位玩家自己優先）。
@export_range(0, 10) var max_active := 4

@export_group("第一級：輕輕一推")
## 普攻前兩下：上半身往受力方向最多歪幾度、幾秒彈回來。
@export var flinch_degrees := 40.0
@export var flinch_time := 0.28
## 普攻第三下（小擊退）的踉蹌。
@export var stagger_degrees := 44.0
@export var stagger_time := 0.32
## 頭與手臂比胸口多甩幾倍。
@export var whip_scale := 1.7

@export_group("第二級：打飛")
## 擊飛彈起的高度到這個數字（公尺）才全身癱軟，更矮的只踉蹌。
@export var limp_min_height := 0.6
## 手腳有幾成直接跟著身體走，剩下的才被慣性甩（越小甩得越兇）。
@export_range(0.0, 1.0) var fly_carry := 0.85
## 一開始往後翻的轉速（弧度／秒）。
@export var fly_spin := 5.0
## 上半身最多往飛的方向倒幾度（太大會頭下腳上，落地來不及站好）。
@export var fly_lean_degrees := 62.0
@export var fly_gravity := 16.0
## 落地時腰離地剩站著的幾成（人是垮著落地的）。
@export_range(0.2, 1.0) var fly_landing_hip := 0.5
## 落地後幾秒內混回站姿。操控不等它。
@export var recover_time := 0.25

@export_group("第三級：打倒")
## 原本會被打飛幾公尺，乘這個數字就是飛出去的速度（公尺／秒），再夾在最小與最大之間。
@export var death_speed_per_meter := 1.05
@export var death_min_speed := 3.2
@export var death_max_speed := 8.0
## 往上彈的速度：基本值，加上水平速度的幾成。
@export var death_lift := 1.6
@export var death_lift_share := 0.3
## 往後翻的轉速（弧度／秒）：每 1 公尺／秒的水平速度給多少。
@export var death_spin_per_speed := 1.0
@export var gravity := 22.0
## 在沙地上滑的阻力（越大停得越快）。
@export var ground_friction := 7.0
## 倒地幾秒之後開始收力，慢慢停下來。
@export var settle_after := 0.55
## 最多算幾秒物理，超過就定住。
@export var max_simulate_time := 1.3
## 落地之後往攤平的姿勢拉多用力（越大攤得越快，0 = 不拉）、從碰到地開始幾秒內慢慢用到全力。
@export var lay_rate := 13.0
@export var lay_ramp := 0.3
## 屍體一直躺到復活那一刻，留在原地幾秒內淡掉（人已經在出生點站起來了）。
@export var corpse_fade_time := 0.3
## 大劍脫手。
@export var drop_sword := true

@export_group("掉進地洞")
## 踩空後手腳亂揮、翻著跌進去。關掉就是原本那樣縮小沉下去。掉多久不看這裡。
@export var pit_enabled := true
## 翻的轉速（弧度／秒）、手腳亂揮多用力（公尺／秒平方）、腰最後掉到地面下多深（公尺）。
@export var pit_spin := 6.0
@export var pit_flail := 150.0
@export var pit_depth := 1.9

@export_group("決勝最後一擊")
## 輸的人一定用完整布娃娃（不佔名額、不受上限限制），特寫的鏡頭跟著他落地。關掉就跟一般打倒一樣。
@export var finale_enabled := true
## 至少照打飛幾公尺的力道飛出去。
@export var finale_distance := 6.0
## 他的身體在特寫裡動得比慢動作快幾倍，特寫結束前才來得及落地。特寫多長不看這裡。
@export var finale_speed := 1.7

@export_group("盔甲被打飛")
## 被打倒時頭盔、肩甲（護甲）脫離飛出去。
@export var armor_enabled := true
## 全場同時最多幾件在外面，超過的留在身上（決勝不受限制）。
@export_range(0, 40) var armor_max := 12
## 水平速度是身體飛出去的幾倍、往上噴多快（公尺／秒）、轉多快（弧度／秒）。
@export var armor_speed_scale := 0.85
@export var armor_lift := 5.0
@export var armor_spin := 13.0
## 落地彈起剩幾成速度、在地上滑的阻力。
@export_range(0.0, 0.9) var armor_bounce := 0.45
@export var armor_friction := 2.6
