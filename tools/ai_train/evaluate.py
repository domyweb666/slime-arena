# -*- coding: utf-8 -*-
"""拿沒練過的種子驗收。用法（專案快照裡跑）：

python tools/ai_train/evaluate.py versions --state .autotest/ai_train/state.json --pick 0,5,11 --matches 240
    比訓練的第幾代（四格打法各一，每格隨機用其中一代），看練完有沒有變強、要採用哪一代。
python tools/ai_train/evaluate.py styles --matches 400      四種打法（困難）互打：勝率有沒有一面倒、行為是不是真的不同
python tools/ai_train/evaluate.py levels --matches 200      困難對普通、普通對簡單，各兩格
python tools/ai_train/evaluate.py rookie --matches 200      像新手的假玩家（第一格）對三隻電腦，三個難度各跑一批
python tools/ai_train/evaluate.py baseline --matches 200    四隻沒特色的普通電腦，當一場長度、死法的對照
python tools/ai_train/evaluate.py export --state … --pick 6-11 把第 6～11 代的平均寫成 resources/ai/*.tres
    （一代一代的現役會在最好的附近晃，平均起來比單挑一代穩），再蓋上 BALANCE 裡平衡四種打法用的修正。

加 --save 檔案 會把統計存成 JSON。訓練用 1000000 起的種子，這裡預設 5000000 起，不會重疊。
"""
import argparse
import itertools
import json
import os
import random

import simlib
import train
from simlib import ROOKIE, STYLES, timed_print

LEVELS = ["easy", "normal", "hard"]
# 練完之後手動修的平衡（另外跑幾批小的對戰試出來的）：埋伏那時場上有草可躲、練出來明顯最強，準度與閃避放低；
# 獵人、搶寶、穩健補一點閃避。
BALANCE = {
    "hunter": {"aim_error": 0.9, "dodge_chance": 0.92, "dodge_reaction": 0.19},
    "ambusher": {"aim_error": 1.05, "dodge_chance": 0.75},
    "collector": {"dodge_chance": 0.9},
    "steady": {"aim_error": 0.8, "dodge_chance": 0.9},
}


def load_centers(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)["centers"]


def versions(args, rng):
    centers = load_centers(args.state)
    picks = [int(text) for text in args.pick.split(",")]
    lineups = []
    for i in range(args.matches):
        # 四格的代數盡量平均：輪流從所有組合的洗牌順序拿。
        numbers = [picks[(i + k) % len(picks)] for k in range(4)]
        rng.shuffle(numbers)
        seats = [
            {"style": style, "params": train.to_params(centers[number][style]), "label": "%s@%d" % (style, number)}
            for style, number in zip(STYLES, numbers)
        ]
        rng.shuffle(seats)
        lineups.append(seats)
    records = simlib.run_matches(lineups, args.seed, "eval")
    for number in picks:
        scores = [train.score(row) for row in simlib.rows(records) if row["label"].endswith("@%d" % number)]
        wins = [row["place"] == 1 for row in simlib.rows(records) if row["label"].endswith("@%d" % number)]
        p = simlib.mean(wins)
        timed_print("第 %d 代：%d 場次，平均分數 %.3f，勝率 %.3f ± %.3f" % (number, len(wins), simlib.mean(scores), p, simlib.half_width(p, len(wins))))
    return {"versions": report(records)}


def styles(args, rng):
    orders = list(itertools.permutations(STYLES))
    lineups = [[{"style": style, "difficulty": args.level} for style in orders[i % len(orders)]] for i in range(args.matches)]
    return {"styles_" + args.level: report(simlib.run_matches(lineups, args.seed, "eval"), STYLES)}


def levels(args, rng):
    result = {}
    for step, (strong, weak) in enumerate([("hard", "normal"), ("normal", "easy")]):
        lineups = []
        for i in range(args.matches):
            # 兩格強、兩格弱，打法兩邊各抽兩種（同一場四種打法各一），座位隨機。
            mixed = rng.sample(STYLES, 4)
            seats = [{"style": style, "difficulty": level, "label": level} for style, level in zip(mixed, [strong, strong, weak, weak])]
            rng.shuffle(seats)
            lineups.append(seats)
        records = simlib.run_matches(lineups, args.seed + step * 10000, "eval")
        timed_print("%s 對 %s：" % (strong, weak))
        result["%s_vs_%s" % (strong, weak)] = report(records, [strong, weak])
    return result


def rookie(args, rng):
    result = {}
    tuning = json.loads(args.tuning) if args.tuning else {}
    for step, level in enumerate(args.levels.split(",")):
        lineups = [
            [ROOKIE] + [dict({"style": style, "difficulty": level}, **({"tuning": tuning[level]} if level in tuning else {})) for style in rng.sample(STYLES, 3)]
            for _ in range(args.matches)
        ]
        records = simlib.run_matches(lineups, args.seed + step * 10000, "eval")
        places = [row["place"] for row in simlib.rows(records) if row["label"] == "rookie"]
        timed_print("假新手在 %s：各名次的比例 %s" % (level, "、".join("第%d名 %.3f" % (k, places.count(k) / len(places)) for k in range(1, 5))))
        result["rookie_" + level] = report(records, ["rookie"] + STYLES)
        result["rookie_" + level]["places"] = [places.count(k) / len(places) for k in range(1, 5)]
    return result


def baseline(args, rng):
    return {"baseline": report(simlib.run_matches([[{"style": "plain"}] * 4] * args.matches, args.seed, "eval"))}


def report(records, order=None):
    table, summary = simlib.describe(records), simlib.match_summary(records)
    simlib.print_table(table, order)
    print("  整場：" + "、".join("%s %.3f" % item for item in summary.items()), flush=True)
    return {"table": table, "summary": summary}


def export(args, rng):
    centers = load_centers(args.state)
    first, last = [int(text) for text in args.pick.split("-")]
    chosen = centers[first:last + 1]
    for style in STYLES:
        genes = {key: simlib.mean(center[style][key] for center in chosen) for key in chosen[0][style]}
        params = dict(train.to_params(genes), **BALANCE[style])
        lines = [
            '[gd_resource type="Resource" script_class="AIProfile" load_steps=2 format=3]', "",
            '[ext_resource type="Script" path="res://resources/ai_profile.gd" id="1_profile"]', "",
            "[resource]", 'script = ExtResource("1_profile")', "style = %d" % STYLES.index(style),
        ]
        lines += ["%s = %s" % (key, float(value)) for key, value in params.items()]
        path = os.path.join(simlib.PROJECT, "resources", "ai", style + ".tres")
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write("\n".join(lines) + "\n")
        timed_print("第 %d～%d 代的平均寫到 %s" % (first, last, path))
    return {}


def main():
    jobs = {"versions": versions, "styles": styles, "levels": levels, "rookie": rookie, "baseline": baseline, "export": export}
    parser = argparse.ArgumentParser()
    parser.add_argument("job", choices=jobs)
    parser.add_argument("--matches", type=int, default=200)
    parser.add_argument("--seed", type=int, default=5_000_000)
    parser.add_argument("--state")
    parser.add_argument("--pick")
    parser.add_argument("--level", default="hard", choices=LEVELS)
    parser.add_argument("--levels", default="easy,normal,hard")
    parser.add_argument("--tuning", help='試難度表用，JSON：{"easy": {"dodge_scale": 0.2}}')
    parser.add_argument("--save")
    args = parser.parse_args()
    result = jobs[args.job](args, random.Random(args.seed))
    if args.save:
        with open(args.save, "w", encoding="utf-8") as f:
            json.dump(result, f, ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
