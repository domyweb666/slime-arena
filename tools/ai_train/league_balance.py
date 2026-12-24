# -*- coding: utf-8 -*-
"""量聯賽四個場地：一場幾秒、怎麼結束、代打玩家拿第一的機率、普攻與跳斬的擊殺比例、有沒有圍著玩家打。
在專案的另一份副本裡跑（含 .godot），才不會跟別人改到一半的程式混在一起。

python tools/ai_train/league_balance.py --venues pit,wood,stone,rome --matches 60
    --proxy rookie             代打玩家換成第一次玩的人
    --override 試.json          試數字不動檔案，格式看 scripts/debug/sim.gd 開頭（全部場地都套）
    --kit hp,hp,hp             代打玩家固定帶這幾張卡、裝備，比哪張卡強（none = 都不帶）
    --cards                    另外列每張卡、每件裝備在手上時的勝率（場數要多才看得出來）
"""
import argparse
import collections
import json
import os
import subprocess
import time
import uuid
from concurrent.futures import ThreadPoolExecutor

from simlib import BELOW_NORMAL, GODOT, PROJECT, half_width, mean

SECONDS_PER_MATCH = 90


def run_chunk(venue, count, seed, args):
    # 名字每次都不一樣：同一串種子拿來比不同卡片時，結果檔才不會互相蓋掉。
    out_name = "league_" + uuid.uuid4().hex
    out_path = os.path.join(PROJECT, ".autotest", "sim_%s.json" % out_name)
    command = [
        GODOT, "--headless", "--fixed-fps", "60", "--path", PROJECT, "res://scenes/main/Main.tscn", "--", "--sim",
        "--sim-matches=%d" % count, "--sim-seed=%d" % seed, "--sim-venue=" + venue, "--sim-proxy=" + args.proxy, "--sim-out=" + out_name,
    ]
    if args.kit:
        command.append("--sim-kit=" + args.kit)
    if args.override:
        command.append("--sim-override=" + os.path.abspath(args.override))
    done = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=120 + SECONDS_PER_MATCH * count, creationflags=BELOW_NORMAL)
    log = done.stdout.decode("utf-8", "replace")
    problems = [line for line in log.splitlines() if "SCRIPT ERROR" in line or line.startswith("ERROR: [sim]")]
    if done.returncode != 0 or problems or not os.path.exists(out_path):
        raise RuntimeError("模擬失敗（結束代碼 %s）：%s\n%s" % (done.returncode, problems[:3], log[-2500:]))
    with open(out_path, encoding="utf-8") as f:
        records = json.load(f)["matches"]
    os.remove(out_path)
    return records


def summarize(records):
    n = len(records)
    durations = sorted(record["duration"] for record in records)
    ends = collections.Counter(record["ended_by"] for record in records)
    proxy = [record["characters"][0] for record in records]
    win = mean(row["place"] == 1 for row in proxy)
    kills = sum(record["kills_total"] for record in records)
    return {
        "場": n, "秒": mean(durations), "秒p10": durations[n // 10], "秒p90": durations[n * 9 // 10],
        "殺滿": ends["kills"] / n, "剩一人": ends["last_one"] / n, "時間到": ends["time_up"] / n, "突然死亡": ends["sudden_death"] / n,
        "代打勝率": win, "±": half_width(win, n), "代打名次": mean(row["place"] for row in proxy),
        "代打殺": mean(row["kills"] for row in proxy), "代打死": mean(row["deaths"] for row in proxy),
        "冠軍殺": mean(max(row["kills"] for row in record["characters"]) for record in records),
        "跳斬佔擊殺": 1.0 - sum(record["melee_kills"] for record in records) / max(kills, 1),
        "每人每分揮劍": mean(record["melee_swings"] / max(sum(row["alive_time"] for row in record["characters"]), 0.001) * 60 for record in records),
        "每人每分跳斬": mean(sum(row["casts"] for row in record["characters"]) / max(sum(row["alive_time"] for row in record["characters"]), 0.001) * 60 for record in records),
        "自死/場": mean(sum(row["self_deaths"] for row in record["characters"]) for record in records),
        "盯代打": mean(row["watched_mean"] for row in proxy), "盯最多": max(row["watched_max"] for row in proxy),
        "最擠一團": mean(record["clump_mean"] for record in records), "走不動": max(row["blocked_longest"] for record in records for row in record["characters"]),
    }


def print_elites(records):
    """菁英與一般對手的第一名機率、每場被打倒幾次；每招出幾次、打中率、一次平均傷害。"""
    n = len(records)
    rows = collections.defaultdict(list)
    moves = collections.defaultdict(collections.Counter)
    for record in records:
        for row in record["characters"][1:]:
            rows[row["elite"] or "一般"].append(row)
        for name, move in record["moves"].items():
            moves[name].update(move)
    for name, group in rows.items():
        text = "  %s：第一 %.2f　倒下 %.1f" % (name, mean(row["place"] == 1 for row in group), mean(row["deaths"] for row in group))
        if moves[name]["casts"]:
            move = moves[name]
            text += "　每場出招 %.1f　打中率 %.2f　一次傷害 %.0f" % (move["casts"] / n, move["hits"] / move["casts"], move["damage"] / move["casts"])
        print(text, flush=True)


def print_cards(records):
    base = mean(record["characters"][0]["place"] == 1 for record in records)
    held = collections.defaultdict(list)
    for record in records:
        for name in set(record["cards"]) | set(record["gear"]):
            held[name].append(record["characters"][0]["place"] == 1)
    print("  全部 %.2f；" % base + "、".join("%s %.2f±%.2f(%d)" % (name, mean(wins), half_width(mean(wins), len(wins)), len(wins)) for name, wins in sorted(held.items(), key=lambda item: -mean(item[1]))))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--venues", default="pit,wood,stone,rome")
    parser.add_argument("--matches", type=int, default=48)
    parser.add_argument("--seed", type=int, default=7_000_000)
    parser.add_argument("--proxy", default="middle")
    parser.add_argument("--override")
    parser.add_argument("--kit")
    parser.add_argument("--cards", action="store_true")
    parser.add_argument("--processes", type=int, default=8)
    parser.add_argument("--chunk", type=int, default=6)
    parser.add_argument("--save")
    args = parser.parse_args()
    os.makedirs(os.path.join(PROJECT, ".autotest"), exist_ok=True)
    started = time.time()
    results = {}
    with ThreadPoolExecutor(args.processes) as pool:
        # 人多的先跑，最後才不會剩幾個程序在等。
        jobs = {
            venue: [pool.submit(run_chunk, venue, min(args.chunk, args.matches - i), args.seed + i, args) for i in range(0, args.matches, args.chunk)]
            for venue in reversed(args.venues.split(","))
        }
        for venue in args.venues.split(","):
            records = [record for job in jobs[venue] for record in job.result()]
            results[venue] = summarize(records)
            print(venue + "  " + "  ".join("%s %s" % (key, "%.2f" % value if isinstance(value, float) else value) for key, value in results[venue].items()), flush=True)
            print_elites(records)
            if args.cards:
                print_cards(records)
    print("共 %.0f 秒" % (time.time() - started))
    if args.save:
        with open(args.save, "w", encoding="utf-8") as f:
            json.dump(results, f, ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
