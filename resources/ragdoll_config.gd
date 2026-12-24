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
@export var flinch_degrees := 20.0
@export var flinch_time := 0.2
## 普攻第三下（小擊退）的踉蹌。
@export var stagger_degrees := 34.0
@export var stagger_time := 0.32
## 頭與手臂比胸口多甩幾倍。
@export var whip_scale := 1.5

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
@export var max_simulate_time := 1.1
## 停下來之後躺幾秒才淡掉。最晚會在復活之前淡完。
@export var hold_time := 1.0
## 大劍脫手。
@export var drop_sword := true
