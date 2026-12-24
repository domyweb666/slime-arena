class_name FlatPalette
extends RefCounted
## 平塗畫風在遊戲程式裡用到的顏色（2026-12-19 多米指定整套換成 AAP-64 色盤，每個顏色都只能從那 64 色裡挑）
## 第三版平塗畫風在遊戲程式裡用到的顏色（與幾個多處共用的平塗數值），全部放這裡，別的檔案不要自己另寫一份。
## 數值照 tools/art/flat_palette.py（畫素材用的色票），規格在 docs/畫風規格-第三版.md。
## 兩邊要一起改。shader 裡的描邊色（outline_flat.gdshader）因為 shader 讀不到這裡，另外寫在 uniform 預設值。
## 只在 Art.is_flat() 時用；卡通模式的顏色照各檔原本的常數。

const INK := Color("221c1a")
const CREAM := Color("fef3c0")
## 牆的亮面（WALL[2]）：角落柱子的頂面；跳斬瞄準的落點圈在冷卻中（放不出來）也用它（放得出來是 CREAM）。
const WALL_LIGHT := Color("fef3c0")
## 石牆本色與陰影中間的一階（WALL_MID）：瞄準的落點圈冷卻中用它（牆的亮面現在跟奶油白同色，分不出放得出來與否）。
const WALL_MID := Color("c7b08b")
## 草叢前排草葉的草綠（GRASS_BLOCK[0]，名字沿用第四版草方塊的配色）：草叢被壓平時噴的碎草（兩種畫風共用，草叢兩種畫風同一套圖）。
const GRASS_BLOCK := Color("328464")
## 牆的本色（WALL[0]）：木箱碎掉噴的木屑（木箱兩種畫風同一套圖）。
const WALL := Color("e4d2aa")
## 各組的本色（技能書、道具、地上的圈用）。
const AMBER := Color("f9a31b")
const PURPLE := Color("793a80")
const TEAL := Color("20d6c7")
const CRIMSON := Color("b4202a")
const PINK := Color("bc4a9b")
## 戰鬥特效的紅（FX_RED[0]）：擊殺的地上紅圈、爆開放射線。比小紅、深紅都更飽和，場景色都壓低，特效靠它跳出來。
const FX_RED := Color("df3e23")
## 風格二的顏色分工（多米 2026-12-25），一眼分得開：
## 紅 WARN_RED：只給對手的警示，看到就要躲（對手的落點、炸彈預告、菁英的招、對手放的地雷）。
## 奶油白 CREAM、金 GOLD：自己的落點、打中人的那一圈、撿得到的東西。
## 青藍 ARCANE：必殺球與它的光。
const WARN_RED := Color("ff2214")
const GOLD := Color("ffbe32")
const ARCANE := Color("38b8ff")
## 縮圈：圈外整片（純色、不透明）、圈邊亮線與死在圈外的溶解色。多米 2026-12-19 定深紅。
## 要改成深紫只動這兩行：Color("231346")、Color("9b66ff")。
const ZONE_OUTSIDE := Color("73172d")
const ZONE_EDGE := Color("df3e23")
## 琥珀的亮面（AMBER[2]）：頭上跳的傷害數字、「暈」字。
const AMBER_LIGHT := Color("ffd541")
## 腳下的圈（GladiatorVisual 畫）：只用角色色既有的色階，不另加新色。
## 自己：玩家綠的亮面當邊、本色當半透明填色。敵人：小紅本色當邊、深紅（CRIMSON）當半透明填色。
const FOOT_PLAYER_EDGE := Color("d6f264")
const FOOT_PLAYER_FILL := Color("9cdb43")
const FOOT_ENEMY_EDGE := Color("e86a73")
const FOOT_ENEMY_FILL := CRIMSON

## 站在地上的側面圖（場外石頭水晶樹）是 BILLBOARD_FIXED_Y：只繞直立軸轉，俯視鏡頭下會被壓成約 57% 高。
## 平塗素材照畫面上該有的比例畫，所以平塗模式把這些圖的 scale.y 乘上這個數拉回來（1 / 0.57 ≈ 1.74）。
const BILLBOARD_HEIGHT_FIX := 1.74

## 草叢三階（GRASS）與最深的一階（GRASS_DEEP）：程式長的草葉、方塊草叢的底座用。
const GRASS := Color("328464")
const GRASS_DARK := Color("23674e")
const GRASS_LIGHT := Color("5daf8d")
const GRASS_DEEP := Color("24523b")

## 四個角色色各自的三階（本色、暗面、亮面），照 SLIME_GREEN／RED／BLUE／YELLOW。
const SLIME_TONES: Array[Array] = [
	[Color("9cdb43"), Color("59c135"), Color("d6f264")],
	[Color("e86a73"), Color("b4202a"), Color("f5a097")],
	[Color("588dbe"), Color("285cc4"), Color("b9bffb")],
	[Color("ffd541"), Color("f9a31b"), Color("fffc40")],
]
