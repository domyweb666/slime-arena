# 啟動畫面（開 app 到遊戲跑起來之前那一下）：全黑底，中間一枚狗狗徽章。
#
# 徽章原圖是多米給的 tools/art/source/splash_logo.png（透明底），這支只負責縮放、置中、墊黑底。
# 怎麼用：project.godot 的 application/boot_splash/image 指到輸出圖，bg_color 也要是全黑。
#   引擎與 iPhone 的啟動畫面都是「整張縮到放得下、其他地方填底色」，底色一樣就看不出圖的邊界。
#   四周留白是故意的，瀏海與圓角切不到徽章。
# 輸出 assets/flat/splash.png（只有一張，不分畫風）。
# 用法：python tools/art/draw_flat_splash.py
import os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "source", "splash_logo.png")
DST = os.path.join(HERE, "..", "..", "assets", "flat", "splash.png")
W, H = 1920, 1080
LOGO_H = 640


def main():
    logo = Image.open(SRC).convert("RGBA")
    # 原圖外緣有幾乎看不見的雜點，裁邊時不算進去，不然徽章會偏掉
    logo = logo.crop(logo.getchannel("A").point(lambda a: 255 if a > 128 else 0).getbbox())
    # 最外圈黑描邊的半透明像素帶一點黃，墊在黑底上會多一圈淡線，所以沒有幾乎不透明的一律當黑底
    logo.putalpha(logo.getchannel("A").point(lambda a: a if a > 240 else 0))
    flat = Image.new("RGBA", logo.size, (0, 0, 0, 255))
    flat.alpha_composite(logo)
    flat = flat.convert("RGB").resize((round(logo.width * LOGO_H / logo.height), LOGO_H), Image.LANCZOS)
    out = Image.new("RGB", (W, H), (0, 0, 0))
    out.paste(flat, ((W - flat.width) // 2, (H - flat.height) // 2))
    out.save(DST, optimize=True)
    print("寫出 assets/flat/splash.png", flat.size)


if __name__ == "__main__":
    main()
