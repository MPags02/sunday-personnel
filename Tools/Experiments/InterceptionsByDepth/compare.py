"""Validate and summarize paired interception-depth calendars."""

import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path

DEPTHS = {
    "behind line": "behind line",
    "0-5": "0-9",
    "6-9": "0-9",
    "10-12": "10-19",
    "13-19": "10-19",
    "20+": "20+",
}

TOTALS = (
    "games",
    "points",
    "officialAttempts",
    "officialInterceptions",
    "interceptionsWithoutNamedTargetAndDepth",
)

INTERCEPTION_FIELDS = (
    "markerInterceptions",
    "interceptionsWithOtherChartedArrival",
    "interceptionsWithoutChartedArrival",
)


def verify(path, calendars):
    seeds = [calendar["seed"] for calendar in calendars]
    if not seeds or len(seeds) != len(set(seeds)):
        raise ValueError(f"{path} must contain distinct calendar seeds")
    for calendar in calendars:
        depth_rows = calendar["targetsByDepth"]
        named_attempts = sum(row["attempts"] for row in depth_rows.values())
        named_interceptions = sum(row["interceptions"] for row in depth_rows.values())
        if (
            calendar["games"] != 272
            or named_attempts > calendar["officialAttempts"]
            or named_interceptions + calendar["interceptionsWithoutNamedTargetAndDepth"]
            != calendar["officialInterceptions"]
        ):
            raise ValueError(f'{path} has unreconciled counts for seed {calendar["seed"]}')
        for band, row in depth_rows.items():
            if sum(row[field] for field in INTERCEPTION_FIELDS) != row["interceptions"]:
                raise ValueError(f"{path} has inconsistent catch-point classifications at {band}")
            for dimension in ("targetsByDepthAndRead", "targetsByDepthAndWindow"):
                parts = calendar[dimension][band].values()
                if any(sum(part[field] for part in parts) != value for field, value in row.items()):
                    raise ValueError(f"{path} has inconsistent {dimension} at {band}")


def group_rows(calendars, dimension):
    grouped = defaultdict(Counter)
    for calendar in calendars:
        for band, row in calendar[dimension].items():
            grouped[DEPTHS[band]].update(row)
    return grouped


def split_rows(calendars, dimension):
    grouped = defaultdict(lambda: defaultdict(Counter))
    for calendar in calendars:
        for band, splits in calendar[dimension].items():
            for label, row in splits.items():
                grouped[DEPTHS[band]][label].update(row)
    return grouped


def percent(count, denominator):
    return round(count * 100 / denominator, 3) if denominator else None


def rate_table(grouped):
    attempts = sum(row["attempts"] for row in grouped.values())
    interceptions = sum(row["interceptions"] for row in grouped.values())
    return {
        band: {
            **row,
            "targetSharePct": percent(row["attempts"], attempts),
            "interceptionSharePct": percent(row["interceptions"], interceptions),
            "interceptionRatePct": percent(row["interceptions"], row["attempts"]),
        }
        for band, row in grouped.items()
    }


def summarize(calendars):
    totals = {field: sum(calendar[field] for calendar in calendars) for field in TOTALS}
    totals["interceptionsPerOfficialAttemptPct"] = percent(
        totals["officialInterceptions"], totals["officialAttempts"]
    )
    return {
        "seeds": sorted(calendar["seed"] for calendar in calendars),
        "totals": totals,
        "byDepth": rate_table(group_rows(calendars, "targetsByDepth")),
        "byDepthInField": rate_table(group_rows(calendars, "fieldTargetsByDepth")),
        "byDepthAndRead": split_rows(calendars, "targetsByDepthAndRead"),
        "byDepthAndWindow": split_rows(calendars, "targetsByDepthAndWindow"),
    }


def standardized_rate(targets, risk):
    """Apply one arm's per-depth rates to the other arm's target counts."""
    if not targets.keys() <= risk.keys():
        raise ValueError("A target depth is missing from the reference distribution")
    interceptions = sum(
        row["attempts"] * risk[band]["interceptions"] / risk[band]["attempts"]
        for band, row in targets.items()
    )
    return percent(interceptions, sum(row["attempts"] for row in targets.values()))


def read(path):
    calendars = json.loads(path.read_text())
    verify(path, calendars)
    return summarize(calendars)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline", type=Path)
    parser.add_argument("trial", type=Path, nargs="?")
    args = parser.parse_args()

    baseline = read(args.baseline)
    report = {"baseline": baseline}
    if args.trial:
        trial = read(args.trial)
        if baseline["seeds"] != trial["seeds"]:
            parser.error("Baseline and trial calendars must use the same seeds")
        report["trial"] = trial
        report["interceptionsPerNamedTargetPct"] = {
            "baselineTargetMixWithTrialRates": standardized_rate(baseline["byDepth"], trial["byDepth"]),
            "trialTargetMixWithBaselineRates": standardized_rate(trial["byDepth"], baseline["byDepth"]),
        }
    print(json.dumps(report, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
