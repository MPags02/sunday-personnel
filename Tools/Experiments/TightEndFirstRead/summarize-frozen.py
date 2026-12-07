import json
import random
import statistics
import sys
from pathlib import Path

VARIANTS = ("baseline", "window", "otherExecution", "full")
METRICS = ("open", "firstTargets", "firstCatches", "receivingYards", "sacks", "depthChanges", "hotChanges")
AUDIENCES = ("rival", "gm")
LIVE_LEVELS = ("baseline", "elite")
COHORTS = {"original": range(32701, 32732, 2), "heldOut": range(32733, 32764, 2)}
FORMS = ("attached-short", "attached-deep", "detached-short", "detached-deep")


def load(path):
    rows = {}
    for line in Path(path).read_text().splitlines():
        row = json.loads(line)
        key = row["audience"], row["liveSkill"], row["seed"]
        if key in rows:
            raise ValueError(f"Duplicate observation {key}")
        rows[key] = row
    return rows


def smoke(original, traced):
    assert set(original) == set(traced) and len(original) == 4
    for key, row in traced.items():
        assert len(row["fixtures"]) == 2
        assert all(fixture.get("tape") for fixture in row["fixtures"])
        assert row["fixtures"] == original[key]["fixtures"], key
        assert original[key]["observed"] == 0
        verify_row(row)
    print("All eight full game tapes and recorded lineups match the no-observer control")


def verify_row(row):
    assert row["observed"] == row["verified"] + row["penalties"] + row["scrimmageTries"]
    all_reads = row["bands"]["all"]
    assert row["verified"] == all_reads["reads"]
    bands = [row["bands"][form] for form in FORMS if form in row["bands"]]
    assert sum(band["reads"] for band in bands) == row["verified"]
    for variant in VARIANTS:
        for metric in METRICS:
            assert all_reads["variants"][variant][metric] == sum(
                band["variants"][variant][metric] for band in bands
            )
    for band in [all_reads, *bands]:
        assert set(band["variants"]) == set(VARIANTS)
        for values in band["variants"].values():
            assert set(values) == set(METRICS)
            assert 0 <= values["firstCatches"] <= values["firstTargets"] <= band["reads"]
            assert all(0 <= values[metric] <= band["reads"] for metric in ("open", "sacks", "depthChanges", "hotChanges"))
    return row


def paired(values):
    resampler = random.Random(327)
    scores = sorted(statistics.fmean(resampler.choices(values, k=len(values))) for _ in range(2500))
    return [round(statistics.fmean(values), 3), round(scores[62], 3), round(scores[2437], 3)]


def compare(rows, group):
    result = {}
    for audience in AUDIENCES:
        result[audience] = {}
        for level in LIVE_LEVELS:
            data = [rows[audience, level, seed] for seed in group]
            by_form = {}
            for form in ("all", *FORMS):
                bands = [row["bands"][form] for row in data if form in row["bands"]]
                if not bands:
                    continue
                metrics = {}
                for metric in METRICS:
                    differences = {variant: [] for variant in (*VARIANTS[1:], "interaction")}
                    for band in bands:
                        base, window, other, full = (
                            100 * band["variants"][variant][metric] / band["reads"] for variant in VARIANTS
                        )
                        for variant, delta in zip(differences, (window - base, other - base, full - base, full - window - other + base)):
                            differences[variant].append(delta)
                    metrics[metric] = {variant: paired(change) for variant, change in differences.items()}
                by_form[form] = {"calendars": len(bands), "reads": sum(band["reads"] for band in bands), "changes": metrics}
            result[audience][level] = by_form
    return result


def report(rows):
    expected = {
        (audience, level, seed)
        for audience in AUDIENCES
        for level in LIVE_LEVELS
        for seeds in COHORTS.values()
        for seed in seeds
    }
    assert set(rows) == expected
    for key, row in rows.items():
        assert len(row["fixtures"]) == 17 and len({fixture["id"] for fixture in row["fixtures"]}) == 17
        verify_row(row)
        audience, _, seed = key
        base = rows[audience, "baseline", seed]
        assert [(r["id"], r["starter"]) for r in row["fixtures"]] == [
            (r["id"], r["starter"]) for r in base["fixtures"]
        ], key
    totals = {key: sum(row[key] for row in rows.values())
              for key in ("observed", "verified", "penalties", "scrimmageTries")}
    return {"fixtures": 17 * len(rows), "totals": totals,
            "cohorts": {name: compare(rows, seeds) for name, seeds in COHORTS.items()}}


if __name__ == "__main__":
    if len(sys.argv) == 4 and sys.argv[1] == "--smoke":
        smoke(load(sys.argv[2]), load(sys.argv[3]))
    elif len(sys.argv) == 2:
        rows = load(sys.argv[1])
        output = report(rows)
        Path(sys.argv[1]).with_suffix(".summary.json").write_text(json.dumps(output, indent=2, sort_keys=True) + "\n")
        print(json.dumps({
            "fixtures": output["fixtures"], "totals": output["totals"],
            "firstTargetsPer100Reads": {
                group: {side: {level: forms["all"]["changes"]["firstTargets"]
                               for level, forms in levels.items()} for side, levels in report.items()}
                for group, report in output["cohorts"].items()
            },
        }, indent=2))
    else:
        raise SystemExit("Usage: summarize-frozen.py TRACE_JSONL or --smoke CONTROL_JSONL TRACE_JSONL")
