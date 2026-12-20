# -*- coding: utf-8 -*-
"""讓四種打法的電腦互打，一代一代把參數練強（演化式搜尋，不用神經網路）。

一代怎麼跑：
1. 每種打法以現役參數為中心，生出幾份小幅變動（一正一反成對），現役自己也下場，共 --children 份。
2. 排對戰：一場四格、四種打法各一；其中三格是這一代的參賽者，第四格從「前幾代留下的版本」抽（避免只會剋自己人）。
   座位隨機輪換，每一代用全新的種子。
3. 分數看名次、擊殺減死亡，自己弄死自己倒扣（score()）。贏的前幾名加權平均成新的現役，變動幅度慢慢縮小。
跑完寫 <out>/state.json（每一代的現役參數）。要不要採用由 evaluate.py 拿沒練過的種子決定。

用法（專案快照裡跑）：python tools/ai_train/train.py --generations 10 --games 24 --out .autotest/ai_train
同一個 --out 再跑會從上次停的地方接著練。
"""
import argparse
import json
import os
import random

import simlib
from simlib import STYLES, timed_print

# 每種打法搜尋哪些參數、範圍多大。反應 0.18 秒、瞄準 0.2 秒是下限，再快不像人。
# 打法的特色寫死在範圍裡（獵人一定重視殘血、穩健一定守圈心……），練再久也不會四種練成同一種。
COMMON = {
    "aim_time_min": (0.2, 0.45), "aim_span": (0.0, 0.4), "aim_error": (0.3, 1.4), "lead_factor": (0.0, 1.0),
    "attack_range_ratio": (0.45, 1.0), "dodge_chance": (0.3, 0.95), "dodge_reaction": (0.18, 0.3),
    "retarget_interval": (0.3, 2.5), "keep_distance_ratio": (0.4, 1.5), "strafe_time": (0.4, 3.5),
    "punish_weight": (0.0, 8.0),
}
SPECIAL = {
    "hunter": {"low_hp_weight": (9.0, 20.0), "pickup_seek": (1.0, 5.0), "engage_patience": (0.0, 1.0)},
    "ambusher": {
        "low_hp_weight": (0.0, 5.0), "pickup_seek": (1.0, 5.0), "engage_patience": (0.0, 1.0),
        "ambush_patience": (4.0, 10.0), "ambush_rest": (1.0, 6.0),
    },
    "collector": {
        "low_hp_weight": (0.0, 5.0), "pickup_seek": (16.0, 24.0), "engage_patience": (0.0, 1.0),
        "loot_fight_range": (1.5, 5.0),
    },
    "steady": {
        "low_hp_weight": (0.0, 5.0), "pickup_seek": (1.0, 4.0), "engage_patience": (1.2, 4.0),
        "home_radius": (1.2, 3.2),
    },
}
START = {
    "aim_time_min": 0.25, "aim_span": 0.2, "aim_error": 0.8, "lead_factor": 0.6, "attack_range_ratio": 0.85,
    "dodge_chance": 0.7, "dodge_reaction": 0.2, "retarget_interval": 1.2, "keep_distance_ratio": 1.0,
    "strafe_time": 2.0, "punish_weight": 2.0, "low_hp_weight": 2.0, "engage_patience": 0.2,
}
START_SPECIAL = {
    "hunter": {"low_hp_weight": 12.0, "pickup_seek": 4.0},
    "ambusher": {"pickup_seek": 3.0, "ambush_patience": 7.0, "ambush_rest": 4.0},
    "collector": {"pickup_seek": 20.0, "loot_fight_range": 3.5},
    "steady": {"pickup_seek": 3.0, "engage_patience": 2.2, "home_radius": 2.5, "punish_weight": 4.0},
}
WINNER_WEIGHTS = [0.4, 0.3, 0.2, 0.1]
SIGMA_START, SIGMA_DECAY, SIGMA_MIN = 0.16, 0.93, 0.06
PLACE_POINTS = {1: 1.0, 2: 0.45, 3: 0.15, 4: 0.0}
TRAIN_SEED = 1_000_000


def space(style):
    return dict(COMMON, **SPECIAL[style])


def start(style):
    return dict(START, **START_SPECIAL[style])


def to_params(genes):
    """搜尋用的數字換成 AIProfile 的參數（aim_span 換成 aim_time_max）。"""
    params = {key: round(value, 4) for key, value in genes.items() if key != "aim_span"}
    params["aim_time_max"] = round(params["aim_time_min"] + genes["aim_span"], 4)
    return params


def score(row):
    return PLACE_POINTS[row["place"]] + 0.03 * (row["kills"] - row["deaths"]) - 0.15 * row["self_deaths"]


def spread(style, center, sigma, count, rng):
    """現役自己＋一正一反成對的變動，共 count 份。"""
    bounds = space(style)
    family = [dict(center)]
    while len(family) < count:
        step = {key: rng.gauss(0, sigma) * (high - low) for key, (low, high) in bounds.items()}
        for sign in (1, -1):
            family.append({key: min(max(center[key] + sign * step[key], low), high) for key, (low, high) in bounds.items()})
    return family[:count]


def play(families, archive, games, seed0, rng):
    """每份參賽者各打 games 場，回傳 {打法: [每份的平均分數]} 與對戰紀錄。"""
    queues = {}
    for style in STYLES:
        queue = [index for index in range(len(families[style])) for _ in range(games)]
        rng.shuffle(queue)
        queues[style] = queue
    lineups = []
    turn = 0
    while any(queues.values()):
        # 輪流讓一種打法由舊版本上場；快排完時哪種已經沒人了就由那種補舊版本。
        resting = STYLES[turn % 4]
        turn += 1
        seats = []
        for style in STYLES:
            if queues[style] and style != resting:
                index = queues[style].pop()
                seats.append({"style": style, "params": to_params(families[style][index]), "label": "%s#%d" % (style, index)})
            else:
                seats.append({"style": style, "params": to_params(rng.choice(archive)[style]), "label": "old"})
        rng.shuffle(seats)
        if any(seat["label"] != "old" for seat in seats):
            lineups.append(seats)
    records = simlib.run_matches(lineups, seed0, "gen")
    sums = {style: [[] for _ in families[style]] for style in STYLES}
    for row in simlib.rows(records):
        if row["label"] != "old":
            style, index = row["label"].split("#")
            sums[style][int(index)].append(score(row))
    return {style: [simlib.mean(scores) for scores in sums[style]] for style in STYLES}, records


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--generations", type=int, default=10)
    parser.add_argument("--children", type=int, default=8)
    parser.add_argument("--games", type=int, default=24)
    parser.add_argument("--out", required=True)
    args = parser.parse_args()
    os.makedirs(args.out, exist_ok=True)
    state_path = os.path.join(args.out, "state.json")
    if os.path.exists(state_path):
        with open(state_path, encoding="utf-8") as f:
            state = json.load(f)
        timed_print("接著練：已經有 %d 代" % (len(state["centers"]) - 1))
    else:
        state = {"centers": [{style: start(style) for style in STYLES}], "next_seed": TRAIN_SEED, "log": []}
    for _ in range(args.generations):
        number = len(state["centers"])
        rng = random.Random(TRAIN_SEED + number)
        sigma = max(SIGMA_START * SIGMA_DECAY ** (number - 1), SIGMA_MIN)
        center = state["centers"][-1]
        families = {style: spread(style, center[style], sigma, args.children, rng) for style in STYLES}
        scores, records = play(families, state["centers"], args.games, state["next_seed"], rng)
        new_center = {}
        for style in STYLES:
            ranked = sorted(range(args.children), key=lambda index: -scores[style][index])
            winners = [families[style][index] for index in ranked[:len(WINNER_WEIGHTS)]]
            new_center[style] = {
                key: sum(weight * winner[key] for weight, winner in zip(WINNER_WEIGHTS, winners))
                for key in space(style)
            }
        state["centers"].append(new_center)
        state["next_seed"] += len(records) + 100
        old = [row for row in simlib.rows(records) if row["label"] == "old"]
        entry = {
            "generation": number, "matches": len(records), "scores": scores,
            "old_score": simlib.mean(score(row) for row in old),
            "new_score": simlib.mean(score(row) for row in simlib.rows(records) if row["label"] != "old"),
            "duration": simlib.match_summary(records)["duration_mean"],
        }
        state["log"].append(entry)
        with open(state_path, "w", encoding="utf-8") as f:
            json.dump(state, f, ensure_ascii=False, indent=1)
        timed_print("第 %d 代：%d 場，這代平均 %.3f、舊版本平均 %.3f，一場 %.0f 秒；各打法現役分數 %s" % (
            number, len(records), entry["new_score"], entry["old_score"], entry["duration"],
            "、".join("%s %.2f（最好 %.2f）" % (simlib.STYLE_NAMES[s], scores[s][0], max(scores[s])) for s in STYLES),
        ))


if __name__ == "__main__":
    main()
