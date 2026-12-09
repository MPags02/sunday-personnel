"""Compare the exact #440 reception denominators on the two released engines."""

import json
import sys
from collections import Counter, defaultdict
from pathlib import Path
from random import Random

SEEDS = [44011, 44013, 44017, 44019, 44023, 44029, 44031, 44033]
BANDS = ("behind line", "0–4", "5–9", "10–14", "15–19", "20–24", "25–29", "30–39", "40+")
BASE_CHECK = ("20–24", "25–29")
CONTRASTS = (
    ("10–14", "15–19"), ("15–19", "20–24"), BASE_CHECK,
    ("10–19", "20–29"), ("20–29", "30+"),
)


def load(path):
    rows = [json.loads(line) for line in Path(path).read_text().splitlines()]
    assert [row["seed"] for row in rows] == SEEDS, "Missing or duplicated calendar"
    for row in rows:
        assert len(row["fixtures"]) == row["games"] == 272
        assert len(row["rosters"]) == 32
        assert set(row["bands"]) <= set(BANDS)
        for counts in row["bands"].values():
            assert 0 <= counts["safetyAssists"] <= counts["assisted"] <= counts["tackled"] <= counts["completions"]
        for band in BASE_CHECK:
            cohorts = [v for k, v in row["coverageBands"].items() if k.startswith(band + " · ")]
            for key, count in row["bands"][band].items():
                assert sum(cohort[key] for cohort in cohorts) == count
    return rows


def combined(rows, field="bands"):
    totals = defaultdict(Counter)
    for row in rows:
        for label, counts in row[field].items():
            totals[label].update(counts)
    if field == "bands":
        for label, members in (
            ("0–9", ("0–4", "5–9")), ("10–19", ("10–14", "15–19")),
            ("20–29", BASE_CHECK), ("30+", ("30–39", "40+")),
        ):
            totals[label] = Counter()
            for band in members:
                totals[label].update(totals[band])
    return totals


def rate(totals, label):
    counts = totals[label]
    return counts["assisted"] / counts["tackled"]


def contrast(totals, bands):
    shallow, deep = bands
    return 100 * (rate(totals, deep) - rate(totals, shallow))


def intervals(before, after):
    rng = Random(440)
    samples = {bands: ([], [], []) for bands in CONTRASTS}
    for _ in range(2500):
        indices = [rng.randrange(len(before)) for _ in before]
        old = combined([before[index] for index in indices])
        new = combined([after[index] for index in indices])
        for bands, (old_values, new_values, changes) in samples.items():
            old_contrast, new_contrast = contrast(old, bands), contrast(new, bands)
            old_values.append(old_contrast)
            new_values.append(new_contrast)
            changes.append(new_contrast - old_contrast)
    return {
        bands: [(sorted(sample)[62], sorted(sample)[2437]) for sample in series]
        for bands, series in samples.items()
    }


def proportion(counts):
    tackled, assisted = counts["tackled"], counts["assisted"]
    return f"{assisted:,} / {tackled:,} ({assisted / tackled:.2%})" if tackled else "0 tackles"


def main(before_path, after_path, nfl_path):
    before, after = load(before_path), load(after_path)
    for old, new in zip(before, after):
        assert old["fixtures"] == new["fixtures"] and old["rosters"] == new["rosters"], (
            f"Opening-roster fixtures differ on seed {old['seed']}"
        )
    prior, current = combined(before), combined(after)
    nfl_data = json.loads(Path(nfl_path).read_bytes())
    assert sum(season["games"] for season in nfl_data["seasons"].values()) == 1359
    nfl = combined([nfl_data])
    for band in BANDS:
        assert combined(nfl_data["seasons"].values())[band] == nfl[band]
    confidence = intervals(before, after)

    print("# Reception tackle help across the released rush update\n")
    print("The eight original #440 opening-roster fixture sets match across the published engines "
          "\x607b2b0ee4\x60 and \x6088a531fe\x60. Each arm replays 2,176 games and reconciles "
          "on-field tackle credits to the official player lines. Help is the share of tackles on "
          "non-scoring, non-fumble completions with a second credited defender. "
          "The NFL column reuses the original 1,359-game nflverse sample from 2021–25.\n")
    print("| Air yards | Before #572 | After #572 | NFL 2021–25 |")
    print("| --- | ---: | ---: | ---: |")
    for band in BANDS + ("0–9", "10–19", "20–29", "30+"):
        print(f"| {band} | {proportion(prior[band])} | {proportion(current[band])} | {proportion(nfl[band])} |")

    print("\n| Deeper band less shallower band | Before, pp | After, pp | Paired change, pp | NFL, pp |")
    print("| --- | ---: | ---: | ---: | ---: |")
    for bands in CONTRASTS:
        old_gap, new_gap = contrast(prior, bands), contrast(current, bands)
        values = [
            f"{value:+.2f} [{low:+.2f}, {high:+.2f}]"
            for value, (low, high) in zip((old_gap, new_gap, new_gap - old_gap), confidence[bands])
        ]
        print(f"| {bands[1]} less {bands[0]} | {' | '.join(values)} | {contrast(nfl, bands):+.2f} |")
    print("\nIntervals resample the eight matched fixture sets together. Estimates for individual "
          "coverage groups are descriptive.\n")
    print("| Coverage and air yards | Before #572 | After #572 | After safety helpers |")
    print("| --- | ---: | ---: | ---: |")
    old_coverage, new_coverage = combined(before, "coverageBands"), combined(after, "coverageBands")
    for key in sorted(old_coverage.keys() | new_coverage.keys()):
        print(f"| {key} | {proportion(old_coverage[key])} | {proportion(new_coverage[key])} | "
              f"{new_coverage[key]['safetyAssists']:,} |")


if __name__ == "__main__":
    main(*sys.argv[1:])
