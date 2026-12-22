# -*- coding: utf-8 -*-
"""平行跑 Godot 全電腦對戰、收結果、算統計。訓練（train.py）與驗收（evaluate.py）共用。只用標準函式庫。

一場寫成 Match(seed, seats)，seats 是四格（格式看 scripts/debug/sim.gd 開頭）。
每個程序跑一串連號種子，所以 run_matches() 自己配種子：第 i 場用 seed0 + i。
"""
import json
import math
import os
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor

GODOT = os.environ.get("GODOT", r"E:\老虎機釣魚\tools\godot\Godot_v4.7.2-stable_win64_console.exe")
PROJECT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
STYLES = ["hunter", "ambusher", "collector", "steady"]
STYLE_NAMES = {"hunter": "獵人", "ambusher": "埋伏", "collector": "搶寶", "steady": "穩健", "rookie": "假新手"}
MAX_PROCESSES = 8
# 每場給的上限秒數（平常約 4～8 秒），超過就當作壞掉。
SECONDS_PER_MATCH = 60
BELOW_NORMAL = 0x00004000 if sys.platform == "win32" else 0

# 像新手的假玩家：瞄準慢、誤差大、很少閃、不太會預判、冷卻好了會愣一下。只是近似，不是真人資料。
ROOKIE = {
    "style": "plain",
    "label": "rookie",
    "params": {
        "aim_time_min": 0.5, "aim_time_max": 1.1, "aim_error": 2.0, "lead_factor": 0.2,
        "dodge_chance": 0.15, "dodge_reaction": 0.4, "bomb_dodge_reaction": 0.4, "hesitation": 0.5,
        "retarget_interval": 2.0,
    },
}


def _run_chunk(job):
    lineups, seed, tag = job
    out_name = "train_%s_%d" % (tag, seed)
    out_path = os.path.join(PROJECT, ".autotest", "sim_%s.json" % out_name)
    if os.path.exists(out_path):
        os.remove(out_path)
    handle, spec_path = tempfile.mkstemp(suffix=".json", prefix="lineup_")
    with os.fdopen(handle, "w", encoding="utf-8") as f:
        json.dump({"matches": lineups}, f)
    command = [
        GODOT, "--headless", "--fixed-fps", "60", "--path", PROJECT, "--",
        "--sim", "--sim-matches=%d" % len(lineups), "--sim-seed=%d" % seed,
        "--sim-profiles=" + spec_path, "--sim-out=" + out_name, "--art=flat", "--scene=old",
        "--mode=classic",  # 打法參數是用原本的 11 殺練的；量搶果凍：SIM_EXTRA_ARGS="--mode=jelly"（後面的蓋過前面的）
    ]
    # 實驗規則（連斬、存兩格）：環境變數 SIM_EXTRA_ARGS="--exp-chain --exp-charges=2" 會原樣接在後面。
    command += os.environ.get("SIM_EXTRA_ARGS", "").split()
    try:
        done = subprocess.run(
            command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            timeout=120 + SECONDS_PER_MATCH * len(lineups), creationflags=BELOW_NORMAL,
        )
    finally:
        os.remove(spec_path)
    log = done.stdout.decode("utf-8", "replace")
    if done.returncode != 0 or not os.path.exists(out_path):
        raise RuntimeError("模擬失敗（結束代碼 %s）：\n%s" % (done.returncode, log[-3000:]))
    # 執行中的程式錯誤不准默默吞掉（結束時引擎收資源的那幾行不算）。
    for line in log.splitlines():
        if "SCRIPT ERROR" in line or "[sim]" in line and line.startswith("ERROR"):
            raise RuntimeError("模擬途中有錯誤：%s\n%s" % (line, log[-3000:]))
    with open(out_path, encoding="utf-8") as f:
        records = json.load(f)["matches"]
    os.remove(out_path)
    if len(records) != len(lineups):
        raise RuntimeError("要 %d 場，只跑出 %d 場" % (len(lineups), len(records)))
    return records


def run_matches(lineups, seed0, tag, processes=MAX_PROCESSES, chunk=None):
    """第 i 場用 lineups[i]、種子 seed0 + i。回傳每場的紀錄，順序跟 lineups 一樣。"""
    os.makedirs(os.path.join(PROJECT, ".autotest"), exist_ok=True)
    processes = min(processes, MAX_PROCESSES)
    # 切小塊輪流領：有人抽到長場也不會讓其他程序空等。
    chunk = chunk or max(6, math.ceil(len(lineups) / (processes * 3)))
    jobs = [(lineups[i:i + chunk], seed0 + i, tag) for i in range(0, len(lineups), chunk)]
    with ThreadPoolExecutor(processes) as pool:
        parts = list(pool.map(_run_chunk, jobs))
    return [record for part in parts for record in part]


def rows(records):
    """每場每隻角色一列，順便帶上那一場的長度與種子。"""
    for record in records:
        for seat, character in enumerate(record["characters"]):
            yield dict(character, seat=seat, duration=record["duration"], seed=record["seed"])


def mean(values):
    values = list(values)
    return sum(values) / len(values) if values else 0.0


def half_width(p, n):
    """比例的 95% 誤差範圍（正負多少）。"""
    return 1.96 * math.sqrt(max(p * (1 - p), 1e-9) / n) if n else 1.0


def describe(records, key="label"):
    """照 key（label 或 style）分組算驗收要看的數字。"""
    groups = {}
    for row in rows(records):
        groups.setdefault(row[key], []).append(row)
    table = {}
    for name, items in groups.items():
        n = len(items)
        total = lambda field: sum(item[field] for item in items)
        wins = sum(item["place"] == 1 for item in items) / n
        alive = max(total("alive_time"), 0.001)
        table[name] = {
            "n": n,
            "win": wins,
            "win_pm": half_width(wins, n),
            "place": mean(item["place"] for item in items),
            "kills": total("kills") / n,
            "deaths": total("deaths") / n,
            "self_deaths": total("self_deaths") / n,
            "grass_share": total("grass_time") / alive,
            "pickups_per_min": total("pickups") / alive * 60,
            "casts_per_min": total("casts") / alive * 60,
            "hits_per_cast": total("victims") / max(total("casts"), 1),
            "low_pick": total("casts_at_low") / max(total("casts_low_available"), 1),
            "low_hits": total("victims_low") / max(total("victims"), 1),
            "center": sum(item["center_distance"] * item["alive_time"] for item in items) / alive,
            "aimed_share": total("aimed_by") / max(total("others_casts"), 1),
            "gang_share": total("gang_time") / max(total("gang_possible_time"), 0.001),
            "gang_longest_mean": mean(item["gang_longest"] for item in items),
            "gang_longest_max": max(item["gang_longest"] for item in items),
            "blocked_longest": max(item["blocked_longest"] for item in items),
            "still_longest": max(item["stuck_longest"] for item in items),
        }
    return table


def match_summary(records):
    durations = sorted(record["duration"] for record in records)
    n = len(records)
    return {
        "n": n,
        "duration_mean": mean(durations),
        "duration_p5": durations[int(n * 0.05)],
        "duration_p95": durations[min(int(n * 0.95), n - 1)],
        "duration_max": durations[-1],
        "aborted": sum(record["aborted"] for record in records),
        "overtime": sum(record["overtime"] for record in records) / n,
        "hit_rate": mean(record["hit_rate"] for record in records),
        "slashes_per_min": mean(record["slashes_per_min"] for record in records),
        "zone_deaths": mean(record["zone_deaths"] for record in records),
        "pit_deaths": mean(record["pit_deaths"] for record in records),
        "longest_no_hit": mean(record["no_hit_longest_incl_edges"] for record in records),
    }


def print_table(table, order=None):
    columns = [
        ("n", "場", "%d"), ("win", "勝率", "%.3f"), ("win_pm", "±", "%.3f"), ("place", "名次", "%.2f"),
        ("kills", "擊殺", "%.2f"), ("deaths", "死", "%.2f"), ("self_deaths", "自死", "%.3f"),
        ("grass_share", "躲草比", "%.3f"), ("pickups_per_min", "撿/分", "%.2f"), ("casts_per_min", "出手/分", "%.1f"),
        ("hits_per_cast", "命中", "%.2f"), ("low_pick", "挑殘血", "%.2f"), ("low_hits", "打殘血", "%.2f"),
        ("center", "離圈心", "%.2f"), ("aimed_share", "被瞄", "%.3f"), ("gang_share", "被圍", "%.3f"),
        ("gang_longest_max", "圍最久", "%.1f"), ("blocked_longest", "走不動", "%.1f"), ("still_longest", "不動", "%.1f"),
    ]
    print("  ".join(["誰".ljust(12)] + [title for _, title, _ in columns]), flush=True)
    for name in order or sorted(table):
        if name in table:
            print("  ".join([name.ljust(12)] + [fmt % table[name][key] for key, _, fmt in columns]), flush=True)


def timed_print(message):
    print("[%s] %s" % (time.strftime("%H:%M:%S"), message), flush=True)
