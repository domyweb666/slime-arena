# 大塊頭、瘦猴、瘋牛的新模型

遊戲用 `assets/foes/{big,monkey,bull}_v2.glb` 加各自的 `_base.png`、`_mask.png`。大小、武器長度、前後倒幾度在 `scripts/characters/foe_look.gd` 的 `NEW_LOOKS`；把同一支的 `NEW_FOES` 改成 `false` 就換回舊的。

樣子照多米 2026-12-28 點頭的樣張（`design/體型定案-1228/`），姿勢用同一套算法逐格算出來再存進模型。動作名、長度、砸到地的時間都跟舊模型一樣，規則不受影響。

## 重做

```sh
python tools/art/shapes_v2/build.py            # 三隻；只做一隻就加 big、monkey 或 bull
python tools/art/shapes_v2/build.py --check    # 不寫檔，量跟算出來的姿勢差多少、腳底與武器離地多少
sh .autotest/onelife-rules/g.sh imp 300 --headless --import
```

頭放大、頭盔往後推、把臉打亮跟主角同一套，看 `tools/art/hero_v2/README.md` 的「臉更明顯」。

三個 `.glb.import` 的 `animation/fps` 要是 60。設成 30，跳斬往下砸那一段會少一半的格子。

## 檔案

- `cast.json`：每隻的數字。大小、手勢（第幾秒、手在哪、武器朝哪）、抬頭幾度、左手放哪。想改動作先改這裡。
- `puppet.py`：照 `cast.json` 擺姿勢。不開 Godot 就能出圖，用法寫在檔頭。
- `build.py`：把 `puppet.py` 每一格的姿勢寫成遊戲讀的模型。
- `body_*.glb`：三個素體。`parts.glb`：頭盔、護腕、牛角、武器，原始碼是 `parts.sculta`。
- `moves_hero.glb`：身體動作的來源，2026-12-28 那天的 `hero_v2.glb`。主角之後改動作，這三隻不會跟著變。
- 招式動作（`crack_*`、`triple_tired`、`bull_*`、`intro_*`）從 `assets/foes/{big,monkey,bull}.glb` 讀，所以舊模型不能刪。
- `rig.py`、`glb.py`、`view.py`：讀檔、算骨頭、離線畫圖。
- `play.gd`：真的開一場，連拍跳斬、連跳、衝撞、被打死。`sheet.py`：把拍好的格子拼成一張。
