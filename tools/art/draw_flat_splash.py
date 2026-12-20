# 啟動畫面（開 app 到遊戲跑起來之前那一下）：深藍底，中間一隻拿劍的綠史萊姆，跟 App 圖示同一個角色。
#
# 怎麼用：project.godot 的 application/boot_splash/image 指到這張，bg_color 跟這裡的 BG 同色（場外水域的深藍）。
#   引擎與 iPhone 的啟動畫面都是「整張縮到放得下、其他地方填底色」，底色一樣就看不出圖的邊界。
#   左右、上下留白是故意的，瀏海與圓角切不到角色。
# 輸出 assets/flat/splash.png（只有一張，不分畫風）。
# 用法：python tools/art/draw_flat_splash.py
import os

from draw_flat_ui import (INK, OUT as OUT_DIR, SLIME_GREEN, STROKE, STROKE_THIN, Canvas, CREAM, blob_mask, cel, circle, draw_blob,
                          draw_face, ellipse, outlined, paint_sword, poly, sword_parts)
from flat_palette import OUT as WATER

BG, SHADOW = WATER
W, H = 1920, 1080
# 1080 高縮到手機 720 高的畫面，1 螢幕像素約 1.5 貼圖像素；角色放大畫，描邊跟著粗一點。
K = 3.2


def main():
    stroke, thin = STROKE * K, STROKE_THIN * K
    cv = Canvas(W, H, BG)
    r = 190
    cx, bottom = 930, 730
    top_k, bot_k = 1.05, 0.42
    top = bottom - (top_k + bot_k) * r
    # 影子：場外水域的暗部，硬邊
    cv.paint(ellipse(cx + 18, bottom + 8, r * 1.2, r * 0.28), SHADOW)
    arc = circle(cx + 65, bottom - 142, 250) - circle(cx + 30, bottom - 100, 244)
    arc = (arc & poly([(cx - 202, 300), (cx + 303, 300), (cx + 303, bottom - 243), (cx - 202, bottom - 243)])).rounded(4)
    outlined(cv, arc, INK, stroke)
    cv.paint(arc, CREAM)
    sil = blob_mask(cx, bottom, r, top_k, bot_k)
    draw_blob(cv, sil, cx, top, r, SLIME_GREEN, stroke)
    draw_face(cv, cx + 15, top + 0.6 * r, 0.33 * r, "normal", thin * 1.5, thin * 1.25)
    hx, hy = cx + 178, bottom - 136
    paint_sword(cv, sword_parts(hx, hy, 40, 196, 48, -24), stroke, thin, 8)
    hand = ellipse(hx - 11, hy + 18, 37, 30, -20)
    outlined(cv, hand, INK, stroke)
    cel(cv, hand, SLIME_GREEN[0], SLIME_GREEN[1], SLIME_GREEN[2], 8, 6)
    path = os.path.join(OUT_DIR, "splash.png")
    cv.image().quantize(64).save(path, optimize=True)
    print("寫出 assets/flat/splash.png")


if __name__ == "__main__":
    main()
