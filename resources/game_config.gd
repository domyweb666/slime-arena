class_name GameConfig
extends Resource
## 全遊戲的可調數值都在這裡。
## 要調手感：在 Godot 編輯器點開 resources/game_config.tres，右邊 Inspector 直接改數字。
## 程式其他地方一律從 Cfg.data 讀，不准另外寫死。

## 場上出什麼可以撿的：只有技能書／技能書和道具都有／只有道具。
enum PickupMode { BOOKS_ONLY, BOTH, ITEMS_ONLY }

@export_group("對戰")
## 一場的秒數。
@export var match_duration := 180.0
## 兩種贏法：先拿到幾殺的人直接獲勝；都沒人拿到，就靠縮圈與命數，活到最後的人獲勝。
@export var kill_target := 11
## 每人幾條命：死滿就出局，不再復活。
## 時間到還有好幾個人活著，就比活著的人誰擊殺多，一樣多進加時。
@export var lives := 5
## 第幾圈開始縮之後，死了就不再復活（不管還剩幾條命）。對照縮圈時刻表。
@export var no_respawn_from_round := 3
## AI 對手數量。
@export var ai_count := 3

@export_group("角色")
@export var max_hp := 100
## 地面移動速度（公尺／秒）。
@export var move_speed := 6.0
## 加減速快慢，越大越跟手。
@export var move_accel := 45.0
## 身體半徑。
@export var body_radius := 0.6

@export_group("跳斬")
@export var slash_cooldown := 3.0
@export var slash_damage := 50
## 最遠能跳多遠。
@export var slash_max_range := 7.0
## 落地攻擊圈半徑（地上畫的圈就是這個大小）。
@export var slash_radius := 2.3
## 判定比畫出來的圈多寬容多少（身體有擦到就算中）。
@export var slash_hit_leniency := 0.35
## 蓄勢壓扁的時間。
@export var slash_windup_time := 0.16
## 滯空時間 = 基本值 + 距離 × 每公尺加多少。
@export var slash_air_time_base := 0.34
@export var slash_air_time_per_unit := 0.026
## 跳躍高度 = 基本值 + 距離 × 每公尺加多少。
@export var slash_jump_height_base := 3.0
@export var slash_jump_height_per_unit := 0.1
## 爆發起跳占整段滯空的比例（越小起跳越猛）。
@export_range(0.1, 0.5) var slash_rise_ratio := 0.28
## 頂端停頓在整段滯空的哪裡結束；之後是砸下（越大停越久、砸得越急）。
@export_range(0.4, 0.9) var slash_hang_end_ratio := 0.76
## 落地後硬直多久才能再動。
@export var slash_recovery_time := 0.24
## 空中前空翻幾圈（0 = 不翻）。
@export var slash_flip_turns := 1.0

@export_group("擊飛與眩暈")
@export var knockback_distance := 7.0
@export var knockback_time := 0.5
## 被擊飛時彈起多高。
@export var knockback_height := 1.7
## 被擊飛時翻幾圈（用整數，落地才會是正的）。
@export var knockback_spin_turns := 1.0
## 擊飛落地後還暈多久。
@export var hit_stun_time := 0.18
## 擊飛方向偏向場地邊緣的程度：0 = 從落點往外（舊做法），1 = 一律從場地中心往外、直直彈向邊緣。
@export_range(0.0, 1.0) var knockback_edge_bias := 0.0

@export_group("空中互撞")
## 兩隻都還在上升或頂端停頓（還沒往下砸）、身體碰到、高度差小於這個值，就算空中互撞。
## 一樣大：兩隻都不扣血、彈回各自的起跳點。一大一小（吃了「變大」）：大的照飛照砸，小的被彈飛。
@export var air_clash_height_gap := 1.2
## 小的被大的撞飛幾公尺（不扣血）。
@export var air_clash_fling_distance := 7.0

@export_group("打擊感")
## 一般命中的停頓秒數（只凍住攻擊者與被打的人）。
@export var hitstop_hit := 0.1
## 擊殺時的停頓秒數。
@export var hitstop_kill := 0.2
## 擊殺後慢動作的速度（1 = 不慢）與持續秒數。只有玩家有參與的擊殺才會觸發。
@export_range(0.05, 1.0) var kill_slowmo_scale := 0.3
@export var kill_slowmo_time := 0.3
## 鏡頭震動量（0～1）：落空、命中、擊殺。
@export_range(0.0, 1.0) var shake_land := 0.35
@export_range(0.0, 1.0) var shake_hit := 0.7
@export_range(0.0, 1.0) var shake_kill := 1.0
## 震到最大時鏡頭偏移多少公尺（畫面高度約 15 公尺）。
@export var shake_max_offset := 1.2
## 震到最大時鏡頭左右歪幾度。
@export var shake_max_roll_deg := 2.0
## 震動多快停下來。
@export var shake_decay := 2.4
## 玩家參與的擊殺：鏡頭拉近幾倍、多久退回（先快後慢）；畫面中心往擊殺點偏幾成，最多偏幾公尺。
@export var kill_zoom := 1.15
@export var kill_zoom_time := 0.35
@export_range(0.0, 1.0) var kill_zoom_shift := 0.3
@export var kill_zoom_shift_max := 2.0
## 別人打別人（玩家沒參與）時，震動縮小到幾成。
@export_range(0.0, 1.0) var bystander_shake_scale := 0.4
## 被打時閃白多久。
@export var hit_flash_time := 0.16
## 命中火花：主火花往擊飛方向偏幾公尺，後面再補一團小的（離主火花多遠、多大）；
## 擊殺時另外在反方向補一團大的（偏多遠、多大）。
@export var hit_spark_shift := 0.3
@export var hit_spark_trail_gap := 0.75
@export var hit_spark_trail_scale := 0.6
@export var kill_spark_back_shift := 0.5
@export var kill_spark_back_scale := 1.2
## 命中聲：主體音高、底下疊一層低沉撞擊聲的音高與音量（dB，相對主體）。擊殺另一組。
@export var hit_pitch := 0.95
@export var hit_bass_pitch := 0.7
@export var hit_bass_db := -5.0
@export var kill_pitch := 0.88
@export var kill_bass_pitch := 0.6
@export var kill_bass_db := 0.0
## 玩家連續擊殺：每多一隻，擊殺音效升一個半音，最多升幾個半音；多久沒再擊殺就歸零（真實秒數）。
@export var kill_streak_max_semitones := 7
@export var kill_streak_window := 2.5
## 擊飛煙尾：被擊飛的水平速度超過這個值（公尺/秒）就冒煙，每隔幾秒一團、一團多寬。
@export var knockback_trail_min_speed := 7.0
@export var knockback_trail_interval := 0.05
@export var knockback_trail_width := 1.3
## 被打方向果凍晃：被打那一下往擊飛方向歪（角速度，弧度/秒），擊殺乘上倍數；
## 彈簧硬度與阻尼決定晃幾下停，最多歪幾弧度。停頓結束才開始晃，所以會晚一拍。
@export var hit_wobble_speed := 6.0
@export var hit_wobble_lethal_scale := 1.6
@export var hit_wobble_stiffness := 180.0
@export var hit_wobble_damping := 10.0
@export var hit_wobble_max := 0.6
## 殘血變紅：血量低於這個比例開始變紅；剛開始紅到幾成、快死時紅到幾成；紅色跟著呼吸的速度（每秒幾下）。
@export_range(0.0, 1.0) var hurt_tint_from_ratio := 0.6
@export_range(0.0, 1.0) var hurt_tint_min := 0.35
@export_range(0.0, 1.0) var hurt_tint_max := 0.7
@export var hurt_tint_pulse_speed := 1.6
## 震波擴散的時間。
@export var shockwave_time := 0.42
## 敵人起跳後，是否在地上顯示他的落點圈（讓玩家能躲）。
@export var show_enemy_landing_marker := true

@export_group("史萊姆變形")
## 彈簧硬度與阻尼：硬度越大回彈越快，阻尼越小晃越久。
@export var squash_stiffness := 260.0
@export var squash_damping := 9.0
## 蓄勢時壓到多扁（1 = 原形）。
@export var windup_squash := 0.55
## 空中拉到多長。
@export var air_stretch := 1.32
## 落地瞬間壓到多扁。
@export var land_squash := 0.42

@export_group("復活")
@export var respawn_delay := 2.0
## 復活後無敵幾秒。這段時間打不到他，他也不能出手。
@export var respawn_invuln_time := 1.5
## 隨機復活點盡量離其他活人這麼遠（找不到就取最遠的那個）。
@export var respawn_safe_distance := 5.0

@export_group("技能書")
## 開場多久出第一本，之後每隔多久出一本。
@export var book_first_spawn_delay := 8.0
@export var book_spawn_interval := 12.0
## 場上最多同時幾本。
@export var book_max_on_field := 3
## 走到多近算撿到。
@export var book_pickup_radius := 1.0
## 瞬發跳斬：蓄勢、滯空、高度都換成這組（幾乎立刻到）。
@export var instant_windup_time := 0.03
@export var instant_air_time_base := 0.1
@export var instant_air_time_per_unit := 0.012
@export var instant_jump_height := 0.6
## 震盪跳斬：被打的人擊飛落地後暈幾秒。
@export var shock_stun_time := 1.2
## 致命跳斬：打中一次之後這本書就用掉（關掉則拿著到死都一擊必殺）。
@export var lethal_book_single_use := true

@export_group("道具")
## 場上出什麼：BOOKS_ONLY 只有技能書（不出問號箱、沒有道具鈕）；BOTH 兩種各照各的計時出；
## ITEMS_ONLY 只有問號箱（不出技能書）。命令列可以覆寫：-- --pickup-mode=books|both|items
@export var pickup_mode := PickupMode.BOTH
## 開場多久出第一個問號箱，之後每隔多久出一個。
@export var item_first_spawn_delay := 6.0
@export var item_spawn_interval := 8.0
## 場上最多同時幾個問號箱。
@export var item_max_on_field := 3
## 走到多近算撿到。
@export var item_pickup_radius := 1.0
## 抽道具的權重，依擊殺排名分三檔。陣列順序固定是：果凍護盾、彈簧、黏液地雷、震地、變大。
## 領先＝擊殺數最高的人；落後＝擊殺數最低的人；其他人（含大家同分時）算中段。
@export var item_weights_leading: Array[int] = [15, 10, 25, 45, 5]
@export var item_weights_middle: Array[int] = [20, 20, 20, 20, 20]
@export var item_weights_trailing: Array[int] = [5, 30, 10, 20, 35]
## 果凍護盾：最多撐幾秒；擋下跳斬後，攻擊者被彈開幾公尺。
@export var shield_duration := 6.0
@export var shield_bounce_distance := 3.0
## 黏液地雷：放在地上能留幾秒、踩到的判定半徑、黏住（定身）幾秒。
@export var mine_lifetime := 12.0
@export var mine_trigger_radius := 1.0
@export var mine_root_time := 1.5
## 震地：以自己為中心多大範圍、把人往外推幾公尺。不扣血。
@export var quake_radius := 4.5
@export var quake_push_distance := 5.0
## 變大：持續幾秒、身體放大幾倍、跳斬攻擊圈放大幾倍。
@export var grow_duration := 6.0
@export var grow_body_scale := 1.5
@export var grow_slash_radius_scale := 1.4

@export_group("縮圈")
## 縮圈時刻表，一圈一欄、照順序（像 Apex）。時間都是「對戰開始後第幾秒」。
## 預告：地上畫出下一圈的白線（第一次預告之前全場安全、不畫圈）。
## 開始縮～縮完：圈從現在的位置與大小，一路移動並縮成下一圈。
## 下一圈的圓心每場隨機：整圈落在現在這圈裡，也整圈落在場地地板上。
@export var zone_round_announce_at: Array[float] = [30.0, 75.0, 120.0]
@export var zone_round_shrink_at: Array[float] = [45.0, 90.0, 130.0]
@export var zone_round_shrink_end_at: Array[float] = [60.0, 105.0, 145.0]
## 每一圈縮完的半徑（公尺）。
@export var zone_round_radius: Array[float] = [8.5, 6.0, 4.0]
## 每一圈開始縮之後，圈外一次扣多少（越後期越痛）。第一圈開始縮之前照第一圈算。
@export var zone_round_damage: Array[int] = [10, 20, 30]
## 在圈外每隔幾秒扣一次血。
@export var zone_damage_interval := 1.0

@export_group("草叢")
## 草叢的半徑（公尺，圓形）。五叢的位置寫在 Arena 的 GRASS_SPOTS。
@export var grass_radius := 1.9
## 被跳斬壓平後多久長回來。
@export var grass_regrow_time := 6.0
## 在草裡出手或被打之後，現形多久。
@export var grass_reveal_time := 1.5
## 躲在草裡、本機玩家看得到的人（自己、同一叢的人）身體變半透明：中間剩幾成不透明。
@export var grass_ghost_opacity := 0.4
## 進出草叢時變透明／變回實心花幾秒。
@export var grass_ghost_fade_time := 0.15

@export_group("木箱")
## 木箱被跳斬打碎後多久長回來（原地有人或東西就等空出來再長）。擺在哪裡寫在 Arena 的 CRATE_CELLS。
@export var crate_respawn_time := 20.0

@export_group("場地與鏡頭")
## 場地半邊長（場地是正方形，邊長 = 這個值 × 2）。
@export var arena_half_size := 11.0
## 鏡頭看著的那一點，畫面高度涵蓋幾公尺。越小角色越大。
@export var camera_size := 15.0
## 鏡頭俯角（90 = 正上方）。
@export_range(30.0, 90.0) var camera_pitch_deg := 55.0
## 鏡頭垂直視角（度）。越小越接近平行投影，越大遠近感越強。
@export_range(20.0, 70.0) var camera_fov_deg := 30.0
@export var camera_follow_speed := 6.0
## 鏡頭最多可以看到場外幾公尺。
@export var camera_margin := 1.5

@export_group("AI")
## AI 瞄準多久才出手（秒，隨機落在這個區間）。
@export var ai_aim_time_min := 0.25
@export var ai_aim_time_max := 0.65
## AI 落點的隨機偏差（公尺）。越大越不準。
@export var ai_aim_error := 1.4
## AI 預判對手走位的程度（0 = 只瞄現在位置，1 = 完全預判）。
@export_range(0.0, 1.0) var ai_lead_factor := 0.55
## AI 進到「最遠射程 × 這個比例」以內才出手。
@export_range(0.3, 1.0) var ai_attack_range_ratio := 0.85
## AI 看到落點圈後會閃的機率，以及反應時間。
@export_range(0.0, 1.0) var ai_dodge_chance := 0.45
@export var ai_dodge_reaction := 0.18
## AI 多久重新挑一次目標。
@export var ai_retarget_interval := 1.2


## 這個模式會不會出技能書。
func books_enabled() -> bool:
	return pickup_mode != PickupMode.ITEMS_ONLY


## 這個模式會不會出問號箱（以及顯示道具鈕）。
func items_enabled() -> bool:
	return pickup_mode != PickupMode.BOOKS_ONLY
