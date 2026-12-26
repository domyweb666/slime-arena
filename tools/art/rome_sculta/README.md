# 羅馬場地的零件（用 Sculta 做，沒用 Blender）

場內的斷門、斷柱、頭盔碑、雄鷹碑、青銅盾，還有看台上的觀眾，都是這裡做的。牆、看台、拱門、遮陽布沿用 `tools/art/style2/rome_*.py` 做好的那份，沒動。

## 先裝 Sculta

固定用 0.5.1，裝在 `.autotest/tools/sculta/`，不進版本庫：

```
npm install --ignore-scripts --prefix .autotest/tools/sculta sculta-3d@0.5.1
```

Sculta 是 GPL-3.0。這裡只拿它產生模型，它的程式和內建素材都沒有放進遊戲。Python 要有 numpy、scipy、Pillow。

## 重做

```
bash tools/art/rome_sculta/run.sh
```

約 2～4 分鐘。會改 `assets/arena/rome/` 的 `arena_28_v2.glb` 和 `ground.png`，重跑結果一樣。跑完要開一次 Godot 的 `--headless --import`。

如果重跑了 `tools/art/style2/rome_run.sh`（Blender 那版），裡面的舊柱子、石像和舊觀眾會回來，再跑一次這裡的 `run.sh` 就會換掉。

## 檔案

| 檔案 | 做什麼 |
|---|---|
| `stone.sculta` | 柱腳、三種斷柱、柱鼓、柱頭、門楣、石板、碎石 |
| `monument.sculta` | 底座、大頭盔、雄鷹、盾 |
| `crowd.sculta` | 六種觀眾，各有近看和遠看兩份 |
| `build.py` | 擺位置、對貼圖、算明暗、寫回場地 glb |
| `glb.py` | 讀寫 glb |
| `litter.npz` | 從舊場地留下來的地門、斷劍、長矛、牆腳碎石 |
| `extract_litter.py` | 當初怎麼拿出 `litter.npz`，平常不用跑 |

## 改的時候要知道

- `mat` 的名字就是貼圖集的格子，格子表在 `tools/art/style2/rome_tilemap.py`。冒號後面的 `fit` 是整格貼在正面，`fill` 是石板頂面鋪滿一格
- 貼圖座標在 `build.py` 算。Sculta 的 `unwrap` 會把整個零件擠進一格，石紋的大小和方向會亂掉，所以沒用
- 鏡頭看不到的面已經刪掉，省了大約四成。哪天鏡頭會轉到場地後面，要把 `build.py` 的 `seen` 關掉再重做
- 地面的影子是畫死的，場內東西搬了位置要重跑 `run.sh`
- 高度：東西最高約 2 公尺，人站在後面至少看得到上半身。門楣再墊高就會擋住人
