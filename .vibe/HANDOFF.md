# Handoff：真機四點回饋改完，等多米挑「跳的顯示」與介面、點頭出 TestFlight

> 產出時間：2026-12-22。上一份在 `.vibe/handoff/archive/2026-12-20-2315.md`；動畫面前先讀 `.vibe/handoff/archive/2026-12-20-上午.md`（地板、草叢、特效的決定與試玩的坑）
> 改動都在分支 `work/feel-1222`（從 main 開），本機已提交、沒推、沒併 main。

## 多米要的（玩過 TestFlight 0.1.0（4）之後）

「1.在手機上很lag 2.操作很不靈敏，移動和使用招式我覺得都很彆扭，很不靈敏。3.還有顯示跳的方式要再改，目前這版跳的顯示不滿意，你幫我用claude design多畫幾個版本給我。4.不要出現干擾對戰的畫面提示 你幫我規劃介面，你研究一下GamRef」

**推 `tf-*` 標籤就是上傳，要他說了才推。**

## 已完成

- 卡頓：根因是特效播完材質整個丟掉，引擎把著色器也刪掉，下次再從頭編。`ShaderKeeper` 每種設定留一個材質，`EffectWarmup` 開場把特效與著色器先跑一次。桌機 30 秒量測：對戰中編譯 102 → 7～9 次，超過 8 毫秒的停頓 29 → 2～3 次。新增用完就丟的 `StandardMaterial3D` 時記得呼叫 `ShaderKeeper.keep`
- 手機另外兩件：3D 畫面最高畫 900 像素高（HUD 不受影響），固定 60 張（`allow_high_refresh_rate=false`）
- 操作：搖桿中心就是手指按下去的點；移動搖桿推到底的距離 0.13 → 0.085 畫面高，瞄準 0.13 → 0.18；按放在同一幀、空中或落地硬直時出招都算數；點一下不拉＝跳向最近的敵人（新行為）；加速 56 → 100（電腦也一樣）；鏡頭跟隨 6 → 11
- 提示：中央橫幅、圈外警告、下方事件大板都拿掉，改成時間下面的小字。「突然死亡！」大字還在（那 2 秒大家停手）
- 驗證：平塗全組 417、時間到 48、選單兩種比例各 99、電腦對手 10，全過。假新手勝率（各 100 場）簡單 41%、普通 19%、困難 1%，跟改之前的差距在誤差內

## 等多米

1. 畫布 https://claude.ai/artifact/PpFcVpo2D2h7WywtXqTgu4：跳的顯示 A～F 挑一版（推 E 四段弧線往內收）、對戰畫面甲或乙（推甲只剩頭像）、開始／結算／暫停三張看順不順眼。**遊戲裡「跳的顯示」還是舊的**
2. 要不要先出 TestFlight 給他試卡頓與操作，或等跳的顯示做完一起出

## 下一步從哪繼續

照他挑的改 `scripts/combat/aim_indicator.gd`、`scripts/effects/landing_marker.gd`，介面改 `scripts/ui/`。改完跑全組試玩。出版前改 `tools/ios/testflight_notes.txt`，併 main，推 `tf-2`。

## 還沒查清楚的

- 手機上的效果沒驗到：數字都是桌機量的。真機還卡的話，下一個候選是匯出時先烘好著色器（`shader_baker/enabled`，聽說要在 macOS 上不加 `--headless` 匯出才有用，沒試過）
- 全組試玩 2026-12-22 有一次跑到第 56 行就停、結束代碼 1、沒有錯誤訊息，原因沒查到，重跑兩次都完整跑完
- 上一份留下的三件（試玩停在撿取模式、草叢選目標、簡單電腦自殺偏多）都沒動

## 規矩與環境

- 提交要指定檔名，不准 `commit -a`；`*.import` 顯示有改只是換行，不提交
- Godot：`E:\老虎機釣魚\tools\godot\Godot_v4.7.2-stable_win64_console.exe`；專案裡同時只開一個，用 `mkdir .autotest/.godot_lock` 當鎖、跑完 `rmdir`。別的專案常有 Godot 在跑，只能停自己開的
- 新增 `class_name` 後要先跑一次 `--headless --import`，不然會編不過
- 全組 `timeout 480 <godot> --path . -- --autotest --art=flat --scene=old`（約 225 秒，會開視窗，電腦要空）；`--timeup`、`--aitest`（可 headless）、`--sceneshot` 都要跟 `--autotest` 一起下；選單 `--menutest`（用法在 `scripts/debug/menu_test.gd` 開頭）；難度 `python tools/ai_train/evaluate.py rookie --matches 100`（約 3 分鐘）
- 主場景是 Start.tscn，檢查對戰載入要在指令後面加 `res://scenes/main/Main.tscn`
- 備用字型不要放系統字型，Mac 上的 Godot 讀不了蘋方
- 倉庫要維持私人：素材授權不准再散布，清單在 `docs/素材授權清單.md`
- 只試編譯：`gh workflow run ios.yml -R domyweb666/slime-arena --ref <分支> -f compile_only=true`
