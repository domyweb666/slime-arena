# 大劍客模型

程式接這份就好，檔名、動作名、骨頭名定了不會再改。原始腳本在 `tools/art/gladiator/`。

## 檔案

| 檔案 | 內容 |
|---|---|
| `gladiator.glb` | 骨架、五個網格、十一段動作 |
| `gladiator_base.png` | 1024 貼圖，隊伍色的地方是灰階 |
| `gladiator_mask.png` | 1024 遮罩，R＝隊伍色，G＝會反光的金屬 |
| `gladiator_team.gdshader` | 隊伍色材質，換 `team_color` 就換隊 |
| `gear/*.glb` | 六件裝備和新手小肩甲，見「裝備」 |
| `gear/gear_base.png`、`gear/gear_mask.png` | 裝備共用的貼圖和隊伍色遮罩 |
| `gear/icons/*.png` | 六張 512×512 透明圖示，隊伍色用玩家的綠色 |
| `story/story_start.png`、`story_promote.png`、`story_free.png` | 開場、升級、破關，2532×1170，左邊留給文字 |

glb 不內嵌貼圖，直接指向旁邊的 png，搬檔案要一起搬。

## 裝備

| 部位 | 檔案 | 樣子 | 三角形 |
|---|---|---|---|
| 大劍 | `sword_heavy` | 寬鐵板、斜切鈍頭、刃有缺口，中間釘鉚釘 | 257 |
| 大劍 | `sword_swift` | 窄、往後彎、刃亮，刃背有倒鉤 | 218 |
| 頭盔 | `helmet_wall` | 整張鐵臉、寬帽簷、粗脊、兩支小角 | 304 |
| 頭盔 | `helmet_wing` | 亮銅開面、兩側大翅膀，翅尖是隊伍色 | 364 |
| 護甲 | `armor_plate` | 整圈胸甲、加厚肩甲、護頸、金色鈍錐 | 660 |
| 護甲 | `armor_light` | 左肩大肩甲、一圈毛、短披風、斜皮帶 | 379 |
| 新手 | `pauldron_rookie` | 左肩一小片皮甲 | 52 |

本體 `Body` 4303。新手全身 4657，原本那套 5465，最重的組合 5584，都在 8000 以內。

怎麼換，完整寫法看 `tools/art/gladiator/gear_test.gd` 的 `make()`：

- 大劍：藏 `Sword`，在骨架底下加 `BoneAttachment3D` 掛 `handslot.r`，把 glb 放進去，不用轉也不用移
- 頭盔：藏 `Helmet`，同樣做法掛 `head`
- 護甲：藏 `Pauldron_L`、`Pauldron_R`，把 glb 裡跟檔名同名的 `MeshInstance3D` 搬到身體的 `Skeleton3D` 底下，`skeleton` 指過去，骨頭照名字對
- 材質用同一支 `gladiator_team.gdshader`，貼圖換成 `gear_base.png` 和 `gear_mask.png`

新手外觀：藏 `Helmet`、`Pauldron_L`、`Pauldron_R`，照護甲的做法穿上 `pauldron_rookie`，大劍用原本的 `Sword`。
`sword_swift` 的刃在 +X 那側，三段普攻和跳劈都是那一側先到。

## 尺寸與方向

- 單位公尺，腳底在 y = 0。光頭高 2.0，含頭盔羽冠約 2.17，肩甲全寬約 1.25（A 字站姿）
- Godot 裡模型正面朝 **+Z**。遊戲如果用 -Z 當前方，外面包一層 Node3D 轉 180 度
- 大劍從柄頭到劍尖 1.93，右手握把中心到劍尖 1.50，刃最寬 0.34
- 全身 5465 個三角形，29 根骨頭，貼圖 1024

## 網格（同一張貼圖，共用骨架）

| 節點 | 可拆 | 說明 |
|---|---|---|
| `Body` | 否 | 身體、圍巾、皮帶、皮條裙、護腕、綁腿、涼鞋 |
| `Helmet` | 可 | 頭盔加羽冠。藏起來底下有頭髮和臉 |
| `Pauldron_L`、`Pauldron_R` | 可 | 肩甲。藏起來底下有肩膀 |
| `Sword` | 可 | 大劍，綁在 `handslot.r` |

要拆就把節點 `visible = false`。換別的武器，掛 `BoneAttachment3D` 到 `handslot.r`。

## 武器掛點

`handslot.r`：原點在右手握把中心，骨頭的 **+Y 指向劍尖**，X 是刃寬，Z 是劍身厚度。
`handslot.l` 同樣規格，給左手拿盾或短刀用。左手平常握在右手後面 0.25 公尺的劍柄上。

## 骨頭

沿用 KayKit 的命名，另外加了 `shoulder`、`pauldron`、`cloth_f`、`cloth_b`。Godot 匯入後點會變底線（`hand.r` 變 `hand_r`）。

```
root
└ hips
  ├ spine ─ chest
  │   ├ head
  │   └ shoulder.l/r
  │       ├ pauldron.l/r
  │       └ upperarm.l/r ─ lowerarm.l/r ─ wrist.l/r ─ hand.l/r ─ handslot.l/r
  ├ upperleg.l/r ─ lowerleg.l/r ─ foot.l/r ─ toes.l/r
  ├ cloth_f
  └ cloth_b
```

## 動作（30 fps，全部原地，位移由程式做）

| 名稱 | 長度（秒） | 循環 | 備註 |
|---|---|---|---|
| `idle` | 2.0 | 是 | |
| `run` | 0.667 | 是 | 對應每秒約 5.5 公尺，快慢用播放速度調 |
| `attack_1` | 0.5 | 否 | 右往左橫掃，0.2 秒打到 |
| `attack_2` | 0.5 | 否 | 左往右反掃，0.2 秒打到 |
| `attack_3` | 0.667 | 否 | 斜劈到底，0.267 秒打到 |
| `leap_start` | 0.2 | 否 | 蹲下、舉劍過頭，最後一格離地 |
| `leap_air` | 0.4 | 是 | 空中舉劍。高度由程式給 |
| `leap_slam` | 0.6 | 否 | 0.1 秒砸到地，之後收回 `idle` |
| `hit` | 0.333 | 否 | 往後一仰 |
| `death` | 1.2 | 否 | 往後倒地，停在最後一格 |
| `victory` | 2.0 | 是 | 單手舉劍 |

三段普攻的頭尾都接 `idle`，要連揮就在 0.35 秒左右切下一段，混合時間 0.08 秒。

## 隊伍色

把 `gladiator_team.gdshader` 做成材質，貼上兩張圖，設 `team_color`，蓋到五個網格上。
羽冠、圍巾、前後布片、肩甲最上面那片會變色。
材質的光在 `shaders/style2/hero_light.gdshaderinc` 裡算，不吃場景的燈。菁英的 `elite_team.gdshader` 用同一份。

## 授權

- 網格、貼圖、動作都是腳本自己產生的，沒有用別人的模型
- 骨頭命名與階層參考 KayKit Character Animations 1.1（Kay Lousberg，CC0），動作姿勢有拿它的雙手武器動作當參考，沒有搬檔案

## 重做一次

造型與貼圖在 `tools/art/style2/hero_*.py`（取代舊的 `5_fighter.py`），骨架與動作沿用 `tools/art/gladiator/`：

```
export GLAD_WORK=<暫存資料夾>
python tools/art/gladiator/1_body_sdf.py
blender --background --python tools/art/gladiator/2_build.py     # 只拿骨架與身體
python tools/art/style2/hero_1_src.py
blender --background --python tools/art/style2/hero_2_build.py   # 頭盔、肩甲、大劍、裝備
python tools/art/style2/hero_3_paint.py                          # 很慢，試畫用 PAINT_S=2048
export GLAD_WORK=$GLAD_WORK/hero
blender --background --python tools/art/gladiator/4_anim.py      # 匯出 gladiator.glb
blender --background --python tools/art/gladiator/10_gear_export.py
blender --background --python tools/art/gladiator/11_icons.py
sh .uiux/故事圖-2026-12-25/來源/run.sh                           # 三張故事圖，算完要自己蓋到 assets/gladiator/story/
blender --background --python tools/art/style2/hero_check.py -- assets/gladiator/gladiator.glb   # 量腳有沒有陷地
```

造型改了要重烘頭像與殘影：`godot --path . res://scenes/debug/GladiatorBake.tscn -- --bake`。
看圖：`godot --path . --resolution 2532x1170 res://tools/art/style2/hero_shot.tscn -- --out=<資料夾>`。
菁英頭像（隊伍色固定中性金）：`godot --path . res://tools/art/style2/elite_icons.tscn -- --out=<資料夾>`，再跑 `python tools/art/style2/icon_outline.py <資料夾>`。

中間檔放在系統暫存的 `gladiator_work`，可用環境變數 `GLAD_WORK` 改位置；`GLAD_OUT` 可以先輸出到別的地方，看過再換進來。
在 Godot 裡驗收：`godot --path . res://tools/art/gladiator/gear_test.tscn -- --out=<資料夾>`。
場地目前只在 Blender 裡，還沒做成遊戲用的檔案。
沙地是黃的，隊伍色用黃色會跟青銅混在一起，建議避開。
