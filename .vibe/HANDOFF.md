# Handoff：多米九項回饋＋三輪追加都做完提交，等多米試玩

> 產出時間：2026-12-20 00:11
> 2026-12-17 以前的完整紀錄（各功能的設計決定、多米原話、踩過的坑）在 `.vibe/handoff/archive/2026-12-20-0011-舊版完整紀錄.md`，要查舊事去那裡找。

## ✅ 這次完成了什麼（全部已提交，只改平塗畫風＋舊場景）

提交：2315800 → be8adfe → b14462d → d3874d7。最後一次平塗全組試玩 386 項全過。

- 色系換成 AAP-64（`scripts/art/flat_palette.gd`、`tools/art/flat_palette.py`，常數名沒變只換值；素材重產）
- 技能與環境特效重做成手繪風（`tools/art/draw_flat_vfx.py` 整支重寫，Python 逐格畫硬邊序列圖）
- 移動速度 6→7.5、砸擊半徑 2.3→1.8、跳斬時間 ×0.85（快 15%）、跳高 3.0→2.6
- 瞄準弧線改對稱拋物線；搖桿與道具鈕照荒野亂鬥比例擺、平常半透明
- 地板改成 MultiMesh 方磚（一磚＝一個邏輯格 1.23 公尺），平常看不出拼接；掉洞事件整格抽掉
- 毒圈改不透明深紅，圈外的草與木箱沿圈線裁掉
- 落點圈、炸彈預告圈、必殺球地上圈改手繪圈線（`GroundRing.use_sketch()`）
- 草叢改佔整塊地板磚（`arena.GRASS_CELL_RECTS`，26 磚），躲藏與壓平判定照磚算
- 草叢外觀照荒野亂鬥的做法重做（`shaders/grass_tile.gdshader`、`grass_patch._tile_leaves`）

## 🚧 還沒做完／還沒驗

多米都還沒玩過，下面是我自己知道沒驗到的：

- 真手機沒測（搖桿位置、半透明觀感、效能）
- 平塗畫風下，半透明隱身的人躲在新草裡清不清楚（葉子整片面向鏡頭，可能比舊版擋人）
- 草叢起火、壓平後長回來、微風；壓平後是一塊素色綠墊，比較單調
- 炸彈預告圈、必殺球地上圈的手繪版只在試玩截圖露出一小段
- 突然死亡截圖（`.autotest/71_sudden_death_bomb_flat.png`）裡最後一圈的地板隱約看得到格線，原因沒查
- 草叢改整格那包的子代理被會話重開打斷、沒回報；結果靠截圖與全組試玩確認，程式沒逐行審
- 卡通畫風與 F3 新場景的草沒跟著毒圈裁切，會從紅色裡凸出來
- 沒換成手繪的：瞄準射程圈（維持細線）、必殺球影子、三連斬震波仍是放大淡出、木箱殘骸淡出、必殺球被打閃白
- HUD／搖桿裡寫死的顏色沒換到色盤；`docs/畫風規格-第三版.md` 色票表還是舊值
- 卡通畫風全組試玩有一項老問題偶發失敗（「放開右搖桿施放跳斬」，視窗失焦）

## 📌 關鍵決策（多米定的，別再問）

- 色盤對應：地板 bb7547／亮 dba463／暗 71413b、牆 e4d2aa／a08662、水 143464／122020、描邊 221c1a、奶油白 fef3c0、特效紅 df3e23、琥珀 f9a31b
- 史萊姆：玩家萊姆綠 9cdb43、粉紅 e86a73（原小紅）、藍 588dbe、黃 ffd541
- 草叢主色 5daf8d、根部 328464
- 特效用程式逐格畫，不用 AI 生圖
- 跳躍快 15%（不是 25%）。模擬 20 場命中率：改之前 48.3%、快 25% 48.5%、快 15% 42.9%、跳躍不變 35.5%
- 地板底下是磚、但平常要看不出拼接
- `E:\多米遊戲素材大全\拼接場景地圖` 是五套 16 像素 2D 圖塊包，我建議不拿來鋪地板（像素風＋自帶明暗，跟平塗不合）。多米還沒回要不要用；他若指定某張地板的感覺，用平塗重畫

## 📂 下個會話最重要的檔案

- `resources/game_config.gd`：所有數值（.tres 沒有覆寫）
- `scripts/art/flat_palette.gd`：平塗色票
- `scripts/arena/arena.gd`：地板磚、`set_tile_look`、`GRASS_CELL_RECTS`、木箱格
- `scripts/arena/grass_patch.gd`＋`shaders/grass_tile.gdshader`：草叢
- `shaders/floor_tiles.gdshader`、`zone.gdshader`、`zone_lines.gdshader`、`zone_clip.gdshaderinc`
- `tools/art/draw_flat_vfx.py`＋`scripts/effects/sprite_vfx.gd`：手繪特效
- `scripts/ui/game_hud.gd`、`virtual_joystick.gd`、`item_button.gd`：搖桿版面
- `.vibe/規矩檔.md`：動工前必讀

## ⏭️ 下一步從哪繼續

1. 等多米試玩回饋，照他講的改。沒有排好的待辦。
2. 多米若沒有新指示而說「繼續」：先做上面「還沒驗」裡最可能被他撞到的兩件——
   - 開 `--autotest --art=flat` 看 `.autotest/34_grass_*` 是不是平塗版的截圖（上次看到的是舊的卡通圖），確認躲在新草裡的半透明角色看得清楚
   - 查突然死亡最後一圈地板露格線的原因（懷疑是磚被染色後沒還原，看 `stage_pit.gd`／`reset_tile_look`）

## 🧩 剩下的工作（工作包）

目前沒有多米交辦而未做的事。以下是我列的候選，要做先問他：

- [ ] A：卡通與新場景的草跟著毒圈裁切｜縮圈截圖沒有草凸出紅色｜`grass_clump.gdshader`、`grass_patch.gd`｜無
- [ ] B：剩下的程式圓圈改手繪（射程圈細線版、三連斬震波、木箱殘骸）｜截圖對照｜`draw_flat_vfx.py`、`finisher_orb_director.gd`、`crate.gd`｜無
- [ ] C：HUD 與搖桿的寫死色換到色盤、更新畫風規格文件｜截圖顏色都在 AAP-64 內｜`scripts/ui/*`、`docs/畫風規格-第三版.md`｜無

## 環境（每次都用得到）

- Godot：`E:\老虎機釣魚\tools\godot\Godot_v4.7.2-stable_win64_console.exe`（工作列上很多 4.8 的是別的專案，不用管）
- 載入檢查 `--headless --path . --quit`；新增 class_name 或重畫 png 後 `--headless --path . --import`
- 全組試玩 `--path . -- --autotest --art=flat`（約 6 分鐘，會開視窗）；`--timeup` 是時間到組；`--sceneshot --scene=old|new` 只截場景圖（含掉洞、縮圈），存 `.autotest/`
- 模擬 `--headless --fixed-fps 60 --path . -- --sim --sim-matches=20`
- 同時只跑一個 4.7.2；多個子代理要跑時用 mkdir 當鎖輪流
- 只有本機 git、沒有遠端。提交要指定資料夾或檔名，不准 `commit -a`；`assets/tiles/dirt_block.png.import` 不是我們的，不要提交
- python 用 `python`，別印 emoji；素材 png 的 `.import` 是手寫 Lossless、無 mipmap
- 守門 hook 會攔 `rm -rf`、`git reset --hard`，子代理別用

## 🗑️ 這次會話的雜訊（下次別重新討論）

- 跳躍快 25% 那版已被多米否決，改成 15%
- 地板磚一度畫了磚縫、亮邊、明暗差，多米說要看不出拼接，已拿掉
- 草叢一度用半格小格排在圓範圍裡，已改成整塊磚
