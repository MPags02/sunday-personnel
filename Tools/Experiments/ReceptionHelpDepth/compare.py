"""Reconcile the matched careers and quantify the band reversals."""
import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path
from random import Random

ARMS = ("contact", "shell", "refit-contact", "refit-shell")
SEEDS = {44011, 44013, 44017, 44019, 44023, 44029, 44031, 44033}
SHARDS = ("first", "second")
GROUPS = ("bands", "yards", "shells", "angles", "routes")

def combine(rows, group):
    counts = defaultdict(Counter)
    for row in rows:
        for label, group_counts in row[group].items():
            counts[label].update(group_counts)
    return dict(counts)

def rate(counts, band):
    values = counts[band]
    return values["assisted"] / values["tackled"]

def contrast(rows, low, high, field="bands"):
    totals = combine(rows, field)
    return 100 * (rate(totals, high) - rate(totals, low))

def interval(rows, low, high, comparison=None):
    random = Random(440)
    samples = []
    for _ in range(2500):
        selected = [random.randrange(len(rows)) for _ in rows]
        estimate = contrast([rows[i] for i in selected], low, high)
        if comparison:
            estimate -= contrast([comparison[i] for i in selected], low, high)
        samples.append(estimate)
    samples.sort()
    estimate = contrast(rows, low, high)
    if comparison:
        estimate -= contrast(comparison, low, high)
    return {"pp": round(estimate, 4), "low": round(samples[62], 4), "high": round(samples[2437], 4)}

def load(root, arm):
    rows = []
    for shard in SHARDS:
        path, = (root / f"reception-depth-{arm}-{shard}").glob("*.jsonl")
        rows.extend(json.loads(line) for line in path.read_text().splitlines())
    if {row["seed"] for row in rows} != SEEDS or len(rows) != len(SEEDS):
        raise ValueError(f"Missing or duplicated engine seeds in {arm}")
    if any(row["games"] != 272 or row["duplicateObservations"] for row in rows):
        raise ValueError(f"Game or observation accounting failed in {arm}")
    return sorted(rows, key=lambda row: row["seed"])

if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("artifacts", type=Path)
    cli.add_argument("--output", type=Path)
    args = cli.parse_args()
    all_rows = {arm: load(args.artifacts, arm) for arm in ARMS}
    comparisons = (("20–24", "25–29"), ("10–14", "15–19"), ("15–19", "20–24"))
    full = {}
    compact = {}
    for arm, rows in all_rows.items():
        bands = combine(rows, "bands")
        intervals = {f"{high} less {low}": interval(rows, low, high) for low, high in comparisons}
        full[arm] = {"games": sum(row["games"] for row in rows), "contrasts": intervals,
                     **{group: combine(rows, group) for group in GROUPS},
                     "by_seed": {row["seed"]: row["bands"] for row in rows}}
        compact[arm] = {band: {"tackled": counts["tackled"], "assisted": counts["assisted"],
                               "help_pct": round(100 * rate(bands, band), 3),
                               "withHold": counts["withHold"], "supported": counts["supported"],
                               "mean_hold": round(counts["heldSeconds"] / counts["withHold"], 3) if counts["withHold"] else None,
                               "mean_gap_at_catch": round(counts["safetyYards"] / counts["supported"], 3) if counts["supported"] else None,
                               "mean_start_gap": round(counts["safetyStartYards"] / counts["supported"], 3) if counts["supported"] else None,
                               "mean_gap_at_wrap": round(counts["safetyContactYards"] / counts["supported"], 3) if counts["supported"] else None,
                               "uncapped_extra": counts["uncappedAssists"] - counts["controlledAssists"]}
                        for band, counts in bands.items()}
        compact[arm]["contrasts"] = intervals
    changes = {}
    for after, before in (("shell", "contact"), ("refit-shell", "refit-contact")):
        changes[after] = interval(all_rows[after], "20–24", "25–29", comparison=all_rows[before])
    full["shell_effect_on_reversal"] = changes
    compact["shell_effect_on_reversal"] = changes
    if args.output:
        args.output.write_text(json.dumps(full, indent=2, ensure_ascii=False, sort_keys=True) + "\n")
    print(json.dumps(compact, indent=2, ensure_ascii=False, sort_keys=True))
