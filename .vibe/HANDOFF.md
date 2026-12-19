# Handoff：地板加石板紋路、草叢重做成圓頭灌木、木箱拿掉，等多米試玩

> 產出時間：2026-12-20 上午（上一份備份在 `.vibe/handoff/archive/2026-12-20-凌晨.md`）
> 2026-12-17 以前的完整紀錄在 `.vibe/handoff/archive/2026-12-20-0011-舊版完整紀錄.md`。

## ✅ 2026-12-20 上午這一輪（多米三項回饋，已提交；只改平塗舊場景）

平塗全組試玩 391 項全過、時間到組 48 項全過、模擬 20 場打完。

- 地板紋路（多米：地板有點太素，想要像他給的截圖那樣有點紋路）：整個場地一張石板地 `assets/flat/tiles/floor_cobble.png`（`tools/art/draw_flat_floor_cobble.py` 算出來的：碎石板＋中間一圈方石＋離牆一圈方石帶），`floor_tiles.gdshader` 讓每塊磚照自己在場地的位置讀圖（`use_floor_pattern`、`arena_half`），磚掉下去紋路跟著走
  - 顏色守 AAP-64：石頭 bb7547、石縫 8e5252、縫寬 0.024 公尺。試過少數石頭換 ba756a，整片像長粉色斑，拿掉了（`STONE_VAR_RATIO = 0`）
  - 多米給的參考檔 `scene-hub_showdown.glb` 是荒野亂鬥的場景，只拿來看長相，沒有取用裡面任何貼圖；中間的星星骷髏徽章是人家的標誌，沒畫
  - 圖照 16 公尺場地畫，改場地大小要重畫
- 草叢（多米：看起來還是很怪，格格不入）：`grass_patch.gd` 的 `_build_tiles` 那套改成一塊磚 2x2 叢圓頭大葉、前後列錯開，整列外輪廓一圈 221c1a 描邊（每片葉子後面墊一片大一圈的深色葉，shader 用 UV2.x 沿視線往後推），根部一條深色細邊；壓平的殘株改圓頭小葉。旋鈕：`TILE_TUFT_SPACING`、`TILE_LEAF_LENGTH`／`_WIDTH`、`TILE_OUTLINE_WIDTH`、`TILE_SHINE_*`、`TILE_STUB_*`
- 木箱（多米：箱子想移除）：`Arena.CRATE_CELLS` 清空，原本 7 格留在註解，填回去就恢復；`Crate` 與 AI 繞箱等程式都沒刪。autotest 的 `_test_crates()` 在沒木箱時只檢查一項。「拆箱達人」獎從此不會頒（分數大於 0 才發）

- 同日追加（都已提交）：
  - 地板石頭加深淺（多米點頭破例用色盤外的顏色：本色往暗面／亮面靠幾成，`STONE_TONES`），之後他說「再淡一點」→ 深淺減半、石縫往本色靠 45%（`SEAM_FADE`）。多米：「地板這樣很不錯」＝定案
  - 多米：草和四周牆也要像地板這樣的畫風、不要粗描邊 → 草的邊從 221c1a 改成深綠 23674e、寬 0.055→0.03（`TILE_OUTLINE_*`）；牆塊與角柱的外框從描邊色 3 像素改成牆暗面 a08662、2 像素（`outline_flat.gdshader` 新增 `use_line_color`／`line_color`，`arena.gd` 的 `FLAT_WALL_LINE_*`），`wall_side.png`、`post.png` 的貼地線與菱形邊也改成牆暗面（`draw_flat_env.py`）
  - 沒動：史萊姆、道具、技能書、HUD 的描邊（多米只點名草和牆）

- 同日第三輪（已提交）：
  - 草叢再自然一點（多米：內部還是有點一排排；草的地板不需要填上顏色）：每叢左右前後亂挪、高矮胖瘦差更多（`TILE_SCATTER`、`TILE_LENGTH_RANGE`、`TILE_WIDTH_RANGE`、`TILE_ANGLE_JITTER_DEG`）；根部貼地那條深色邊不鋪了（`_foot` 留著沒呼叫）
  - 地板紋路淡到快看不見（多米原話）：`STONE_TONES` 縮到 ±3～4%、`SEAM_FADE` 0.8
  - 圍欄四個角（多米：看起來很奇怪）：角柱改成跟牆塊一樣高、同一張側面圖，琥珀菱形拿掉（`FLAT_POST_HEIGHT := WALL_HEIGHT`；`post.png` 平塗舊場景不再用）
  - 試玩新發現兩個偶發失敗（連跑三次各出現一次，第三次全過，跟這輪外觀改動無關、沒查根因）：「找得到一叢在圈外的草」（`_patch_outside_zone`，看圈縮到哪）、「放開右搖桿施放跳斬」

### 這一輪還沒驗、可以再調的

- 草叢：內部還是有點一排排；葉頂約 0.72 公尺比原本高一點；搖擺動態、起火畫面、手機效能沒看
- 少了 7 個掩體後的手感、卡通畫風與 F3 新場景都沒跑

## ✅ 2026-12-20 凌晨完成的（全部已提交，只改平塗畫風＋舊場景為主）


提交：3dd06d0（草叢）→ 4110465（特效）→ 9ca897b（掉洞）。最後一次平塗全組試玩 398 項全過；時間到組 48 項全過（掉洞那包之前跑的）。

- 草叢（多米：草地下不要放綠地板、被毀滅後要像他給的荒野亂鬥圖）：綠底座拿掉，葉子直接長在地板、每列靠磚前緣；壓平後大葉藏起來、換成一排排貼地小葉子（`grass_patch.gd` 的 `_stub`、`TILE_STUB_*`，同一列撇同一邊、隔列換邊）
- 特效六項改手繪風（多米點頭的表 1–6）：
  - 毒圈紅線、下一圈白線（`zone_lines.gdshader` 的 sketch 分支，一秒重畫 8 次；紅線不斷口）
  - 地板塌陷：警告兩色硬切、裂縫分階、磚分階掉落與升回（`stage_pit.gd`、`floor_tiles.gdshader`；疊圖版 `stage_pit.gdshader` 也改了）
  - 三連斬震波分 5 階放大後直接消失；必殺球閃白改白／原色／白三格
  - 木箱殘骸破洞分 5 階消失（`crate.gd` 內嵌 shader）
  - 決勝一擊亮圈硬邊帶尖角、壓暗分 4 階（`finale_spotlight.gdshader`、`decisive_finale.gd`）
- 掉進地洞直接死（多米：掉到地洞會變成死亡，要有掉到地洞裡的畫面）：`die_in_pit`，擊殺歸屬與圈外即死共用 `_begin_field_death`；史萊姆 0.45 秒滑到坑中心、縮小沉下去、坑口冒煙、不爆身體；HUD「掉進地洞／把 %s 打進地洞！／被 %s 打進地洞」；`pit_fall_damage`、`pit_eject_distance` 已拿掉
- 查過「突然死亡最後一圈露格線」：不是 bug，是 b14462d 之前拍的舊截圖，已重拍

## 🚧 還沒驗（多米都還沒玩過）

- 靜態截圖看不出的動態：毒圈線重畫的跳動、塌陷警告快塌時一秒換色 14 次會不會太閃、木箱殘骸 0.4 秒破洞、決勝「決勝！」大字跟壓暗一起分階消失（同一層 modulate，沒拆開）、掉洞沉到底與被打進洞時慢動作疊下沉的觀感
- 塌陷警告兩色是暗磚色 71413b 與警告紅 b4202a，暗色跟地板差不多；要更跳把 `TILE_WARN_DARK` 換成琥珀
- 隱身：自己躲草時身體跟草幾乎同色（對比約 1.3:1），只靠細亮邊。可調 `game_config.gd` 的 `grass_ghost_opacity`（0.4）或 `slime_body.gdshaderinc` 的 `ghost_edge_width`（0.45）。這是有底座時量的，去底座後沒重量
- 卡通畫風、F3 新場景沒跑（草不跟毒圈裁切的老問題仍在；掉洞的疊圖版沒截圖）
- 模擬 20 場沒有任何一場觸發掉洞死亡（`sim.gd` 的 `pit_deaths`／`pit_kills` 沒被真的跑到）
- 真手機沒測

## ⚠️ 試玩的坑

- `--sceneshot`、`--timeup`、`--showcase` 都要跟 `--autotest` 一起下，單獨下只會開著遊戲不動（這次有子代理因此佔鎖 16 分鐘）。跑試玩一律包 `timeout 480`
- 「被打飛出圈」那組 3 項偶發失敗已修（把兩隻旁觀 AI 擺到圈的另一頭），連跑三次沒再出現
- 2026-12-20 那兩個偶發失敗都查到根因、修掉了（都是測試的時機與擺位，不是遊戲的 bug，只改 `scripts/debug/autotest.gd`）。修完平塗全組連跑五次、時間到組一次都零失敗：
  - 決勝一擊「先停住／慢動作」2 項：不是掉洞造成的。完整對戰打到第 62 秒會停下來拍縮圈截圖，那裡原本等 0.3 秒遊戲時間；比賽剛好在這 0.3 秒裡分出勝負的話，特寫把時間壓到 0.02～0.2 倍，等完已經過了一秒多，回頭檢查時停住與慢動作都播完了。現在改用 `_mid_match_shot`，等的時候比賽一結束就不拍、馬上回去檢查
  - 必殺球與三連斬 15 項，其實是兩件事：
    - 14 項連鎖：命數測試（`_test_lives_and_elimination`）會開對戰時鐘並把時間跳到第 129 秒，這場排好的場地事件就在那裡被觸發，拖進下一項必殺球測試。排到地板塌陷、坑又開在場中央那一排（例如格子 (7,6)、(8,6)）時，必殺球測試把假人擺上去就掉洞死，第二下打不到，後面全掛。現在預告一出來就 `clear_all()` 取消，並多一項檢查「這段沒有留下場地事件」
    - 「在安全區裡慢慢飄」1 項：原本量 1.5 秒頭尾兩點的直線距離，球剛好在這段掉頭就會很短（約 2% 機率）。改成量走過的路
  - 全組的通過項數會是 394 或 399：完整對戰最後不是被人打死分勝負（被圈扣死）時不放特寫，少 5 項，正常
  - 副作用要知道：完整對戰那場的場地事件排程，在前面的命數測試就用掉了，所以完整對戰裡不會自己發場地事件（修之前也是這樣）
- 全組試玩有一次跑到結算畫面後卡住不結束（原因沒查，只發生一次）
- 必殺球閃白檢查（`autotest.gd` 約 2877 行）餘裕變小，電腦卡到 35–50fps 以下可能偶發失敗

## 📌 關鍵決策（多米定的，別再問）

- 色盤對應：地板 bb7547／亮 dba463／暗 71413b、牆 e4d2aa／a08662、水 143464／122020、描邊 221c1a、奶油白 fef3c0、特效紅 df3e23、琥珀 f9a31b
- 史萊姆：玩家萊姆綠 9cdb43、粉紅 e86a73、藍 588dbe、黃 ffd541；草叢主色 5daf8d、根部 328464
- 特效用程式逐格畫，不用 AI 生圖；特效類改手繪、物件類（史萊姆、地板、牆、木箱、草）維持乾淨平塗
- 2026-12-20：地板要有紋路、場上不放木箱、草叢要跟場景合
- 瞄準弧線、瞄準射程圈、必殺球影子不改手繪（我建議的，多米照推薦做）
- 草地下不要綠地板；壓平後留小葉子
- 掉進地洞會死；無敵擋不住；歸屬照打出圈
- 跳躍快 15%；地板底下是磚但平常看不出拼接
- `E:\多米遊戲素材大全\拼接場景地圖` 我建議不拿來鋪地板，多米還沒回

## 📂 重要檔案

- `resources/game_config.gd`：所有數值
- `scripts/art/flat_palette.gd`：平塗色票
- `scripts/arena/arena.gd`、`grass_patch.gd`、`stage_pit.gd`、`crate.gd`
- `scripts/game/stage_events.gd`（坑、起火、強風）、`safe_zone.gd`
- `scripts/characters/slime_character.gd`（`die_in_zone`／`die_in_pit`）、`slime_animation.gd`（`play_pit_fall`）
- `shaders/` 裡 `zone_lines`、`floor_tiles`、`stage_pit`、`finale_spotlight`、`ring`、`grass_tile`
- `tools/art/draw_flat_vfx.py`＋`scripts/effects/sprite_vfx.gd`：手繪序列圖
- `.vibe/規矩檔.md`：動工前必讀

## ⏭️ 下一步

等多米試玩回饋。沒有排好的待辦。候選（要做先問）：

- [ ] 草的搖擺改一秒 8 格跳著晃（我提過，多米沒明講要）
- [ ] 卡通與新場景的草跟著毒圈裁切
- [ ] HUD 與搖桿寫死色換到色盤、更新 `docs/畫風規格-第三版.md` 色票表
- [ ] 修「被打飛出圈」測試的偶發失敗（把旁觀 AI 擺遠）

## 環境

- Godot：`E:\老虎機釣魚\tools\godot\Godot_v4.7.2-stable_win64_console.exe`
- 載入檢查 `--headless --path . --quit`；新增 class_name 或重畫 png 後 `--headless --path . --import`
- 全組試玩 `timeout 480 <godot> --path . -- --autotest --art=flat`（約 4 分鐘，會開視窗）；時間到組加 `--timeup`；場景截圖加 `--sceneshot --scene=old|new`（約 13 秒，含掉洞、縮圈），存 `.autotest/`
- 模擬 `--headless --fixed-fps 60 --path . -- --sim --sim-matches=20`
- 同時只跑一個 4.7.2：`mkdir .autotest/.godot_lock` 當鎖，跑完 `rmdir`。多米自己也可能開著遊戲（沒帶測試參數的那個程序別砍）
- 只有本機 git、沒有遠端。提交要指定檔名，不准 `commit -a`；`assets/tiles/dirt_block.png.import` 不是我們的，不要提交
- python 用 `python`，別印 emoji；守門 hook 會攔 `rm -rf`、`git reset --hard`
