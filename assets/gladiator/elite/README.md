# 八個菁英

每人一個完整的 glb：骨架、網格、原本十一段動作（照各自的武器改過）、成名技、出場。節點路徑跟 `gladiator.glb` 一樣（`GladiatorRig/Skeleton3D`、`AnimationPlayer`），換掉模型就能用。腳本在 `tools/art/elite/`。

## 檔案

| 檔案 | 內容 |
|---|---|
| `bull` `net` `spin` `wall` `triple` `crack` `spear` `champion`（`.glb`） | 八個菁英 |
| `elite_base.png`、`elite_mask.png`、`elite_glow.png` | 共用貼圖 2048。遮罩 R＝隊伍色、G＝反光金屬、B＝網的洞；glow＝自發光 |
| `elite_team.gdshader` | 菁英材質，三張貼圖加 `team_color`，`glow_power` 調亮度 |
| `elite_net.gdshader` | 只給兩張獨立的網，格子會挖空 |
| `net_flying.glb` | 張開的網，直徑 2.7，原點在中心，平放 |
| `net_on_body.glb` | 罩在身上的網，原點在腳底，照 2.0 公尺的人做，跟著對方體型縮放 |
| `spear_flying.glb` | 飛行的長矛，尖端朝 +Z，原點在握把。空節點 `rope` 是矛尾的繩索接點 |
| `icons/<id>.png` | 512×512 透明頭像 |

身體也用這組貼圖，整隻一個材質就好。

## 尺寸（已經乘進骨架與動作，場景不要再縮放）

一般大劍客是 1.0 倍、身高 2.0。身高不含頭盔；肩寬含肩甲，A 字站姿量的。

| id | 倍率 | 身高 | 含頭飾 | 肩寬 | 三角形 | 骨頭 |
|---|---|---|---|---|---|---|
| `bull` | 1.22 | 2.40 | 2.74 | 1.65 | 5442 | 29 |
| `net` | 1.12 | 2.21 | 2.42 | 1.39 | 4954 | 29 |
| `spin` | 1.12 | 2.21 | 2.44 | 1.40 | 5317 | 35 |
| `wall` | 1.18 | 2.33 | 2.47 | 1.40 | 5461 | 29 |
| `triple` | 1.10 | 2.17 | 2.58 | 1.47 | 5123 | 29 |
| `crack` | 1.22 | 2.40 | 2.60 | 1.59 | 5476 | 29 |
| `spear` | 1.12 | 2.21 | 2.63 | 1.55 | 5090 | 29 |
| `champion` | 1.32 | 2.60 | 3.03 | 2.13 | 6069 | 29 |

骨頭長度比例不變，只有網格變粗。`spin` 多六根 `ribbon.1`～`ribbon.6`，掛在 `hips` 底下。
布娃娃裡寫死的半徑、劍尖 1.5、高度都是一般體型，要乘上面的倍率。

## 部件：都能單獨藏起來或噴飛

每個部件節點的 `extras` 中繼資料有 `bone`，寫著跟哪根骨頭走：`mesh.get_meta("extras")["bone"]`。

| id | 盔甲類，可噴飛（骨頭） | 武器（骨頭） |
|---|---|---|
| `bull` | `Helmet`（head）、`Pauldron_L/R`（pauldron.l/r）、`Mantle` 毛領（chest） | `Sword` 大斧（handslot.r） |
| `net` | `Helmet`、`Pauldron_L` 高肩甲、`NetHip` 腰間的網（hips） | `Sword` 三叉戟 |
| `spin` | `Helmet` 含羽盤、`Pauldron_L/R` | `Sword` 雙刃長柄。`Ribbons`（hips）不要噴 |
| `wall` | `Helmet`、`Pauldron_L/R`、`Chest`（chest） | `Sword` 短劍、`Shield`（handslot.l），兩件都能脫手 |
| `triple` | `Helmet`、`Pauldron_L/R`、`Greave_L/R`（lowerleg.l/r） | `Sword`、`Sword_L`（handslot.l） |
| `crack` | `Helmet`、`Pauldron_L/R`、`Chains`（chest） | `Sword` 石槌 |
| `spear` | `Helmet`、`Pauldron_L/R`、`Pelt`（chest）、`RopeCoil`（hips） | `Sword` 長矛 |
| `champion` | `Helmet`、`Pauldron_L/R`、`Chest`、`Cape`（chest） | `Sword` |

現在的 `_armor_bone()` 用外框猜骨頭，`Shield`、`Sword_L`、`Greave_*`、`NetHip`、`RopeCoil`、`Ribbons` 會猜錯，要改讀 `extras`。

武器掛點跟大劍客一樣：`handslot.r` 的 +Y 指向尖端。`handslot.l` 只有 `wall`（+Y 朝上、+Z 是盾面）和 `triple` 有持物。

## 動作（30 fps，原地）

共用的十一段，名稱、長度、打擊時間都跟 `gladiator.glb` 一樣，八個人都有。`net`、`spear`、`spin`、`wall`、`triple` 是專用版；`bull`、`crack`、`champion` 沿用雙手大劍的動作，握把往外推、待機與舉起的角度各自改過。
`spin` 的 `attack_1`、`attack_2` 是整個人轉一圈，轉在 `root` 骨頭上。

| 動作 | 秒 | 循環 | 時間點 |
|---|---|---|---|
| `bull_ready` | 0.8 | 是 | 刨地一下剛好一輪 |
| `bull_charge` | 0.467 | 是 | |
| `bull_crash` | 1.5 | 否 | 第 0 秒就是撞上那一刻，最後回 `idle` |
| `net_throw` | 0.6 | 否 | 0.5 秒出手：藏 `NetHip`，生出 `net_flying` |
| `net_pull` | 1.0 | 否 | 拉兩下，0.32、0.68 秒拉到底，結束時把 `NetHip` 打開 |
| `spin_ready` | 0.7 | 否 | |
| `spin_loop` | 0.5 | 是 | 一輪轉一圈，已經轉在 `root`，程式不要再轉模型 |
| `spin_dizzy` | 1.5 | 否 | 接在 `spin_loop` 任何一圈的結尾 |
| `wall_up` | 0.3 | 否 | |
| `wall_hold` | 1.0 | 是 | 一輪約走 1.2 公尺 |
| `wall_bash` | 0.5 | 否 | 0.25 秒撞到 |
| `triple_tired` | 1.2 | 否 | 前面三次用 `leap_*` |
| `crack_ready` | 0.8 | 否 | |
| `crack_slam` | 0.4 | 否 | 0.133 秒砸到地 |
| `crack_stuck` | 1.2 | 否 | 拔兩下，約 0.9 秒拔出來 |
| `spear_ready` | 0.6 | 否 | |
| `spear_throw` | 0.3 | 否 | 0.133 秒出手：藏 `Sword`，生出 `spear_flying` |
| `spear_pull` | 0.5 | 否 | 空手，0.225 秒拉到底 |
| `spear_empty` | 0.667 | 是 | 空手跑，`Sword` 要藏著 |
| `spear_empty_idle` | 2.0 | 是 | 空手站著，`Sword` 要藏著 |
| `champion_roar` | 1.0 | 否 | 0.38 秒張開雙臂 |
| `champion_wave` | 0.6 | 否 | 0.3 秒插進地裡，放震波 |
| `champion_rest` | 1.5 | 否 | 接在 `champion_wave` 後面，約 1.2 秒拔劍 |
| `intro_<id>` | 1.0 | 否 | 頭尾都是 `idle`，0.45～0.8 秒是定格姿勢 |

glb 不帶循環設定，要循環的由程式設 `loop_mode`。
`spin.glb.import` 的 `nodes/use_name_suffixes` 一定要關，不然 Godot 會把 `spin_loop` 的 `_loop` 吃掉。
獵人撿回長矛之前，跑用 `spear_empty`、站著用 `spear_empty_idle`。

## 重做

先照 `../README.md` 跑大劍客的 1～4 步產生中間檔，再：

```
cd tools/art/elite
blender --background --python 1_parts.py
python 2_paint.py
bash run_anims.sh
blender --background --python 4_shots.py -- icons   # 也可以給 lineup、game、seq <id>、base <id>
```

量握把、手腕、腳、穿模（逐格讀 glb，寫成一張表）：

```
blender --background --python 5_check.py -- <glb 資料夾> <輸出.csv> [id ...]
```

哪幾格本來就單手，看 `elite_grips.json`，由 `run_anims.sh` 自動更新。修前修後的表在 `.uiux/羅馬競技場-2026-12-24/菁英/量測_*.csv`。
修後雙手握的格子，左手離握柄最多 1.5 公分；腳最多陷地 0.2 公分。快動作的過場格還有武器擦過身體與肩甲，表裡查得到。

驗收：`godot --path . res://tools/art/elite/elite_test.tscn -- --out=<資料夾>`

## 授權

網格、貼圖、動作全是腳本自己產生的原創，沒有外部素材，也沒有用生成服務。骨頭命名參考 KayKit（CC0）。
