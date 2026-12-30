# 做按鈕的點擊聲 assets/audio/ui_click.wav：一下短短的木頭敲擊（約 0.07 秒），單聲道 16-bit 44.1k，跟其他音效同一個格式。
# 原本的音效包裡沒有像點擊的聲音，所以用程式合成。只用 Python 內建的東西。
# 用法（在專案根目錄）：python tools/audio/make_ui_click.py
import math
import pathlib
import random
import struct
import wave

RATE = 44100
LENGTH = 0.07
PEAK = 0.62
# 兩個很快就停的音（頻率、音量、多快停）疊起來像敲木頭；最前面一點點雜音是敲下去那一瞬間。
TONES = [(880.0, 1.0, 70.0), (1960.0, 0.55, 120.0), (3300.0, 0.2, 200.0)]
NOISE_LEVEL = 0.35
NOISE_DECAY = 900.0
ATTACK = 0.0015
OUT = pathlib.Path(__file__).resolve().parents[2] / "assets/audio/ui_click.wav"


def main() -> None:
    rng = random.Random(7)
    samples = []
    for i in range(int(RATE * LENGTH)):
        t = i / RATE
        value = sum(level * math.sin(math.tau * hz * t) * math.exp(-decay * t) for hz, level, decay in TONES)
        value += NOISE_LEVEL * rng.uniform(-1.0, 1.0) * math.exp(-NOISE_DECAY * t)
        value *= min(t / ATTACK, 1.0)
        samples.append(value)
    # 尾巴收到 0，才不會啪一聲。
    fade = int(RATE * 0.01)
    for i in range(fade):
        samples[-1 - i] *= i / fade
    top = max(abs(value) for value in samples)
    frames = b"".join(struct.pack("<h", round(value / top * PEAK * 32767)) for value in samples)
    with wave.open(str(OUT), "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(frames)
    print(f"寫出 {OUT.name}：{len(samples) / RATE:.3f} 秒")


if __name__ == "__main__":
    main()
