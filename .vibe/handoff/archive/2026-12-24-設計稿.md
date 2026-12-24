# Handoff：預備跳、鏡頭、移除樹做完；風格與結算設計稿等多米選

> 2026-12-24。上一份全文在 `.vibe/handoff/archive/2026-12-24-tf5.md`（搶果凍、技能書、美術 B 版的細節都在那）。
> 分支 `work/polish-1224`，沒 push、沒併 main。下一版 TestFlight 是 `tf-6`，要多米說了才推。標籤不能打在帶 `[skip ci]` 的提交上。

## 這次多米要的六件

1. 預備跳不要形變：做完（ed3e936）。瞄準拉長、蓄勢壓扁都拿掉；空中拉長與落地壓扁還在
2. 線上對戰怎麼做：`docs/線上對戰做法-2026-12-24.md`，推薦東京小主機當裁判，第一步是家裡 Wi-Fi 兩支手機對打，0 元。沒動程式
3. 結算畫面：設計稿三版（A 場上慶祝含輸的版本、B 果凍罐、C 這場怎麼贏的）加成就頁 15 個，還沒做進遊戲
4. 鏡頭稍微跟隨：做完（fb7d0cc），數值 `game_config.gd` 的 `camera_follow_*`；提示列蓋到自己會淡掉（5e36dd8）
5. 樹與小島拿掉：做完（4a5322c），荷葉補到 53 片
6. 整體風格：三個方向（1 水燈夜、2 木版畫、3 果凍玩具），我推薦 1

畫布：https://claude.ai/artifact/8LCXbsYSQmeg9HWkkDEu1X （兩頁：整體風格、結算畫面）。產生程式在 `.uiux/風格與結算-2026-12-24/`，`python boards.py` 會重產並截圖到 `shots/`；鏡頭角度跟遊戲一樣，但拉遠一點（15.6）。改稿後要用 publish_files 更新畫布。

## 等多米

- 選風格 1／2／3，選結算 A／B／C（結算稿用風格 1 畫，選別的風格可以換皮）
- 線上對戰要不要做第一步；文件裡另有三題（線上不出瞬發書、名字用挑的、成就先做）
- 成就名稱與條件還是草稿，做之前給他看過。條件裡的數字沒對過模擬
- 真機：鏡頭會不會暈或拖

## 選定之後

先做風格的地板、圍牆、水面、史萊姆（史萊姆從圓球改成饅頭形、半透明、肚子裡有果凍），再做結算與成就。成就照 `E:\躲避尖刺\scripts\achievements.gd` 的寫法（清單一張表、判定跟畫面分開）。改名鈕與素材來源那行在新結算稿裡沒放，要搬到主畫面／授權頁，別弄丟。

## 還留著的

- 站上緣正中間，自己的名字會被時間牌蓋住
- 16:9 站角落時，對角敵人只露出約七成；左右偏 3.5 公尺再小，右下角會被道具鈕蓋住
- `assets/nature/eee/` 兩個灌木模型沒人用；「新場景」拿掉樹後沒開起來看
- 主組第一次跑失敗 4 項（走過去撿問號箱），單獨重跑 3 次與整組重跑都過，原因沒證實
- 測試：主組 451、搶果凍截圖 8、選單搶果凍兩種比例各 97、舊玩法各 99、時間到 48、電腦對手 10，失敗 0（後兩組在提示淡出之前跑的）

## 規矩與環境

- 提交要指定檔名，不准 `commit -a`；`*.import` 顯示有改只是換行，不提交
- Godot：`E:\老虎機釣魚\tools\godot\Godot_v4.7.2-stable_win64_console.exe`；專案裡同時只開一個，用 `mkdir .autotest/.godot_lock` 當鎖、跑完 `rmdir`。別的專案常有 Godot 在跑，只能停自己開的
- 新增 `class_name` 後要先跑一次 `--headless --import`，不然會編不過
- 全組 `timeout 480 <godot> --path . -- --mode=classic --autotest --art=flat --scene=old`（約 225 秒，會開視窗，電腦要空）；`--timeup`、`--aitest`（可 headless）、`--sceneshot` 都要跟 `--autotest` 一起下；選單 `--menutest`（用法在 `scripts/debug/menu_test.gd` 開頭）；難度 `python tools/ai_train/evaluate.py rookie --matches 100`（約 3 分鐘）
- 主場景是 Start.tscn，檢查對戰載入要在指令後面加 `res://scenes/main/Main.tscn`
- 備用字型不要放系統字型，Mac 上的 Godot 讀不了蘋方
- 倉庫要維持私人：素材授權不准再散布，清單在 `docs/素材授權清單.md`
- 只試編譯：`gh workflow run ios.yml -R domyweb666/slime-arena --ref <分支> -f compile_only=true`
