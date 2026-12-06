from collections import Counter, defaultdict
import json
from pathlib import Path
from random import Random
import sys

SEEDS = (386021, 386047, 386073, 386091, 386107, 386131)


def read_seasons(path):
    records = [json.loads(line) for line in path.read_text().splitlines()]
    expected = {(seed, season) for seed in SEEDS for season in range(1, 5)}
    assert len(records) == len(expected)
    assert {(row["seed"], row["season"]) for row in records} == expected
    for row in records:
        result = row["report"]
        assert result["games"] == 272
        assert sum(result["outcomes"].values()) == result["reachedRedZone"]
        assert result["outcomes"]["offensive touchdown"] == result["redZoneTouchdowns"]
        assert sum(result["touchdownPlays"].values()) == result["redZoneTouchdowns"]
        for cell in result["nearGoalFirstDown"].values():
            counts = cell["opportunities"]
            for grouping in ("byContact", "byRushingType"):
                assert sum(row["carries"] for row in cell[grouping].values()) == counts["designedRuns"]
                assert sum(row["touchdowns"] for row in cell[grouping].values()) == counts["rushingTouchdowns"]
            assert sum(cell["finalYards"].values()) == counts["designedRuns"]
    return records


def aggregate(records):
    careers = defaultdict(Counter)
    exact = defaultdict(Counter)
    by_contact = defaultdict(Counter)
    for row in records:
        result = row["report"]
        counts = careers[row["seed"]]
        counts.update({
            "games": result["games"],
            "points": result["points"],
            "reached": result["reachedRedZone"],
            "reached_td": result["redZoneTouchdowns"],
            "snapped": result["snappedInRedZone"],
            "snapped_td": result["touchdownsAfterRedZoneSnap"],
            "run_td": result["touchdownPlays"].get("run", 0),
            "completion_td": result["touchdownPlays"].get("completion", 0),
        })
        for key, cell in result["nearGoalFirstDown"].items():
            counts.update(cell["opportunities"])
            exact[key].update(cell["opportunities"])
            counts["no_gain"] += sum(n for gain, n in cell["finalYards"].items() if int(gain) <= 0)
            for label, observed in cell["byContact"].items():
                by_contact[label].update(observed)
            held = cell["byContact"].get("charted contact held", {})
            counts["held_carries"] += held.get("carries", 0)
            counts["held_td"] += held.get("touchdowns", 0)
    return careers, exact, by_contact


def pool(careers, seeds):
    counts = Counter()
    for seed in seeds:
        counts.update(careers[seed])
    return counts


def nfl_reference(path):
    cells = defaultdict(Counter)
    for season in json.loads(path.read_text()).values():
        for key, cell in season["nearGoalFirstDown"].items():
            assert sum(value for field, value in cell.items() if field.startswith("yards:")) == cell["designedRuns"]
            cells[key].update({field: cell[field] for field in ("designedRuns", "rushingTouchdowns", "snaps")})
    assert sum(cell["designedRuns"] for cell in cells.values()) == 1088
    assert sum(cell["rushingTouchdowns"] for cell in cells.values()) == 119
    return cells


def compare(original, released, nfl):
    both = (aggregate(original), aggregate(released))
    rng = Random(386)
    paired = [[pool(arm[0], seeds) for arm in both] for seeds in
              (rng.choices(SEEDS, k=len(SEEDS)) for _ in range(10000))]
    totals = [pool(arm[0], SEEDS) for arm in both]
    definitions = {
        "points_per_club_game": ("points", "games", 0.5),
        "touchdowns_per_reached_drive": ("reached_td", "reached", 100),
        "touchdowns_per_snapped_drive": ("snapped_td", "snapped", 100),
        "run_touchdowns_per_reached_drive": ("run_td", "reached", 100),
        "completion_touchdowns_per_reached_drive": ("completion_td", "reached", 100),
        "first_down_carry_share": ("designedRuns", "snaps", 100),
        "first_down_carry_touchdowns": ("rushingTouchdowns", "designedRuns", 100),
        "first_down_carries_without_gain": ("no_gain", "designedRuns", 100),
        "held_contact_touchdowns": ("held_td", "held_carries", 100),
    }
    metrics = {}
    for label, (num, den, scale) in definitions.items():
        def rate(counts):
            return scale * counts[num] / counts[den]
        first, last = map(rate, totals)
        deltas = sorted(rate(b) - rate(a) for a, b in paired)
        metrics[label] = {
            "control": first, "released": last, "delta": last - first,
            "interval": [deltas[250], deltas[9749]],
            "counts": [[item[num], item[den]] for item in totals],
        }
    exact_tables = [both[0][1], both[1][1], nfl]
    cells = sorted(set.intersection(*(set(table) for table in exact_tables)))
    cells = [key for key in cells if all(table[key]["designedRuns"] for table in exact_tables)]
    matched_counts = [sum(table[key]["designedRuns"] for key in cells) for table in exact_tables]
    baseline = exact_tables[0]
    standardized = [
        100 * sum(baseline[key]["designedRuns"] * table[key]["rushingTouchdowns"] / table[key]["designedRuns"]
                  for key in cells) / matched_counts[0]
        for table in exact_tables
    ]
    return {
        "metrics": metrics,
        "games": [item["games"] for item in totals],
        "standardized": {"cells": cells, "carries": matched_counts, "rates": standardized},
        "by_contact": [dict(arm[2]) for arm in both],
    }


if __name__ == "__main__":
    before, after, reference = (Path(arg) for arg in sys.argv[1:])
    comparisons = compare(read_seasons(before), read_seasons(after), nfl_reference(reference))
    print(json.dumps(comparisons, indent=2, sort_keys=True))
