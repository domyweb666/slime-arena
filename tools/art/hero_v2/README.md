# 主角新造型（大頭卡通）

對戰裡的主角用 `assets/foes/hero_v2.glb`，骨頭、節點、動作的名字跟舊的 `hero.glb` 一樣，動作有加大，長度與時間點沒變，規則也沒變。

## 換回舊的

`scripts/characters/foe_look.gd` 的 `NEW_HERO` 改成 `false`。兩個模型檔都留著，隨時可以換來換去。

穿了商店裝備的舊模式（聯賽、舊「打上去」）會自動用舊主角，因為那些裝備是照舊身體做的。

## 重做

```sh
python tools/art/hero_v2/build.py                                   # 約一分鐘，要 numpy、Pillow、scipy、numba
sh .autotest/onelife-rules/g.sh imp 300 --headless --import
sh .autotest/onelife-rules/g.sh look 60 "res://tools/art/hero_v2/Look.tscn" --resolution 1920x1080 -- --look
```

最後一行把十一段動作排成圖，存在 `.autotest/hero_v2/`。加 `--model=hero` 看舊的，加 `--clips=run,idle` 只看幾段。

## 動作誇張到什麼程度

強度表是 `tools/art/motion/exaggerate.py` 最上面的 `STRENGTH`，一段一個數字：0 是原本的動作，1 是做滿。多米 2026-12-28 選「很誇張」，所以全部是 1，只有砸地（`leap_slam`）從 1 開始、第 3 格收到 0.55，不然身體折太深會擋住臉。改完跑上面三行。

- 想改動作本身長什麼樣（彎幾度、劍往哪擺），改同一支的 `PLAN`。
- 每段的長度、劍打到的那一刻都不會變，遊戲的判定靠它們。
- 只要原本的動作：`build.py --plain`。
- 劍和手有沒有插進頭盔：`python tools/art/motion/clash.py assets/foes/hero_v2.glb`。
- 跳斬時整個人前後再倒幾度，新主角用 `gladiator_visual.gd` 的 `NEW_HERO_LEAN_HANG`、`NEW_HERO_LEAN_SLAM`，別的角色照 `slash_style.gd`。

`tools/art/motion/` 每個角色都能用：`python exaggerate.py 輸入.glb 輸出.glb`。

## 檔案

- `body.glb`：Tripo 生的共用素體，總高 1.0，面向 +X，Mixamo 骨架。
- `gear.glb`：Sculta 做的 20 個零件，顏色在頂點色裡。原始碼在 `parts/gear.sculta`，改了跑 `parts/run.sh`，再跑 `build.py`。
- `build.py`：把上面兩個裝到舊骨頭名字的骨架上，動作從 `assets/foes/hero.glb` 換算，最後叫 `tools/art/motion/exaggerate.py` 加大。輸出 `hero_v2.glb`、`body_base.png`（素體貼圖）、`body_mask.png`（全黑）。
- `play.gd`、`Play.tscn`：真的開一場「打進羅馬」錄影，用法寫在檔頭。

## 換別的角色

素體、零件、動作來源、輸出檔名都是參數：

```sh
python tools/art/hero_v2/build.py --body 新素體.glb --moves assets/foes/shield.glb --out shield_v2 --skin shield_v2
```

素體的骨架與骨頭順序要跟 `body.glb` 一樣。還要自己動手的：

- 穿什麼改 `build.py` 最上面的 `OUTFIT`。掛在頭上的零件（髮鬚也是）寫 `("零件名", "head")`，零件要在 `--gear` 那個檔裡，或先併進去。
- 拿單手武器、盾、長矛、炸彈的手臂姿勢還沒搬過來，樣張的算法在 `design/裝備系統樣張-1228/gear_puppet.gd` 的 `_reach_left`。
- `foe_look.gd` 的 `paint_new_body` 現在只認 `body_base.png`，每個角色貼圖不同時要多收一個名字。
