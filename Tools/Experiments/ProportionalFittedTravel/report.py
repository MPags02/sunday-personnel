from pathlib import Path
from runpy import run_path
from statistics import fmean
import sys


def read_metrics(report, original):
    values = original(report)
    attempts, sacks = report["passAttempts"], report["sacksTaken"]
    completions, interceptions = report["completedPasses"], report["interceptionsThrown"]
    assert 0 < completions < attempts and 0 < interceptions < attempts - completions
    assert 0 < sacks < report["chartedDropbacks"]
    designed = report["rushing"]["All designed runs"]
    assert sum(r["runs"] for r in designed["byFirstContact"].values()) == designed["runs"]
    assert sum(r["yards"] for r in designed["byFirstContact"].values()) == designed["yards"]
    return {
        **values,
        "Stuffed designed runs per 100": 100 * designed["stuffed"] / designed["runs"],
        "Designed runs of 10+ per 100": 100 * designed["ten"] / designed["runs"],
        "Completion percentage": 100 * completions / attempts,
        "Interceptions per 100 attempts": 100 * interceptions / attempts,
        "Sacks per 100 dropbacks": 100 * sacks / (attempts + sacks),
    }


def main(root, reference):
    prior = run_path(reference)
    load = prior["load"]
    seeds = prior["SEEDS"]
    estimate = prior["paired_estimate"]
    control, candidate = (load(Path(root), name) for name in ("settings", "proportional-travel"))
    assert all(len(arm) == 48 and sum(row["games"] for row in arm.values()) == 13_056 for arm in (control, candidate))
    for seed in seeds:
        assert control[seed, 1]["opening"] == candidate[seed, 1]["opening"]

    old, new = ({key: read_metrics(row, prior["metrics"]) for key, row in arm.items()}
                for arm in (control, candidate))
    names = (
        "Club rushing spread", "Bottom-quartile YPC", "Designed-run YPC", "Running-back YPC",
        "Held YAC", "Escaped YAC", "20+ gains per 100 carries", "Stuffed designed runs per 100",
        "Designed runs of 10+ per 100", "Escapes per 100 charted carries", "Fumbles per 100 carries",
        "Points per club-game", "Completion percentage", "Interceptions per 100 attempts", "Sacks per 100 dropbacks",
    )
    print("# Relative power and fitted tackle travel")
    print("\nEight paired careers cover 48 regular seasons and 13,056 games per arm. "
          "Club spread removes estimated sampling variation. Intervals resample whole careers.\n")
    print("| Career age | Measure | Settings | Trial | Paired change [95% interval] |")
    print("| --- | --- | ---: | ---: | ---: |")
    for age in (1, 6, "6 minus 1"):
        for name in names:
            def series(arm):
                if age == "6 minus 1":
                    return [arm[seed, 6][name] - arm[seed, 1][name] for seed in seeds]
                return [arm[seed, age][name] for seed in seeds]
            before, after = series(old), series(new)
            result = estimate([b - a for a, b in zip(before, after)])
            low, high = result["interval"]
            print(f"| {age} | {name} | {fmean(before):.3f} | {fmean(after):.3f} "
                  f"| {result['mean']:+.3f} [{low:+.3f}, {high:+.3f}] |")

    print("\n| Career age | Points difference per club-game | Completion points | Interception points | Sack points |")
    print("| ---: | ---: | ---: | ---: | ---: |")
    for age in prior["AGES"]:
        d = [fmean(new[seed, age][key] - old[seed, age][key] for seed in seeds) for key in names[-4:]]
        print(f"| {age} | {d[0]:+.3f} | {d[1]:+.3f} | {d[2]:+.3f} | {d[3]:+.3f} |")


if __name__ == "__main__":
    main(*sys.argv[1:])
