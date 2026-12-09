"""Measure paired run outcome changes on an identical set of pre-snap inputs."""
import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path

INPUT_KEYS = ("pair", "spot", "down", "toGo", "repetition")
BANDS = ((1, 1), (2, 4), (5, 9), (10, 10), (11, 14), (15, 20))
DESIGNED_RUNS = {"Other handoffs", "Option handoffs", "Designed keeps", "QB sneaks"}


def read_snaps(path):
    snaps = {}
    with path.open() as source:
        for line in source:
            snap = json.loads(line)
            key = tuple(snap["input"][field] for field in INPUT_KEYS)
            if key in snaps:
                raise ValueError(f"Duplicate snap {key}")
            snaps[key] = snap
    if not snaps:
        raise ValueError(f"No snaps in {path}")
    return snaps


def scope(spot):
    left, right = next((a, b) for a, b in BANDS if a <= spot <= b)
    return str(left) if left == right else f"{left}–{right}"


def run_path(snap):
    trace = snap.get("trace")
    if trace and trace["path"] == "fitted":
        return "escaped fitted contact" if trace["escaped"] else "held fitted contact"
    if trace:
        return trace["path"]
    if snap["call"].get("jet"):
        return "jet"
    return snap.get("runType", "other")


def compare(baseline, candidate, matching_rows, partial_front=False):
    if baseline.keys() != candidate.keys():
        raise ValueError("The arms did not play the same input grid")
    if len(baseline) != matching_rows:
        raise ValueError(f"Expected {matching_rows} snapped inputs. Found {len(baseline)}")
    totals = defaultdict(Counter)
    by_path = defaultdict(Counter)
    converted = Counter()
    for key, old in baseline.items():
        new = candidate[key]
        spot = old["input"]["spot"]
        if old["call"] != new["call"]:
            raise ValueError(f"Changed offensive call, defense or carrier at {key}")
        if spot <= 4 or spot >= (10 if partial_front else 11):
            if old != new:
                raise ValueError(f"Changed an out-of-scope comparison snap {key}")
            continue
        if old["call"].get("runType") not in DESIGNED_RUNS:
            if old != new:
                raise ValueError(f"Changed a non-run snap {key}")
            continue
        if partial_front:
            call = old["call"]
            match = old["input"]
            eligible = (call.get("runType") == "Other handoffs" and not call.get("jet")
                        and (match["down"] < 3 or match["toGo"] > 2)
                        and old.get("trace", {}).get("path") == "penetration")
            if not eligible and old != new:
                raise ValueError(f"Changed a carry outside the partially compressed front at {key}")
        band = scope(spot)
        old_run = old.get("runType") in DESIGNED_RUNS
        new_run = new.get("runType") in DESIGNED_RUNS
        outcome = {
            "runs": 1, "releasedTD": int(old["score"]), "trialTD": int(new["score"]),
            "releasedOfficialRuns": int(old_run), "trialOfficialRuns": int(new_run),
            "releasedYards": old["yards"] if old_run else 0, "trialYards": new["yards"] if new_run else 0,
            "releasedNoGain": int(old_run and old["yards"] <= 0), "trialNoGain": int(new_run and new["yards"] <= 0),
            "removedTD": int(old["score"] and not new["score"]),
            "addedTD": int(new["score"] and not old["score"]),
            "changedYards": int(old["yards"] != new["yards"]),
            "changedFumbles": int(old["fumble"] != new["fumble"]),
            "removedNoGain": int(old_run and new_run and old["yards"] <= 0 < new["yards"]),
            "addedNoGain": int(old_run and new_run and new["yards"] <= 0 < old["yards"]),
        }
        totals[band].update(outcome)
        old_path = run_path(old)
        by_path[(band, old_path)].update(outcome)
        if old["score"] != new["score"]:
            movement = "lost touchdown" if old["score"] else "added touchdown"
            converted[band, str(spot), old_path, run_path(new), movement] += 1
    return {
        "snapsPerArm": len(baseline),
        "byBand": dict(sorted(totals.items())),
        "byReleasedRunPath": {
            band: {path: count for (which_band, path), count in sorted(by_path.items()) if which_band == band}
            for band in sorted(totals)
        },
        "touchdownChanges": [
            {"band": band, "spot": int(spot), "releasedPath": old, "trialPath": new,
             "change": change, "count": count}
            for (band, spot, old, new, change), count in sorted(converted.items())
        ],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("published", type=Path)
    parser.add_argument("trial", type=Path)
    parser.add_argument("--repetitions", required=True, type=int)
    parser.add_argument("--partial-front", action="store_true")
    args = parser.parse_args()
    # Six matchups and 60 calls across the 13 ball spots.
    expected = 6 * 60 * args.repetitions
    result = compare(read_snaps(args.published), read_snaps(args.trial), expected, args.partial_front)
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
