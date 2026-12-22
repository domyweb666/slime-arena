# -*- coding: utf-8 -*-
"""合成連殺音效 assets/audio/streak/streak_1~5.ogg：連殺越多，音越高、層次越多、尾巴越長。

python tools/audio/make_streak_stings.py [--demo 試聽.mp3]      要有 numpy 與 ffmpeg。
全部用公式算出來，沒有用到別人的素材。同樣的程式每次產出一樣的聲音。
"""
import argparse
import os
import subprocess

import numpy as np

RATE = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "audio", "streak")
rng = np.random.default_rng(7)
C4, E4, G4, C5, D5, E5, G5, A5, C6, E6, G6 = 60, 64, 67, 72, 74, 76, 79, 81, 84, 88, 91

# 每一階：長度、[(第幾秒, 音, 幾秒, 音量)]、大鼓 [(秒, 音量)]、鈸 [(秒, 音量, 尾巴)]、亮片 [(秒, 音量)]、整體音量（dB，相對五殺）
LEVELS = [
    (0.50, [(0.00, G4, 0.10, .8), (0.07, C5, 0.30, 1)], [(0.0, .5)], [], [], -5.0),
    (0.65, [(0.00, G4, 0.10, .8), (0.07, C5, 0.10, .9), (0.14, E5, 0.38, 1)], [(0.0, .6), (0.14, .5)], [], [], -3.8),
    (0.90, [(0.00, G4, 0.10, .8), (0.07, C5, 0.10, .9), (0.14, E5, 0.10, .9), (0.21, G5, 0.50, 1), (0.21, C5, 0.50, .5)],
     [(0.0, .7), (0.21, .9)], [(0.21, .35, .25)], [], -2.5),
    (1.30, [(0.00, C5, 0.09, .8), (0.07, E5, 0.09, .9), (0.14, G5, 0.09, .9), (0.21, A5, 0.09, 1), (0.28, C6, 0.80, 1),
            (0.28, G5, 0.80, .6), (0.28, E5, 0.80, .6), (0.28, C4, 0.80, .7)],
     [(0.0, .7), (0.14, .7), (0.28, 1)], [(0.28, .6, .45)], [(0.34, .4)], -1.2),
    (2.10, [(0.00, C5, 0.09, .8), (0.06, E5, 0.09, .9), (0.12, G5, 0.09, .9), (0.18, C6, 0.12, 1),
            (0.32, G5, 0.10, .9), (0.32, C5, 0.10, .7), (0.42, G5, 0.10, .9), (0.42, D5, 0.10, .7),
            (0.54, E6, 1.30, 1), (0.54, C6, 1.30, .8), (0.54, G5, 1.30, .7), (0.54, E5, 1.30, .6), (0.54, C4, 1.30, .8)],
     [(0.0, .8), (0.18, .8), (0.32, .7), (0.42, .8), (0.54, 1.2)], [(0.18, .4, .2), (0.54, .9, .8)], [(0.60, .5), (0.80, .4), (1.0, .3)], 0.0),
]


def brass(midi, seconds, bright):
    """三條稍微走音的鋸齒波疊起來，像電玩號角；高頻先亮後暗。用諧波相加，不會有刺耳的折頻。"""
    t = np.arange(int(RATE * (seconds + 0.12))) / RATE
    base = 440.0 * 2 ** ((midi - 69) / 12)
    left, right = np.zeros_like(t), np.zeros_like(t)
    for cents, pan in ((-9, .2), (0, .5), (9, .8)):
        f = base * 2 ** (cents / 1200)
        voice = np.zeros_like(t)
        for k in range(1, int(min(24, 15000 / f)) + 1):
            voice += np.sin(2 * np.pi * f * k * t + k * cents) / k * np.exp(-k * (0.05 + t * 0.9 / bright))
        left += voice * (1 - pan)
        right += voice * pan
    envelope = np.minimum(t / 0.004, 1) * np.exp(-t * 1.6 / max(seconds, .1)) * np.clip((seconds + 0.12 - t) / 0.12, 0, 1)
    return np.stack([left, right], 1) * envelope[:, None] * 0.5


def drum(level):
    t = np.arange(int(RATE * 0.32)) / RATE
    body = np.sin(2 * np.pi * (52 * t + 7.5 * (1 - np.exp(-t * 28)))) * np.exp(-t * 13)
    click = rng.normal(0, 1, t.size) * np.exp(-t * 240) * 0.25
    return np.repeat(((body + click) * level)[:, None], 2, 1)


def cymbal(level, tail):
    t = np.arange(int(RATE * tail * 3)) / RATE
    noise = rng.normal(0, 1, (t.size, 2))
    noise = np.diff(noise, axis=0, prepend=0)  # 只留高頻
    return noise * (np.exp(-t / tail * 2.4) * np.minimum((t[-1] - t) / 0.05, 1))[:, None] * level * 0.13


def sparkle(level):
    out = np.zeros((int(RATE * 0.6), 2))
    for i, midi in enumerate((C6 + 12, E6 + 12, G6 + 12, C6 + 24)):
        start = int(RATE * 0.045 * i)
        t = np.arange(out.shape[0] - start) / RATE
        tone = np.sin(2 * np.pi * 440 * 2 ** ((midi - 69) / 12) * t) * np.exp(-t * 11) * np.minimum(t / .002, 1)
        out[start:, i % 2] += tone * level * 0.28
        out[start:, 1 - i % 2] += tone * level * 0.12
    return out


def render(index):
    length, notes, drums, cymbals, sparkles, gain = LEVELS[index]
    mix = np.zeros((int(RATE * length), 2))

    def add(at, sound):
        start = int(RATE * at)
        sound = sound[:mix.shape[0] - start]
        mix[start:start + sound.shape[0]] += sound

    for at, midi, seconds, level in notes:
        add(at, brass(midi, seconds, 0.6 + index * 0.25) * level)
    for at, level in drums:
        add(at, drum(level))
    for at, level, tail in cymbals:
        add(at, cymbal(level, tail))
    for at, level in sparkles:
        add(at, sparkle(level))
    fade = int(RATE * 0.06)
    mix[-fade:] *= np.linspace(1, 0, fade)[:, None]
    mix = np.tanh(mix / np.abs(mix).max() * 1.5)  # 稍微壓一下，比較有力
    return mix / np.abs(mix).max() * 0.84 * 10 ** (gain / 20)


def encode(samples, path):
    data = (np.clip(samples, -1, 1) * 32767).astype("<i2").tobytes()
    codec = ["-c:a", "libvorbis", "-q:a", "5"] if path.endswith(".ogg") else ["-q:a", "2"]
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "s16le", "-ar", str(RATE), "-ac", "2", "-i", "-",
                    "-map_metadata", "-1", "-fflags", "+bitexact", *codec, path], input=data, check=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--demo", help="另外輸出一個五階接在一起的試聽檔")
    args = parser.parse_args()
    os.makedirs(OUT, exist_ok=True)
    sounds = [render(i) for i in range(5)]
    for i, sound in enumerate(sounds):
        encode(sound, os.path.join(OUT, "streak_%d.ogg" % (i + 1)))
        rms = 20 * np.log10(np.sqrt(np.mean(sound[:RATE // 2] ** 2)))
        spectrum = np.abs(np.fft.rfft(sound.mean(1)))
        centroid = (spectrum * np.fft.rfftfreq(len(sound), 1 / RATE)).sum() / spectrum.sum()
        print("第 %d 階：%.2f 秒，最大 %.2f，前半秒 %.1f dB，亮度 %.0f Hz" % (i + 1, len(sound) / RATE, np.abs(sound).max(), rms, centroid))
    if args.demo:
        gap = np.zeros((int(RATE * 0.7), 2))
        encode(np.concatenate([part for sound in sounds for part in (sound, gap)]), args.demo)


if __name__ == "__main__":
    main()
