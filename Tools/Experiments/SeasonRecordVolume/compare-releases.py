"""Compare record volume on published engines using the same seed and season pairs."""

import json
import math
from pathlib import Path
from statistics import fmean, median
import sys

SEEDS = (64511, 64512, 64513, 64514)
LEADERS = {"passingYards": "yards", "receptions": "catches", "receivingYards": "yards"}
ARMS = ("kick-penalties", "scramble", "run-response")


def load(root, prefix):
    seasons = {}
    for seed in SEEDS:
        paths = list(root.rglob(f"{prefix}-{seed}.jsonl"))
        if len(paths) != 1:
            raise ValueError(f"Expected one {prefix} replay for seed {seed}")
        rows = [json.loads(line) for line in paths[0].read_text().splitlines()]
        if [(row["seed"], row["offset"], row["games"]) for row in rows] != [
            (seed, age, 272) for age in range(16)
        ]:
            raise ValueError(f"Missing or unexpected seasons for {prefix} {seed}")
        for row in rows:
            kicking = row["kicking"]
            for key in ("attempts", "makes"):
                if kicking[key] != sum(band[key] for band in kicking["distances"].values()):
                    raise ValueError(f"Gamebook field-goal totals disagree for {prefix} {seed}")
            seasons[seed, row["offset"]] = row
    return seasons


def leader(row, name):
    return row["leaders"][name]["profile"]["total"]


def describe(seasons):
    rows = list(seasons.values())
    records = {name: sum(row["recordsExceeded"][name] > 0 for row in rows)
               for name in (*LEADERS, "fieldGoals")}
    values = {name: median(leader(row, name)[metric] for row in rows) for name, metric in LEADERS.items()}
    values["fieldGoals"] = median(row["kickingLeader"]["makes"] for row in rows)
    club_games = 2 * sum(row["games"] for row in rows)
    return {
        "seasons": len(rows), "clubGames": club_games,
        "seasonsAboveRecord": records, "medianLeader": values,
        "leaguePassAttemptsPerClubGame": sum(row["passing"]["total"]["opportunities"] for row in rows) / club_games,
        "leagueReceivingTargetsPerClubGame": sum(row["receiving"]["total"]["opportunities"] for row in rows) / club_games,
    }


def paired(before, after):
    if before.keys() != after.keys():
        raise ValueError("The engines must cover identical seeds and season ages")
    result = {}
    for name, metric in LEADERS.items():
        pairs = []
        for key, previous in before.items():
            a, b = leader(previous, name), leader(after[key], name)
            a_rate, b_rate = a[metric] / a["opportunities"], b[metric] / b["opportunities"]
            total = b[metric] - a[metric]
            volume = (b["opportunities"] - a["opportunities"]) * (a_rate + b_rate) / 2
            efficiency = (b_rate - a_rate) * (a["opportunities"] + b["opportunities"]) / 2
            if not math.isclose(volume + efficiency, total, rel_tol=0, abs_tol=1e-9):
                raise ValueError(f"Leader decomposition did not reconcile for {key} {name}")
            pairs.append((total, volume, efficiency))
        result[name] = dict(zip(("leaderChange", "opportunityComponent", "efficiencyComponent"),
                                (fmean(items) for items in zip(*pairs))))
    return result


def report(arms, output):
    overview = {name: describe(arms[name]) for name in ARMS}
    print("# Single-season record volume across published engines\n")
    print("| Engine | Pass attempts per club-game | Targets per club-game | Passing yard records | Reception records | Receiving yard records | Field-goal records |")
    print("| --- | ---: | ---: | ---: | ---: | ---: | ---: |")
    for label, data in overview.items():
        values = data["seasonsAboveRecord"]
        print(f"| {label} | {data['leaguePassAttemptsPerClubGame']:.2f} | "
              f"{data['leagueReceivingTargetsPerClubGame']:.2f} | " +
              " | ".join(str(values[metric]) for metric in (*LEADERS, "fieldGoals")) + " |")
    changes = {}
    for old, new in zip(ARMS, ARMS[1:]):
        changes[new] = paired(arms[old], arms[new])
        print(f"\n## {old} to {new}\n")
        print("| Leader category | Mean change | From opportunities | From production per opportunity |")
        print("| --- | ---: | ---: | ---: |")
        for name, result in changes[new].items():
            print(f"| {name} | " + " | ".join(f"{value:+.2f}" for value in result.values()) + " |")
    output.write_text(json.dumps({"engines": overview, "adjacentPairedLeaderChanges": changes}, indent=2, sort_keys=True) + "\n")


if __name__ == "__main__":
    baseline, recent, output = map(Path, sys.argv[1:])
    report({"kick-penalties": load(baseline, "candidate"),
            **{name: load(recent, name) for name in ARMS[1:]}}, output)
