# -*- coding: utf-8 -*-
"""做跳斬的三套音效樣張 assets/audio/slash_sets/<1 厚重｜2 刀劍｜3 震撼>/，每套六個檔，檔名跟 assets/audio/ 的一樣。
多米選了 1 厚重，已搬去 assets/audio/；重跑會再產出三套樣張，要用再自己搬。

python tools/audio/make_slash_sfx.py <Pixel Combat 單檔資料夾>      要有 numpy、scipy 與 ffmpeg。
素材取自 Helton Yan's Pixel Combat（CC BY 4.0，授權頁已標作者）：放慢降音、濾掉尖的、疊起來；
鐵器的餘音、低沉的一震、碎石是用公式合成的。不用任何音高往上滑的聲音（那就是像玩具的原因）。
"""
import glob
import os
import subprocess
import sys

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, resample, sosfilt

RATE = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "audio", "slash_sets")
SOURCE = sys.argv[1]
rng = np.random.default_rng(11)


def src(name, take, pitch=1.0, low=None, high=None):
    """讀一個素材。pitch 小於 1 = 放慢降音；low = 只留這頻率以下；high = 只留這頻率以上。"""
    found = glob.glob(os.path.join(glob.escape(SOURCE), "*%s_HY_PC-%03d.wav" % (name, take)))
    if len(found) != 1:
        sys.exit("素材找不到或不只一個：%s %d" % (name, take))
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", found[0], "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    x = np.frombuffer(raw, "<f4").astype(float)
    x = np.pad(x, (0, 400))
    x = resample(x, int(len(x) / pitch))
    return band(x / max(np.abs(x).max(), 1e-9), low, high)


def band(x, low=None, high=None):
    if low:
        x = sosfilt(butter(3, low, "low", fs=RATE, output="sos"), x)
    if high:
        x = sosfilt(butter(2, high, "high", fs=RATE, output="sos"), x)
    return x


def boom(start, end, seconds):
    """低沉的一震：音高很快往下掉。多疊一層泛音，手機喇叭放不出超低音時也聽得到。"""
    t = np.arange(int(RATE * seconds * 2.5)) / RATE
    freq = end + (start - end) * np.exp(-t / 0.035)
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    x = np.sin(phase) + 0.5 * np.sin(2 * phase) + 0.28 * np.sin(3 * phase)
    return np.tanh(1.6 * x) * np.exp(-t / (seconds * 0.4)) * np.minimum(t / 0.002, 1)


def iron(base, seconds, bright=1.0):
    """大塊鐵器被敲到的餘音：幾個不成比例的音疊在一起，越高的越快消失。"""
    t = np.arange(int(RATE * seconds * 1.6)) / RATE
    x = np.zeros_like(t)
    for ratio, level in ((1, 1), (1.51, .7), (2.32, .8), (3.17, .5), (4.6, .45), (6.3, .3), (8.4, .2)):
        x += level * bright ** (ratio - 1) * np.sin(2 * np.pi * base * ratio * t + rng.uniform(0, 6)) * np.exp(-t * (1.6 + ratio) / seconds)
    return x / np.abs(x).max() * np.minimum(t / 0.001, 1)


def rubble(seconds, grains, low):
    """碎石落地：一顆一顆短短的沙沙聲，前面密後面疏。"""
    x = np.zeros(int(RATE * seconds))
    for _ in range(grains):
        at = int(rng.beta(1.1, 2.6) * (len(x) - 1500))
        size = int(rng.uniform(150, 1300))
        x[at:at + size] += rng.normal(0, 1, size) * np.exp(-np.arange(size) / size * 5) * rng.uniform(.2, 1) * (1 - at / len(x))
    x = band(x, low, 250)
    return x / np.abs(x).max()


def mix(peak, seconds, *layers):
    """layers：(聲音, 音量, 晚幾秒)。疊完壓一下讓它更緊實，尾巴淡掉，最大音量對齊 peak。"""
    x = np.zeros(int(RATE * seconds))
    for sound, level, delay in layers:
        at = int(delay * RATE)
        part = sound[:max(len(x) - at, 0)]
        x[at:at + len(part)] += part * level
    x = np.tanh(1.5 * x / np.abs(x).max())
    fade = int(len(x) * 0.3)
    x[-fade:] *= np.linspace(1, 0, fade) ** 2
    return x / np.abs(x).max() * peak


THUD, SAND, PEBBLES = "EXPLOSION-Thud", "EXPLOSION-Sand Impact", "SKILL IMPACT-Pebbles"
SWEEP, WIND, SLASH = "MOVEMENT-Whoosh Sweep", "MOVEMENT-Wind Sweep Swish", "MELEE-Sword Slash"
STEP, PUNCH, GUT, GORE = "STEP-Boots on Generic Ground 1", "HIT-Strong Punch", "MELEE-Gut Punch", "HIT-Gore Pierce"
ERUPT, BASS = "EXPLOSION-Eruption", "EXPLOSION-Bass Hit"

SETS = {
    # 皮靴、沙地、重物砸地：悶、沉、乾淨。
    "1": {
        "jump": mix(.5, .28, (src(STEP, 5, .6), 1, 0), (src(SAND, 5, .9, 2500), .45, .01), (boom(130, 60, .09), .5, 0)),
        "whoosh": mix(.6, .55, (src(SWEEP, 5, .72, 2600), 1, 0), (src(WIND, 3, .8, 1800), .5, 0)),
        "land": mix(.88, .75, (boom(170, 48, .3), .95, 0), (src(THUD, 5, .85), .7, 0), (src(SAND, 5, .7, 3500), .75, .004), (rubble(.6, 45, 3200), .28, .06)),
        "hit": mix(.72, .36, (src(GUT, 3, .75), 1, 0), (src(GORE, 3, .8, 3000), .55, 0), (boom(210, 80, .1), .5, 0)),
        "heavy_hit": mix(.75, .5, (src(PUNCH, 5, .7), 1, 0), (src(GORE, 5, .65, 2600), .7, .005), (boom(190, 52, .2), .8, 0)),
        "kill": mix(.72, .8, (boom(150, 44, .4), 1, 0), (src(GORE, 1, .6, 2200), .5, 0), (rubble(.6, 25, 2400), .2, .08)),
    },
    # 大鐵劍：聽得到劍身的鐵聲與出鞘般的風切。
    "2": {
        "jump": mix(.5, .3, (src(STEP, 5, .65), 1, 0), (iron(420, .12, .7), .22, .015), (src(SAND, 5, .9, 2500), .35, .01)),
        "whoosh": mix(.6, .5, (src(SWEEP, 3, .8, 4000), 1, 0), (src(SLASH, 5, .55, 5000), .4, .05), (iron(610, .35, .6), .1, .06)),
        "land": mix(.88, .85, (boom(180, 55, .24), .8, 0), (src(THUD, 1, .9), .5, 0), (src(SAND, 5, .75, 4000), .6, .004), (iron(235, .6, .75), .42, .002), (rubble(.55, 35, 3800), .22, .06)),
        "hit": mix(.72, .45, (src(GUT, 3, .8), .9, 0), (iron(380, .28, .8), .4, 0), (src(GORE, 3, .85, 3500), .5, 0)),
        "heavy_hit": mix(.75, .65, (src(PUNCH, 3, .75), 1, 0), (iron(270, .45, .8), .45, 0), (boom(190, 58, .16), .6, 0)),
        "kill": mix(.72, 1.1, (iron(175, .95, .7), .7, 0), (boom(150, 48, .3), .9, 0), (src(GORE, 1, .65, 2500), .4, 0)),
    },
    # 電影感：地面像裂開，餘震拖得比較長。
    "3": {
        "jump": mix(.55, .4, (src(STEP, 5, .5), .9, 0), (boom(150, 50, .16), .8, 0), (src(SAND, 5, .7, 1800), .5, 0)),
        "whoosh": mix(.65, .7, (src(WIND, 5, .62, 1900), 1, 0), (src(SWEEP, 5, .55, 1500), .8, 0)),
        "land": mix(.92, 1.25, (boom(200, 38, .55), 1, 0), (src(ERUPT, 1, .75, 2600), .65, 0), (src(SAND, 5, .55, 3000), .7, .004), (rubble(1.1, 90, 2800), .36, .08)),
        "hit": mix(.75, .5, (src(PUNCH, 5, .7), 1, 0), (src(BASS, 5, .8, 1600), .6, 0), (src(GORE, 3, .7, 2500), .5, 0)),
        "heavy_hit": mix(.8, .75, (src(PUNCH, 5, .55), 1, 0), (boom(180, 42, .35), .9, 0), (src(BASS, 5, .6, 1400), .6, 0)),
        "kill": mix(.78, 1.3, (boom(140, 36, .65), 1, 0), (src(ERUPT, 5, .6, 1500), .6, 0), (rubble(.9, 40, 2000), .2, .1)),
    },
}

for folder, sounds in SETS.items():
    os.makedirs(os.path.join(OUT, folder), exist_ok=True)
    for name, x in sounds.items():
        wavfile.write(os.path.join(OUT, folder, name + ".wav"), RATE, (x * 32767).astype("<i2"))
print("做好了：", os.path.abspath(OUT))
