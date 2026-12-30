"""把 AI 生的音樂與音效原檔（.uiux/回饋-1230/聲音原檔/*.mp3）轉成遊戲用的檔。
用法（在專案根目錄）：python tools/audio/import_ai_audio.py
需要 ffmpeg、ffprobe 在 PATH 上。

音樂（music_menu／battle／boss）→ assets/audio/music/<名字>.ogg
  裁掉頭尾靜音 → 把最後 LOOP_FADE 秒疊到開頭做交叉淡化（檔案尾巴接回檔案開頭是同一段連續的聲音，循環聽不出斷點）
  → 響度拉到 MUSIC_LUFS → 44.1k 立體聲 ogg vorbis q4。
音效（九個）→ assets/audio/<名字>.wav
  裁掉頭尾靜音、頭尾各加一小段淡入淡出 → 平均音量拉到 SFX_MEAN_DB（現有音效的平均），峰值不超過 SFX_PEAK_DB
  → 單聲道 16-bit 44.1k wav（跟現有音效同規格）。
試聽檔放 .uiux/回饋-1230/聲音原檔/試聽/。
"""
import json
import os
import re
import subprocess
import tempfile

SRC = ".uiux/回饋-1230/聲音原檔"
MUSIC_OUT = "assets/audio/music"
SFX_OUT = "assets/audio"
PREVIEW = SRC + "/試聽"
MUSIC = ["menu", "battle", "boss"]
# 試聽檔照這個順序串：歡呼、盾擋、起火、牛衝、滾木、翻牌、錢幣、勝利、倒下。
SFX = ["crowd_cheer", "shield_block", "fire_ignite", "bull_charge", "log_roll", "card_pick", "coin", "win", "lose"]
LOOP_FADE = 1.5
MUSIC_LUFS = -16.0
MUSIC_SILENCE_DB = -45
SFX_SILENCE_DB = -60
# 現有 12 個音效的 mean_volume 平均是 -16.3 dB；新的比較長，壓低一點點。
SFX_MEAN_DB = -17.0
SFX_PEAK_DB = -1.5
PREVIEW_GAP = 0.6
# 原檔到最後一刻都還很大聲的（沒有自然收尾），尾巴淡出拉長。
SFX_FADE_OUT = {"crowd_cheer": 0.35}


def run(args):
    done = subprocess.run(args, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if done.returncode != 0:
        raise SystemExit("失敗：%s\n%s" % (" ".join(args), done.stderr[-2000:]))
    return done.stderr + done.stdout


def ffmpeg(*args):
    return run(["ffmpeg", "-hide_banner", "-nostats", "-y", *args])


def duration(path):
    return float(run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", path]).strip())


def levels(path):
    """回傳（平均 dB、峰值 dB）。峰值用 astats 量：浮點檔超過 0 dB 的部分 volumedetect 看不到。"""
    out = ffmpeg("-i", path, "-af", "astats=measure_perchannel=none:measure_overall=Peak_level,volumedetect", "-f", "null", "-")
    return (float(re.search(r"mean_volume: (-?[\d.]+)", out).group(1)), float(re.search(r"Peak level dB: (-?[\d.]+)", out).group(1)))


def loudness(path):
    """回傳（整首 LUFS、真峰值 dBTP）。"""
    out = ffmpeg("-i", path, "-af", "loudnorm=print_format=json", "-f", "null", "-")
    data = json.loads(out[out.rindex("{"):out.rindex("}") + 1])
    return float(data["input_i"]), float(data["input_tp"])


def trim_filter(threshold_db):
    one = "silenceremove=start_periods=1:start_threshold=%ddB:start_silence=0.01" % threshold_db
    return "%s,areverse,%s,areverse" % (one, one)


def make_music(name, tmp):
    source = "%s/music_%s.mp3" % (SRC, name)
    trimmed = os.path.join(tmp, name + "_trim.wav")
    looped = os.path.join(tmp, name + "_loop.wav")
    ffmpeg("-i", source, "-af", trim_filter(MUSIC_SILENCE_DB), "-c:a", "pcm_f32le", trimmed)
    length = duration(trimmed)
    cut = length - LOOP_FADE
    # 開頭那一段 = 尾巴淡出 + 開頭淡入；後面接中段。檔案結尾（cut）接回檔案開頭（尾巴從 cut 開始）是連續的。
    graph = (
        "[0:a]asplit=3[a][b][c];"
        "[a]atrim=0:%(fade)f,asetpts=PTS-STARTPTS[head];"
        "[b]atrim=%(fade)f:%(cut)f,asetpts=PTS-STARTPTS[mid];"
        "[c]atrim=%(cut)f,asetpts=PTS-STARTPTS[tail];"
        "[tail][head]acrossfade=d=%(fade)f:c1=qsin:c2=qsin[seam];"
        "[seam][mid]concat=n=2:v=0:a=1[out]"
    ) % {"fade": LOOP_FADE, "cut": cut}
    ffmpeg("-i", trimmed, "-filter_complex", graph, "-map", "[out]", "-c:a", "pcm_f32le", looped)
    lufs, peak = loudness(looped)
    gain = min(MUSIC_LUFS - lufs, -1.0 - peak)
    target = "%s/%s.ogg" % (MUSIC_OUT, name)
    ffmpeg("-i", looped, "-af", "volume=%.2fdB" % gain, "-ar", "44100", "-ac", "2", "-c:a", "libvorbis", "-q:a", "4", target)
    ffmpeg("-i", target, "-t", "30", "-af", "afade=t=out:st=28:d=2", "-c:a", "libmp3lame", "-q:a", "3", "%s/音樂_%s_前30秒.mp3" % (PREVIEW, name))
    # 循環接點：最後 8 秒直接接開頭 8 秒，聽接得順不順。
    end = duration(target)
    ffmpeg(
        "-i", target, "-filter_complex",
        "[0:a]asplit=2[a][b];[a]atrim=%f,asetpts=PTS-STARTPTS[x];[b]atrim=0:8,asetpts=PTS-STARTPTS[y];[x][y]concat=n=2:v=0:a=1[out]" % (end - 8.0),
        "-map", "[out]", "-c:a", "libmp3lame", "-q:a", "3", "%s/音樂_%s_循環接點.mp3" % (PREVIEW, name),
    )
    print("音樂 %-7s 原 %.2fs → 裁靜音 %.2fs → 循環 %.2fs，原 %.1f LUFS，增益 %+.1f dB" % (name, duration(source), length, end, lufs, gain))


def make_sfx(name, tmp):
    source = "%s/%s.mp3" % (SRC, name)
    trimmed = os.path.join(tmp, name + "_trim.wav")
    ffmpeg("-i", source, "-ac", "1", "-ar", "44100", "-af", trim_filter(SFX_SILENCE_DB), "-c:a", "pcm_f32le", trimmed)
    length = duration(trimmed)
    mean, peak = levels(trimmed)
    gain = min(SFX_MEAN_DB - mean, SFX_PEAK_DB - peak)
    fade_out = SFX_FADE_OUT.get(name, min(0.04, length * 0.2))
    chain = "volume=%.2fdB,afade=t=in:d=0.003,afade=t=out:st=%f:d=%f" % (gain, length - fade_out, fade_out)
    target = "%s/%s.wav" % (SFX_OUT, name)
    ffmpeg("-i", trimmed, "-af", chain, "-ar", "44100", "-ac", "1", "-c:a", "pcm_s16le", target)
    print("音效 %-12s 原 %.2fs → %.2fs，平均 %.1f、峰值 %.1f dB，增益 %+.1f dB" % (name, duration(source), length, mean, peak, gain))


def make_sfx_preview():
    args = []
    parts = []
    for i, name in enumerate(SFX):
        args += ["-i", "%s/%s.wav" % (SFX_OUT, name)]
        parts.append("[%d:a]apad=pad_dur=%f[p%d]" % (i, PREVIEW_GAP, i))
    graph = ";".join(parts) + ";" + "".join("[p%d]" % i for i in range(len(SFX))) + "concat=n=%d:v=0:a=1[out]" % len(SFX)
    ffmpeg(*args, "-filter_complex", graph, "-map", "[out]", "-c:a", "libmp3lame", "-q:a", "3", "%s/九個音效.mp3" % PREVIEW)


def main():
    os.makedirs(MUSIC_OUT, exist_ok=True)
    os.makedirs(PREVIEW, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        for name in MUSIC:
            make_music(name, tmp)
        for name in SFX:
            make_sfx(name, tmp)
    make_sfx_preview()


if __name__ == "__main__":
    main()
