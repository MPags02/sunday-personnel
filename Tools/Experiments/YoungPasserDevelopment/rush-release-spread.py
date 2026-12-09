"""Compare passer dispersion and continuity on matched published career calendars."""

from collections import Counter
from pathlib import Path
from runpy import run_path
from statistics import correlation, mean, stdev
import sys

SOURCE = Path(__file__).resolve().parent
TARGET = run_path(str(SOURCE / "target-depth-mix.py"))
PASSER = run_path(str(SOURCE / "current-release-passer.py"))
MIX = TARGET["PRIOR"]


def load(directory):
    ledger = PASSER["validate"](directory)
    for season in ledger.values():
        TARGET["validate_chart"](season)
    return ledger


def completion_metrics(ledger):
    results = {}
    depth = {label: Counter() for label in TARGET["DEPTHS"]}
    for key, season in sorted(ledger.items()):
        qualifiers = {}
        parity_eligible = {}
        for player in season["passers"]:
            if player["attempts"] < 200:
                continue
            identity = str(player["id"])
            chart = season["targetFilm"][identity]
            qualifiers[identity] = chart
            by_week = Counter()
            for group, counts in chart.items():
                _, _, bucket, week = group.split(" · ")
                depth[bucket].update(counts)
                by_week[week] += counts["attempts"]
            if min(by_week["odd"], by_week["even"]) >= 80:
                parity_eligible[identity] = chart

        raw, first_read, _, _, official_attempts = MIX["season_mix"](season, (0, 1, 2))
        observed, adjusted, fallback, attempts = TARGET["rates"](qualifiers, (0, 1, 2))
        if attempts != official_attempts or abs(raw - stdev(observed.values())) > 1e-9:
            raise ValueError(f"Call and actual-target charts disagree at {key}")

        odd, even = (TARGET["rates"](parity_eligible, (0, 1, 2), week) for week in ("odd", "even"))
        repeatability = tuple(correlation([odd[index][id] for id in parity_eligible],
                                          [even[index][id] for id in parity_eligible])
                              for index in (0, 1))
        results[key] = dict(
            raw=raw, first_read=first_read, adjusted=stdev(adjusted.values()), fallback=fallback,
            attempts=attempts, passers=len(qualifiers), parity_passers=len(parity_eligible),
            raw_repeat=repeatability[0], adjusted_repeat=repeatability[1],
        )
    if sum(counts["attempts"] for counts in depth.values()) != sum(row["attempts"] for row in results.values()):
        raise ValueError("Target buckets omitted official qualifying attempts")
    return results, depth


def average(rows, field):
    return mean(row[field] for row in rows.values())


def report(baseline, current):
    before, before_buckets = completion_metrics(baseline)
    after, after_buckets = completion_metrics(current)
    if tuple(round(average(before, field), 3) for field in ("raw", "first_read", "adjusted")) != (5.556, 4.912, 4.883):
        raise ValueError("The verified pre-rush estimates did not reproduce")

    print("# Passer spread after the published rush release\n")
    print("The comparison uses the same six nine-season calendars on 26b041c2 and 88a531fe. "
          "Each engine covers 54 seasons and 14,688 regular-season games. Passers qualify with "
          "at least 200 official attempts in a season. Adjustment uses the other qualifying passers "
          "in each season for the expected completion rate at the same pressure, down and depth. "
          "The same-season half split uses odd and even weeks and requires at least 80 attempts in each.\n")
    print("| Completion-rate measure | 26b041c2 | 88a531fe | Change | 95% paired-career interval |")
    print("| --- | ---: | ---: | ---: | ---: |")
    for label, field in (
        ("Seasonal raw spread (pp)", "raw"),
        ("Spread adjusted for pressure, down and first read (pp)", "first_read"),
        ("Spread adjusted for pressure, down and actual target (pp)", "adjusted"),
        ("Odd/even raw correlation", "raw_repeat"),
        ("Odd/even actual-target-adjusted correlation", "adjusted_repeat"),
    ):
        delta, lower, upper = TARGET["paired_interval"]({key: after[key][field] - before[key][field] for key in before})
        print(f"| {label} | {average(before, field):.3f} | {average(after, field):.3f} | "
              f"{delta:+.3f} | {lower:+.3f} to {upper:+.3f} |")

    print("\n| Qualifying sample | 26b041c2 | 88a531fe |")
    print("| --- | ---: | ---: |")
    for label, field in (("Passer-seasons", "passers"), ("Official attempts", "attempts"),
                         ("Odd/even qualifying passer-seasons", "parity_passers"),
                         ("Attempts using the pooled fallback cell", "fallback")):
        print(f"| {label} | {sum(row[field] for row in before.values()):,} | "
              f"{sum(row[field] for row in after.values()):,} |")

    print("\n| Target air yards | Earlier attempts | Earlier completion | Current attempts | Current completion |")
    print("| --- | ---: | ---: | ---: | ---: |")
    for depth in TARGET["DEPTHS"]:
        row = []
        for counts in (before_buckets[depth], after_buckets[depth]):
            attempts = counts["attempts"]
            rate = f"{counts['completions'] / attempts:.2%}" if attempts else "n/a"
            row.extend((f"{attempts:,}", rate))
        print(f"| {depth} | " + " | ".join(row) + " |")

    old_carry, new_carry = (MIX["carryover"](arm) for arm in (baseline, current))
    if round(old_carry["All adjacent qualifiers"][1], 3) != 0.498:
        raise ValueError("The verified pre-rush adjacent ANY/A correlation did not reproduce")
    print("\n| Adjacent-season ANY/A cohort | Earlier pairs | Earlier correlation | Current pairs | Current correlation |")
    print("| --- | ---: | ---: | ---: | ---: |")
    for label in ("All adjacent qualifiers", "Stayed with one club", "Changed single clubs",
                  "Multiple clubs in either season"):
        old_n, old = old_carry[label]
        new_n, new = new_carry[label]
        print(f"| {label} | {old_n:,} | {old:.3f} | {new_n:,} | {new:.3f} |")

    print("\n| Career seed | Earlier raw spread | Current raw spread | Earlier adjusted spread | Current adjusted spread |")
    print("| --- | ---: | ---: | ---: | ---: |")
    for seed in TARGET["SEEDS"]:
        values = [mean(rows[seed, offset][field] for offset in range(9))
                  for field in ("raw", "adjusted") for rows in (before, after)]
        print(f"| {seed} | " + " | ".join(f"{value:.3f}" for value in values) + " |")
    print("\nThis comparison spans intervening play-call, route-depth, head-coach and pass-rush changes. "
          "The club-history cohorts describe continuity with the supporting offense. The within-season "
          "split measures repeatability within a season.")


if __name__ == "__main__":
    report(*(load(Path(directory)) for directory in sys.argv[1:]))
