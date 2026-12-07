import json
from pathlib import Path
import statistics
import sys

SEEDS = (64511, 64512, 64513, 64514)
CATEGORIES = ("passingYards", "receptions", "receivingYards", "fieldGoals")
BANDS = ("under40", "40-49", "50-59", "60plus")


def load(root, arm):
    result = {}
    for seed in SEEDS:
        matches = list(root.rglob(f"{arm}-{seed}.jsonl"))
        if len(matches) != 1:
            raise ValueError(f"Expected one complete record file for {arm} {seed}, found {matches}")
        rows = [json.loads(line) for line in matches[0].read_text().splitlines()]
        if [(row["seed"], row["offset"], row["games"]) for row in rows] != [
            (seed, offset, 272) for offset in range(16)
        ]:
            raise ValueError(f"Missing or malformed season in {arm} {seed}")
        for row in rows:
            kicking = row["kicking"]
            if sum(band["attempts"] for band in kicking["distances"].values()) != kicking["attempts"]:
                raise ValueError("The distance attempts do not tie to the season")
            if sum(band["makes"] for band in kicking["distances"].values()) != kicking["makes"]:
                raise ValueError("The distance makes do not tie to the season")
        result[seed] = rows
    return result


def results(arms):
    for arm, by_seed in arms.items():
        games = [season for seasons in by_seed.values() for season in seasons]
        season_counts = {seed: {stat: sum(row["recordsExceeded"][stat] > 0 for row in rows)
                                for stat in CATEGORIES} for seed, rows in by_seed.items()}
        attempts = sum(row["kicking"]["attempts"] for row in games)
        makes = sum(row["kicking"]["makes"] for row in games)
        flags = {key: sum(row["kicking"][key] for row in games) for key in (
            "fieldGoalFalseStarts", "fieldGoalNeutralZoneInfractions", "extraPointFlags",
            "immediateRekicks", "immediateMakeAfterFlag",
        )}
        num_flags = flags["fieldGoalFalseStarts"] + flags["fieldGoalNeutralZoneInfractions"]
        if (arm == "candidate") != (num_flags > 0):
            raise ValueError(f"Field-goal snap-flag build did not match arm {arm}")
        print(json.dumps({
            "arm": arm,
            "seasons": len(games),
            "games": sum(row["games"] for row in games),
            "record_crossings": {stat: sum(row[stat] for row in season_counts.values()) for stat in CATEGORIES},
            "record_crossings_by_seed": season_counts,
            "kick_leader_median_makes": statistics.median(row["kickingLeader"]["makes"] for row in games),
            "kick_leader_max_makes": max(row["kickingLeader"]["makes"] for row in games),
            "record_kicker_median_attempts": statistics.median(
                [row["kickingLeader"]["attempts"] for row in games if row["recordsExceeded"]["fieldGoals"] > 0]
            ) if any(row["recordsExceeded"]["fieldGoals"] > 0 for row in games) else None,
            "field_goal_attempts": attempts,
            "field_goals_made": makes,
            "snap_flags": flags,
            "distance": {band: {key: sum(row["kicking"]["distances"].get(band, {}).get(key, 0) for row in games)
                                for key in ("attempts", "makes")} for band in BANDS},
        }, sort_keys=True))


if __name__ == "__main__":
    root = Path(sys.argv[1])
    results({arm: load(root, arm) for arm in ("control", "candidate")})
