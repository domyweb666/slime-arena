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
## 時間到還有好幾個人活著，就比活著的人誰擊殺多，一樣多的人進突然死亡（看「突然死亡」那組）。
@export var lives := 5
## 第幾圈開始縮之後，死了就不再復活（不管還剩幾條命）。對照縮圈時刻表。
@export var no_respawn_from_round := 3
## AI 對手數量。
@export var ai_count := 3

@export_group("角色")
@export var max_hp := 100
## 地面移動速度（公尺／秒）。2026-12-19 多米：要能靠走位躲開別人的攻擊，6.0 提高到 7.5。
@export var move_speed := 7.5
## 加減速快慢，越大越跟手。跟著移動速度等比調（45 → 56），從站著到全速一樣是 0.13 秒。
## 2026-12-22 多米真機說移動不靈敏：56 → 100，從站著到全速 0.075 秒。
@export var move_accel := 100.0
## 急轉（要走的方向跟現在速度夾角超過 90 度）或放開搖桿煞車時，加減速乘這個倍數，閃人更跟手。
@export var move_turn_accel_scale := 2.0
## 身體半徑。
@export var body_radius := 0.6

@export_group("跳斬")
@export var slash_cooldown := 3.0
@export var slash_damage := 50
## 最遠能跳多遠。
@export var slash_max_range := 7.0
## 落地攻擊圈半徑（地上畫的圈就是這個大小）。2026-12-19 多米：場地縮小後太好命中，2.3 縮成 1.8。
@export var slash_radius := 1.8
## 判定比畫出來的圈多寬容多少（身體有擦到就算中）。
@export var slash_hit_leniency := 0.35
## 2026-12-19 多米：彈跳快一點（二段跳斬也是）。蓄勢、滯空、硬直整組快 25%（原本 0.16／0.34／0.026／0.24），
## 高度略降（原本 3.0／0.1），滯空變短後才不會太陡。二段跳斬的第二下走同一組數字，兩跳中間的停頓就是落地硬直。
## 蓄勢壓扁的時間。
@export var slash_windup_time := 0.136
## 滯空時間 = 基本值 + 距離 × 每公尺加多少。
@export var slash_air_time_base := 0.289
@export var slash_air_time_per_unit := 0.0221
## 跳躍高度 = 基本值 + 距離 × 每公尺加多少。
@export var slash_jump_height_base := 2.6
@export var slash_jump_height_per_unit := 0.09
## 爆發起跳占整段滯空的比例（越小起跳越猛）。
@export_range(0.1, 0.5) var slash_rise_ratio := 0.28
## 頂端停頓在整段滯空的哪裡結束；之後是砸下（越大停越久、砸得越急）。
@export_range(0.4, 0.9) var slash_hang_end_ratio := 0.76
## 落地後硬直多久才能再動。
@export var slash_recovery_time := 0.204
## 空中前空翻幾圈（0 = 不翻）。
@export var slash_flip_turns := 1.0

@export_group("實驗：連斬與存兩格")
## 2026-12-22 多米說「等冷卻沒事做、打中沒爽感」，做成開關並排玩；他玩過說有變好，連斬、存兩格、連鎖碰撞三個都改成預設開。
## 要玩舊規則（一格、3 秒冷卻、打中不還格、沒有連鎖碰撞）：命令列 -- --exp-off。
## 連斬或存兩格任何一個開著，二段跳斬、連鎖跳斬兩本書不出（效果重疊）。
## 連斬：跳斬打中人就還一格（只有一格時＝冷卻立刻歸零），打空才等完整冷卻。一次打中好幾個人也只還一格。
## 額外出手（技能書）、三連斬那幾下本來就不花格子，打中不還。
@export var exp_chain_on_hit := true
## 跳斬存幾格（1 = 原本的一格）。
@export_range(1, 2) var exp_slash_charges := 2
## 存兩格時，每一格回來要幾秒（一格一格回，不是兩格一起）。只有一格時照 slash_cooldown。
@export var exp_charge_time := 2.5
## 連鎖碰撞（2026-12-22 多米說戰鬥畫面拍成短影音沒人會興奮：要一下引發一串的畫面）：
## 被跳斬打飛的人，飛的路上撞到別人，會把對方也撞飛、扣一點血；被撞飛的人還能再撞下一個（一層比一層近，最多幾層）。
## 擊殺算最一開始出手的人。撞不到出手的人自己、復活無敵中的人、開著果凍護盾的人、正在被擊飛的人。
## 同一個開關也管撞牆：飛得夠快撞到圍牆會彈回場內（不扣血），彈回來一樣能撞人。
@export var exp_crash := true
## 被撞的人扣多少血、被撞飛幾公尺（還沒乘受傷倍率）；每多傳一層，距離乘這個比例；最多傳幾層。
@export var exp_crash_damage := 25
@export var exp_crash_knockback := 5.0
@export_range(0.1, 1.0) var exp_crash_chain_falloff := 0.75
@export var exp_crash_max_depth := 3
## 飛的速度要超過這個值（公尺／秒）才撞得動人、才會撞牆反彈（快落地時慢下來就只是擦過去）。
@export var exp_crash_min_speed := 6.0
## 撞到人之後、撞牆反彈之後，自己剩下的距離各留幾成。
@export_range(0.0, 1.0) var exp_crash_keep := 0.6
@export_range(0.0, 1.0) var exp_wall_bounce_keep := 0.75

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
## 受傷越重飛越遠：擊飛距離 ×（1 + 這個值 ×（1 − 被打之後剩下的血／血量上限））。
## 1.0 = 滿血 1 倍、半血 1.5 倍、沒血 2 倍；0 = 關掉。所有擊飛都套（跳斬、震地、護盾彈開、空中互撞）。
@export var knockback_hurt_bonus := 1.0
## 飛得比較遠時，擊飛時間跟著拉長多少：時間 × 倍率^這個值。
## 0 = 時間不變（全靠飛更快）；1 = 跟距離同比例拉長（速度不變，看起來慢）；0.5 = 一半一半。
@export_range(0.0, 1.0) var knockback_hurt_time_share := 0.5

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
## ── 戰鬥表現力（2026-12-17，只改畫面聲音）──
## 起跳：離地那一下往上彈的力道（拉長多猛）、腳下塵土多寬（公尺）、腳下一圈奶油白擴到多大（公尺）與多久、風切聲音量（dB，相對主體）。
## 2026-12-24：12 → 8。蓄勢不再壓扁，改從原形起跳；12 會拉到 1.8 倍，8 跟以前一樣最長 1.65 倍，也不會跳一格。
@export var takeoff_stretch_kick := 8.0
@export var takeoff_dust_width := 3.0
@export var takeoff_ring_radius := 1.5
@export var takeoff_ring_time := 0.22
@export var takeoff_whoosh_db := -5.0
## 拖尾（跳斬滯空、被擊飛）：光帶最寬多寬（公尺）、一個點留多久（秒）、最不透明多少；
## 殘影每隔幾秒留一個、留多久、最不透明多少。看不到的人（草叢裡）不畫。
@export var trail_slash_width := 1.1
@export var trail_slash_life := 0.26
@export var trail_knockback_width := 0.8
@export var trail_knockback_life := 0.28
@export_range(0.0, 1.0) var trail_alpha := 0.95
@export var trail_ghost_interval := 0.05
@export var trail_ghost_life := 0.18
@export_range(0.0, 1.0) var trail_ghost_alpha := 0.6
## 落地衝擊圈：落空是一圈細的奶油白（擴到攻擊半徑 × 倍數）；命中是粗的琥珀圈＋裡面一圈奶油白（擴得更大、更久），
## 再噴一把琥珀碎屑（幾顆）。
@export var land_miss_ring_scale := 1.0
@export var land_miss_ring_time := 0.26
@export var land_hit_ring_scale := 1.3
@export var land_hit_ring_time := 0.34
@export var land_hit_chips := 16
## 命中火花多寬（公尺，原本寫死 2.6／3.8）；被打的人身後墊一圈奶油白亮圈（半徑、秒數）。
@export var hit_spark_width := 3.0
@export var lethal_spark_width := 4.4
@export var hit_halo_radius := 1.3
@export var hit_halo_time := 0.1
## 擊殺：地上一圈紅（擴到攻擊半徑 × 倍數、多久）、爆開的放射線多寬（公尺）、碎屑幾顆；
## 玩家沒參與的擊殺全部縮成這個倍數，也不閃畫面。
@export var kill_ring_scale := 1.8
@export var kill_ring_time := 0.45
@export var kill_burst_width := 5.0
@export var kill_chips := 24
@export_range(0.0, 1.0) var bystander_kill_scale := 0.6
## 玩家參與的擊殺閃畫面：先反相（多少、幾秒），再蓋奶油白（多少、幾秒淡完）。真實秒數。
@export_range(0.0, 1.0) var kill_invert := 0.9
@export var kill_invert_time := 0.05
@export_range(0.0, 1.0) var kill_flash_alpha := 0.35
@export var kill_flash_time := 0.16
## 玩家參與的擊殺多疊一層更低的重擊聲（音高、音量 dB）。
@export var kill_sub_pitch := 0.55
@export var kill_sub_db := -3.0

@export_group("決勝一擊")
## 決定勝負的那一殺（拿到目標殺數、打到只剩一人、突然死亡裡先打死人）放特寫，放完才進結算。
## 順序：整個畫面停住 → 慢動作（鏡頭推近擊殺點、背景壓暗，攻擊者與被打的人留亮）→ 蓋出「決勝！」→ 結算。
## 時間到靠擊殺數判勝、最後一個人是被圈扣死的（沒有擊殺者），不放特寫。秒數都是真實時間。
## 停住多久、停住時時間剩幾成（太接近 0 畫面會整個卡死，留一點點動）。
@export var finale_freeze_time := 0.4
@export_range(0.0, 1.0) var finale_freeze_scale := 0.02
## 慢動作多久、時間剩幾成。
@export var finale_slowmo_time := 1.3
@export_range(0.05, 1.0) var finale_slowmo_scale := 0.2
## 慢動作一開始，鏡頭花幾秒推近到幾倍（畫面中心移到擊殺點）。
@export var finale_push_time := 0.5
@export var finale_zoom := 1.7
## 背景壓暗到多暗（0 = 不暗、1 = 全黑）；攻擊者與被打的人身邊留亮的半徑（公尺）。
@export_range(0.0, 1.0) var finale_dim := 0.6
@export var finale_spot_radius := 1.7
## 慢動作開始後幾秒蓋出「決勝！」；慢動作結束後再停幾秒才進結算。
@export var finale_title_delay := 0.45
@export var finale_hold_time := 0.5

@export_group("史萊姆變形")
## 彈簧硬度與阻尼：硬度越大回彈越快，阻尼越小晃越久。
@export var squash_stiffness := 260.0
@export var squash_damping := 9.0
## 空中拉到多長。
@export var air_stretch := 1.45
## 落地瞬間壓到多扁。
@export var land_squash := 0.42

@export_group("復活")
@export var respawn_delay := 2.0
## 復活後無敵幾秒。這段時間打不到他，他也不能出手。
@export var respawn_invuln_time := 1.5
## 隨機復活點盡量離其他活人這麼遠（找不到就取最遠的那個）。
@export var respawn_safe_distance := 4.0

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
## 2026-12-17 場地從 22 縮到 16 公尺（手機節奏要緊湊），三圈跟著等比例縮（原本 8.5／6／4）。
@export var zone_round_radius: Array[float] = [6.0, 4.3, 3.0]
## 圈外即死：站在圈外（包含被縮進來的圈邊掃到）立刻死一次、扣一條命。人在空中（跳斬、被擊飛）不判，落地還在圈外才死。
## 圈不認復活無敵。被人打飛後，擊飛中或落地後這麼多秒內死在圈外，算打飛他的人的擊殺；超過就不算任何人的。
## 掉進地洞（地板塌陷的坑）的擊殺也照這個時窗算。
@export var zone_kill_credit_window := 1.0

@export_group("草叢")
## 場上放不放草叢。預設不放（2026-12-22 多米：草拿掉）：整場沒有草（沒得躲、沒得埋伏、草叢起火燒不到東西）。
## 命令列 -- --grass 開回來、-- --no-grass 關掉；整組自動試玩會自己開（Autotest.prepare_config）。
@export var grass_enabled := false
## 草叢的半徑（公尺，圓形）。五叢的位置寫在 Arena 的 GRASS_SPOTS。
@export var grass_radius := 1.6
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

@export_group("必殺球")
## 必殺球在對戰開始後第幾秒出現，一個數字一顆、照時間先後排（空陣列＝整場不出）。
## 上一顆還沒被打破（或還在預告）就不出下一顆。
@export var finisher_orb_spawn_at: Array[float] = [40.0, 80.0]
## 出現前幾秒先在地上畫預告圈、HUD 跳「必殺球要出現了」。
@export var finisher_orb_warning_time := 3.0
## 要被跳斬打中幾下才破（任何人打都算，一起累積）。打破那一下的人拿到必殺。
@export var finisher_orb_hits := 3
## 跳斬落點離球的正下方多近算打中一下（公尺）。球腳下地上畫的圈就是這個大小。
@export var finisher_orb_hit_radius := 1.4
## 球浮在離地多高（公尺）：約跳斬的頂點（近距離跳 2.6 公尺，跳最遠 3.2 公尺）。
@export var finisher_orb_float_height := 3.0
## 平常在安全區裡慢慢飄的速度；被縮圈留在圈外（或太靠近圈邊）時往圈內飄的速度（公尺／秒）。
@export var finisher_orb_drift_speed := 0.8
@export var finisher_orb_return_speed := 2.5
## 被打中一下往外偏多遠（公尺，從落點往球的方向推）。
@export var finisher_orb_hit_push := 1.2
## 必殺「三連斬」：接下來幾次跳斬沒有冷卻、攻擊圈放大幾倍（跟「變大」相乘）、
## 幾秒內沒用完就消失（死掉也會失去）。
@export var finisher_strikes := 3
@export var finisher_radius_scale := 1.6
@export var finisher_duration := 10.0

@export_group("場地事件")
## 每場隨機來一次場地事件（地板塌陷／強風／草叢起火三選一，StageEvents），開始的時間在這個區間裡隨機（對戰開始後第幾秒）。
## 會盡量避開縮圈正在縮的那幾秒（預告到事件主段結束整段都不碰縮圈；排不開才不管）。
@export var stage_event_time_min := 70.0
@export var stage_event_time_max := 100.0
## 事件開始前幾秒 HUD 先跳預告（事件名稱＋一句說明）。
@export var stage_event_announce_time := 3.0
## 地板塌陷：幾個坑、每個坑最多幾格（1～這個數，相連）；所有坑加起來最多占安全區面積的幾成。
@export var pit_count := 3
@export var pit_max_cells := 2
@export_range(0.0, 0.5) var pit_max_zone_ratio := 0.2
## 地板先裂開閃警告幾秒、變成坑留幾秒（之後長回來）。
@export var pit_crack_time := 2.0
@export var pit_open_time := 10.0
## 強風：吹幾秒；站著、走路、暈眩時被吹的速度（公尺／秒，順風走變快、逆風走變慢）；被擊飛時被吹的速度（擊飛往風向偏）。
@export var wind_duration := 8.0
@export var wind_walk_speed := 1.8
@export var wind_knockback_speed := 4.0
## 草叢起火：燒幾叢（隨機 min～max 叢）、先冒煙警告幾秒、燒幾秒、燒完多久長回來。
@export var fire_patch_min := 1
@export var fire_patch_max := 2
@export var fire_smoke_time := 2.0
@export var fire_burn_time := 6.0
@export var fire_regrow_time := 15.0
## 站在燒著的草裡，每隔幾秒扣一次血、一次扣多少。
@export var fire_damage_interval := 1.0
@export var fire_damage := 8

@export_group("場地與鏡頭")
## 場地半邊長（場地是正方形，邊長 = 這個值 × 2）。2026-12-17 多米：手機上場地太大，22 公尺縮成 16 公尺。
@export var arena_half_size := 8.0
## 鏡頭看著的那一點，畫面高度涵蓋幾公尺。越小角色越大。
@export var camera_size := 15.0
## 鏡頭俯角（90 = 正上方）。
@export_range(30.0, 90.0) var camera_pitch_deg := 55.0
## 鏡頭垂直視角（度）。越小越接近平行投影，越大遠近感越強。
@export_range(20.0, 70.0) var camera_fov_deg := 30.0
## 鏡頭稍微跟著玩家（2026-12-24 多米：不要固定的）：玩家貼到牆邊時，畫面中心往那邊偏幾公尺。
## 左右一個數，往上、往下各一個；越大跟得越明顯，但對面角落的人越容易出畫面。0 = 那個方向不跟。
## 左右 3.5：16:9 的手機上，調到 3 以下人站在右下角會被道具鈕蓋住半個身體。
@export var camera_follow_side := 3.5
@export var camera_follow_up := 1.6
@export var camera_follow_down := 1.0
## 離場中央這麼近（公尺，左右、上下分開算）鏡頭不動，在中間小碎步時畫面才不會晃。
@export var camera_follow_dead_zone := 1.0
## 鏡頭跟上去的速度（每秒，越大越緊；7 大約 0.3 秒跟到九成）。
@export var camera_follow_speed := 7.0
## 鏡頭每秒最多移幾公尺。走路、跳斬都到不了這麼快；復活換到對面角落時才會碰到，畫面是滑過去不是甩過去。
@export var camera_follow_max_speed := 14.0

@export_group("突然死亡")
## 時間到，活著的人裡擊殺數最高的有好幾個人同分：這幾個人進突然死亡，其他活著的人出局。
## 順序：大字「突然死亡！」預告幾秒（這段大家停手）→ 留下的人血都變成 sudden_death_hp（被打一下就倒）→ 天上開始掉炸彈。
## 突然死亡裡先打死人的人獲勝（這一殺放決勝特寫）；被炸死不算任何人的擊殺，炸到只剩一個人就是他贏（不放特寫）。
## 這段期間不出技能書、問號箱（木箱打碎也不掉）；必殺球與場地事件照對戰時刻表，時間停在終點也不會再來。
@export var sudden_death_announce_time := 2.0
@export var sudden_death_hp := 1
## 炸彈：地上先畫紅色預告圈幾秒才炸；最後幾秒看得到炸彈從天上掉下來、從多高掉。
@export var bomb_warning_time := 1.2
@export var bomb_fall_time := 0.45
@export var bomb_drop_height := 9.0
## 爆炸半徑（公尺，預告圈就是這個大小）、扣多少血、把人炸飛幾公尺。人在空中（跳斬、被擊飛）炸不到。
@export var bomb_radius := 1.8
@export var bomb_damage := 100
@export var bomb_knockback_distance := 5.0
## 掉炸彈的間隔：一開始每隔幾秒一顆，花幾秒慢慢縮短到最短幾秒一顆。
@export var bomb_interval_start := 1.6
@export var bomb_interval_min := 0.5
@export var bomb_interval_ramp_time := 20.0
## 每顆炸彈有多少機率瞄著某個留下的人丟（落在他附近、最多偏幾公尺），其他就在安全區裡隨機丟。
@export_range(0.0, 1.0) var bomb_target_chance := 0.6
@export var bomb_target_spread := 1.5
## 爆炸時鏡頭震多大（0～1）。
@export_range(0.0, 1.0) var bomb_shake := 0.45

@export_group("頒獎")
## 賽後頒獎台下面發幾個趣味獎：從有明確得主的獎裡隨機挑（同分的獎不發）。
@export var award_count := 3
## 神射手：跳斬至少出手幾次才算。
@export var sharpshooter_min_attempts := 5


@export_group("操作手感")
## 跳斬預存：冷卻快好、剛落地還不能動、復活無敵快結束時放開跳斬，記住這一下，這麼多秒內一能跳就自動跳出去（只給本機玩家）。
@export var slash_input_buffer := 0.3
## 手機震動（毫秒、強度 0～1）：起跳、打中人、被打、擊殺（自己殺人或被殺）。電腦上不會震。
@export var haptics_enabled := true
@export var haptic_jump_ms := 18
@export var haptic_jump_amplitude := 0.35
@export var haptic_hit_ms := 35
@export var haptic_hit_amplitude := 0.7
@export var haptic_hurt_ms := 45
@export var haptic_hurt_amplitude := 0.8
@export var haptic_kill_ms := 80
@export var haptic_kill_amplitude := 1.0


## 這個角色吃到 jelly 顆時「多大隻」：0 = 原本大小，1 = 最大（jelly_full 顆以上）。
func jelly_bulk(jelly: int) -> float:
	return clampf(float(jelly) / float(jelly_full), 0.0, 1.0)


## 跳斬一格回來要幾秒：存兩格用實驗的秒數，只有一格就是原本的冷卻。
func slash_charge_time() -> float:
	return exp_charge_time if exp_slash_charges > 1 else slash_cooldown


## 連斬或存兩格有任何一個開著。
func slash_experiment_on() -> bool:
	return exp_chain_on_hit or exp_slash_charges > 1


## 這個模式會不會出技能書。
func books_enabled() -> bool:
	return pickup_mode != PickupMode.ITEMS_ONLY


## 這個模式會不會出問號箱（以及顯示道具鈕）。
func items_enabled() -> bool:
	return pickup_mode != PickupMode.BOOKS_ONLY


@export_group("搶果凍")
## 搶果凍玩法（遊戲預設，Cfg 開場時打開；命令列 --mode=classic 換回原本的 11 殺，所以這裡寫 false）：果凍就是分數，也是體型。
## 開著的時候：沒有命數、不縮圈、沒有必殺球、場地事件、突然死亡。技能書與問號箱都出。
@export var jelly_mode := false
## 一場幾秒。時間到還沒人撐完王冠，果凍最多的人贏。
@export var jelly_match_duration := 90.0
## 湊到幾顆戴王冠，戴著撐幾秒就贏（掉到這個數以下就中斷，下次重算）。
@export var jelly_crown_target := 30
@export var jelly_crown_hold := 8.0
## 開場地上幾顆；之後每隔幾秒自然長一顆，地上的總顆數到上限就先不長。
@export var jelly_start_count := 16
@export var jelly_spawn_interval := 1.5
@export var jelly_field_cap := 24
## 被跳斬打中噴掉身上幾成（傷害比較小的連鎖碰撞照傷害比例少噴），身上再少也至少噴幾顆。
@export var jelly_hit_share := 0.34
@export var jelly_hit_min := 2
## 被打死：身上全部噴出來，身上再少也至少噴幾顆。
@export var jelly_death_min := 4
## 打破木箱掉幾顆。
@export var jelly_crate_count := 4
## 一次最多噴幾塊（顆數多的話，一塊算好幾顆）、最遠灑幾公尺、噴出來飛幾秒（飛完才撿得到）。
@export var jelly_spill_pieces := 12
@export var jelly_spill_distance := 3.6
@export var jelly_spill_time := 0.45
## 走到離果凍（從身體邊緣算）幾公尺內就吃掉。
@export var jelly_eat_reach := 0.35
## 幾顆算最大隻，與最大隻時身體、跳斬攻擊圈是平常的幾倍、走路剩幾成速度。
@export var jelly_full := 40
@export var jelly_body_scale := 1.5
@export var jelly_slash_scale := 1.4
@export var jelly_speed_scale := 0.85
## 技能書：開場幾秒出第一本、之後每隔幾秒一本、場上最多同時幾本（0 = 整場不出）。
## 一場只有 90 秒，所以比原本玩法（8 秒、12 秒）出得快。撿到一直有效，死掉清空。
@export var jelly_book_first_delay := 3.0
@export var jelly_book_interval := 4.5
@export var jelly_book_max := 4

@export_group("擊殺播報")
## 連殺：同一隻角色在上一殺之後這麼多秒內再殺一隻就往上數（擊殺→雙殺→…→五殺），超過就從「擊殺」重算。
## （跟上面擊殺音效升半音的 kill_streak_window 是兩件事，各算各的。）
@export var streak_sound_window := 5.0
## 連殺音效的音量（dB）。
@export var streak_sound_volume_db := 0.0
## 電腦的擊殺再加這麼多 dB（負的＝小聲一點），四隻亂戰時才不會太吵。
@export var streak_sound_ai_db := -6.0
