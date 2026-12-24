# -*- coding: utf-8 -*-
"""搶果凍玩法：切成幾份平行跑全電腦對戰，合併印出摘要。只用標準函式庫。

python tools/jelly_sim.py --matches 100 --seed 1                       跑 100 場印摘要
python tools/jelly_sim.py --matches 100 --set jelly_hit_share=0.4      只在這次改數值（可以重複寫）
python tools/jelly_sim.py --matches 40 --difficulty hard --save a.json  把每場紀錄存起來
python tools/jelly_sim.py --matches 200 --achievements                 另外估每個成就一場裡多常發生（定門檻用）

第 i 場的種子是 seed + i，打法每場隨機分配。跑的時候佔用 .autotest/.godot_lock，每 24 場放開一次讓別人插隊。
"""
import argparse
import json
import os
import statistics
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "ai_train"))
from simlib import GODOT, PROJECT, SECONDS_PER_MATCH, STYLE_NAMES, STYLES, half_width, mean

OUT_DIR = os.path.join(PROJECT, ".autotest")
LOCK = os.path.join(OUT_DIR, ".godot_lock")
MAX_PROCESSES = 4
LOCK_BATCH = 24
CHUNK = 6
LOCK_WAIT = 1800


def acquire_lock():
    os.makedirs(OUT_DIR, exist_ok=True)
    deadline = time.time() + LOCK_WAIT
    while True:
        try:
            os.mkdir(LOCK)
            return
        except FileExistsError:
            if time.time() > deadline:
                raise SystemExit("等不到 %s，確認沒人在用再自己刪掉" % LOCK)
            time.sleep(2)


def run_chunk(seed, count, args):
    name = "jelly_%d_%d" % (os.getpid(), seed)
    path = os.path.join(OUT_DIR, "sim_%s.json" % name)
    command = [
        GODOT, "--headless", "--fixed-fps", "60", "--path", PROJECT, "res://scenes/main/Main.tscn", "--",
        "--mode=jelly", "--sim", "--sim-matches=%d" % count, "--sim-seed=%d" % seed,
        "--sim-difficulty=" + args.difficulty, "--sim-out=" + name,
    ]
    if args.set:
        command.append("--sim-set=" + ",".join(args.set))
    process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    try:
        output, _ = process.communicate(timeout=300 + SECONDS_PER_MATCH * count)
    except subprocess.TimeoutExpired:
        # _console.exe 只是外殼，只砍它的話真正在跑的那個會留著，要連底下的一起砍。
        subprocess.run(["taskkill", "/F", "/T", "/PID", str(process.pid)], capture_output=True)
        raise RuntimeError("模擬超過時間（種子 %d 起 %d 場）" % (seed, count))
    log = output.decode("utf-8", "replace")
    if process.returncode != 0 or not os.path.exists(path):
        raise RuntimeError("模擬失敗（結束代碼 %s）：\n%s" % (process.returncode, log[-3000:]))
    for line in log.splitlines():
        if "SCRIPT ERROR" in line or line.startswith("ERROR") and "[sim]" in line:
            raise RuntimeError("模擬途中有錯誤：%s\n%s" % (line, log[-3000:]))
    with open(path, encoding="utf-8") as f:
        records = json.load(f)["matches"]
    os.remove(path)
    if len(records) != count:
        raise RuntimeError("要 %d 場，只跑出 %d 場" % (count, len(records)))
    return records


def run(args):
    records = []
    for start in range(0, args.matches, LOCK_BATCH):
        batch = min(LOCK_BATCH, args.matches - start)
        jobs = [(args.seed + start + i, min(CHUNK, batch - i)) for i in range(0, batch, CHUNK)]
        acquire_lock()
        try:
            with ThreadPoolExecutor(MAX_PROCESSES) as pool:
                parts = list(pool.map(lambda job: run_chunk(job[0], job[1], args), jobs))
        finally:
            os.rmdir(LOCK)
        records += [record for part in parts for record in part]
        if start + batch < args.matches:
            # 讓在等鎖的人（2 秒看一次）搶得到。
            time.sleep(3)
    return records


def report(records):
    n = len(records)
    jelly = [record["jelly"] for record in records]
    lengths = sorted(record["duration"] for record in records)
    breaks = [j["crown_breaks"] for j in jelly]
    crown_wins = sum(j["win_by"] == "crown" for j in jelly) / n
    eaten = {key: sum(j["eaten"][key] for j in jelly) for key in ("field", "body", "crate")}
    total = max(sum(eaten.values()), 1)
    led = [j for j in jelly if j["half_leader"] >= 0]
    lost = sum(j["half_leader_lost"] for j in led) / max(len(led), 1)
    held = [t for j in jelly for t in j["crown_held_before_break"]]
    finals = [sorted(j["final"], reverse=True) for j in jelly]
    crowns = sum(j["crowns"] for j in jelly)
    long_time = sum(r["long_gap_time_ratio"] * r["duration"] for r in records) / sum(lengths)

    print("場數 %d" % n)
    print("場長：中位數 %.1f 秒（最短 %.1f、四分位 %.1f～%.1f、最長 %.1f）" % (
        statistics.median(lengths), lengths[0], lengths[n // 4], lengths[min(n * 3 // 4, n - 1)], lengths[-1]))
    print("勝法：王冠 %.0f%% ± %.0f、時間到 %.0f%%" % (crown_wins * 100, half_width(crown_wins, n) * 100, (1 - crown_wins) * 100))
    print("王冠：每場戴上 %.2f 次、被打斷 %.2f 次；完全沒被打斷的場 %.0f%%；每頂被打斷的機率 %.0f%%；打斷前撐了 %.1f 秒" % (
        crowns / n, mean(breaks), sum(b == 0 for b in breaks) / n * 100, sum(breaks) / max(crowns, 1) * 100, mean(held)))
    first = sorted(j["first_crown_at"] for j in jelly if j["first_crown_at"] >= 0)
    if first:
        print("第一頂王冠：中位數第 %.0f 秒（%d 場有人戴過）" % (statistics.median(first), len(first)))
    print("領先者換人：每場 %.2f 次（中位數 %g）" % (mean(j["lead_changes"] for j in jelly), statistics.median(j["lead_changes"] for j in jelly)))
    print("半場領先者最後沒贏：%.0f%% ± %.0f（%d 場有唯一領先者）" % (lost * 100, half_width(lost, len(led)) * 100, len(led)))
    print("果凍來源：人身上 %.0f%%、自然長 %.0f%%、箱子 %.0f%%；每場吃掉 %.0f 顆" % (
        eaten["body"] / total * 100, eaten["field"] / total * 100, eaten["crate"] / total * 100, total / n))
    print("沒人被打到：超過 5 秒的時間占 %.1f%%；每場最久平均 %.1f 秒、最長 %.1f 秒" % (
        long_time * 100, mean(r["no_hit_longest_incl_edges"] for r in records), max(r["no_hit_longest_incl_edges"] for r in records)))
    print("最終顆數（第一到第四多）：" + "、".join("%.1f" % mean(f[k] for f in finals) for k in range(len(finals[0]))))
    print("每場命中 %.1f 下（命中率 %.0f%%）、擊殺 %.1f" % (
        mean(r["hit_landings"] for r in records), mean(r["hit_rate"] for r in records) * 100, mean(r["slash_kills"] for r in records)))
    print("技能書：每場撿走 %.1f 本" % mean(r["books_picked"] for r in records))
    rows = [c for r in records for c in r["characters"]]
    parts = []
    for style in STYLES:
        wins = [c["place"] == 1 for c in rows if c["style"] == style]
        if wins:
            parts.append("%s %.0f%%" % (STYLE_NAMES[style], mean(wins) * 100))
    print("打法勝率：" + "、".join(parts) + "（± 約 %.0f）" % (half_width(0.25, n) * 100))


def report_achievements(records):
    """把每場的四隻都當成「自己」，看每個成就一場裡有幾成的人拿得到。門檻跟 scripts/game/achievements.gd 對照著看。"""
    runs = [c["achievement_run"] for r in records for c in r["characters"]]
    n = len(runs)

    def rate(label, test):
        share = sum(1 for run in runs if test(run)) / n
        print("  %-24s %5.1f%%（平均 %s 場一次）" % (label, share * 100, "%.0f" % (1 / share) if share else "∞"))

    def spread(key):
        values = sorted(run[key] for run in runs)
        return "、".join("%g" % round(values[min(int(n * q), n - 1)], 1) for q in (.5, .75, .9, .95, .99)) + "、最高 %g" % round(values[-1], 1)

    print("成就：%d 隻×場（每隻每場拿到的比例）" % n)
    rate("戴上王冠", lambda run: run["crowned"])
    rate("贏", lambda run: run["won"])
    for seconds in (5, 10, 15):
        rate("剩不到 %d 秒才贏" % seconds, lambda run: run["won"] and run["time_left"] < seconds)
        rate("　其中不算時間到", lambda run: run["won"] and 0 < run["time_left"] < seconds)
    for limit in (0, 1, 2, 3):
        rate("被打倒 %d 次以內就贏" % limit, lambda run: run["won"] and run["deaths"] <= limit)
    for goal in (60, 100, 120, 150, 180):
        rate("一場吃 %d 顆" % goal, lambda run: run["eaten"] >= goal)
    for goal in (2, 3):
        rate("一下砸中 %d 隻" % goal, lambda run: run["best_hit"] >= goal)
    rate("打飛的人又撞到別人", lambda run: run["crashes"] >= 1)
    rate("打倒戴王冠的人", lambda run: run["crown_kills"] >= 1)
    for goal in (3, 4, 5):
        rate("連殺 %d" % goal, lambda run: run["best_streak"] >= goal)
    for goal in (15, 20, 30, 35, 40, 45):
        rate("被打倒噴出 %d 顆" % goal, lambda run: run["best_spill"] >= goal)
    for goal in (30, 50, 60, 70, 80, 90):
        rate("被打飛 %d 公尺" % goal, lambda run: run["flight"] >= goal)
    for goal in (3, 5, 8, 10):
        rate("跳 %d 下以上全空" % goal, lambda run: run["slashes"] >= goal and run["hits"] == 0)
    print("  分布（一半、75%、90%、95%、99%、最高）")
    for key, label in (("eaten", "一場吃幾顆"), ("flight", "一場被打飛幾公尺"), ("best_spill", "被打倒噴幾顆"), ("best_streak", "最多連殺"), ("slashes", "一場跳幾下"), ("hits", "一場打中幾下"), ("deaths", "被打倒幾次")):
        print("  %s：%s" % (label, spread(key)))
    print("  平均一場吃 %.0f 顆：1000 顆約 %.0f 場" % (mean(run["eaten"] for run in runs), 1000 / max(mean(run["eaten"] for run in runs), 1)))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--matches", type=int, default=100)
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--difficulty", choices=["easy", "normal", "hard"], default="normal")
    parser.add_argument("--set", action="append", default=[], metavar="名字=數字")
    parser.add_argument("--save", metavar="檔案")
    parser.add_argument("--achievements", action="store_true")
    args = parser.parse_args()
    if args.matches < 1:
        parser.error("--matches 至少 1")
    started = time.time()
    records = run(args)
    if args.save:
        with open(args.save, "w", encoding="utf-8") as f:
            json.dump(records, f, ensure_ascii=False)
    report(records)
    if args.achievements:
        report_achievements(records)
    print("真實耗時 %.0f 秒" % (time.time() - started))


if __name__ == "__main__":
    main()
