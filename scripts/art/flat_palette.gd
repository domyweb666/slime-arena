class_name FlatPalette
extends RefCounted
## 第三版平塗畫風在遊戲程式裡用到的顏色（與幾個多處共用的平塗數值），全部放這裡，別的檔案不要自己另寫一份。
## 數值照 tools/art/flat_palette.py（畫素材用的色票），規格在 docs/畫風規格-第三版.md。
## 兩邊要一起改。shader 裡的描邊色（outline_flat.gdshader）因為 shader 讀不到這裡，另外寫在 uniform 預設值。
## 只在 Art.is_flat() 時用；卡通模式的顏色照各檔原本的常數。

const INK := Color("2D1F25")
const CREAM := Color("FFF2DC")
## 牆的亮面（WALL[2]）：角落柱子的頂面；跳斬瞄準的弧線與落點圈在冷卻中（放不出來）也用它（放得出來是 CREAM）。
const WALL_LIGHT := Color("D8C19B")
## 草叢前排草葉的草綠（GRASS_BLOCK[0]，名字沿用第四版草方塊的配色）：草叢被壓平時噴的碎草（兩種畫風共用，草叢兩種畫風同一套圖）。
const GRASS_BLOCK := Color("3E9A5E")
## 牆的本色（WALL[0]）：木箱碎掉噴的木屑（木箱兩種畫風同一套圖）。
const WALL := Color("C2A781")
## 各組的本色（技能書、道具、地上的圈用）。
const AMBER := Color("F5A13B")
const PURPLE := Color("9C6BE0")
const TEAL := Color("3E9BC2")
const CRIMSON := Color("C23B52")
const PINK := Color("E36AAE")
## 戰鬥特效的紅（FX_RED[0]）：擊殺的地上紅圈、爆開放射線。比小紅、深紅都更飽和，場景色都壓低，特效靠它跳出來。
const FX_RED := Color("FF4B3E")
## 腳下的圈（SlimeVisual 畫）：只用角色色既有的色階，不另加新色。
## 自己：玩家綠的亮面當邊、本色當半透明填色。敵人：小紅本色當邊、深紅（CRIMSON）當半透明填色。
const FOOT_PLAYER_EDGE := Color("B4F2B0")
const FOOT_PLAYER_FILL := Color("5CDB75")
const FOOT_ENEMY_EDGE := Color("F56166")
const FOOT_ENEMY_FILL := CRIMSON

## 站在地上的側面圖（場外石頭水晶樹）是 BILLBOARD_FIXED_Y：只繞直立軸轉，俯視鏡頭下會被壓成約 57% 高。
## 平塗素材照畫面上該有的比例畫，所以平塗模式把這些圖的 scale.y 乘上這個數拉回來（1 / 0.57 ≈ 1.74）。
const BILLBOARD_HEIGHT_FIX := 1.74

## 四個角色色各自的三階（本色、暗面、亮面），照 SLIME_GREEN／RED／BLUE／YELLOW。
const SLIME_TONES: Array[Array] = [
	[Color("5CDB75"), Color("2E9E5B"), Color("B4F2B0")],
	[Color("F56166"), Color("B8384F"), Color("FFB3AE")],
	[Color("5C9EFA"), Color("3461C4"), Color("B5D6FF")],
	[Color("FACC47"), Color("D68A22"), Color("FFECA3")],
]
