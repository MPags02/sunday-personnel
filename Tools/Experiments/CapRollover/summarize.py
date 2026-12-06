"""Summarize paired cap rollover runs at the fifth and tenth opening days."""
import argparse
from collections import defaultdict
import json
from pathlib import Path
from statistics import mean, median


def read_runs(folder):
    years = defaultdict(dict)
    failures = {}
    for path in sorted(folder.glob("*.jsonl")):
        with path.open() as stream:
            for line in stream:
                row = json.loads(line)
                seed, rollover = row["seed"], row["rollover"]
                if "failure" in row:
                    failures[seed] = {"rollover": rollover, "reason": row["failure"]}
                    continue
                years[rollover][seed] = row
    return years, failures


def summarize(rows):
    salaries = defaultdict(list)
    clubs = []
    over_base = 0
    restructures = []
    for row in rows:
        if "restructures" in row:
            restructures.append(row["restructures"])
        for club in row["clubs"]:
            clubs.append(club)
            over_base += club["payroll"] > row["baseCap"]
            for position, pay in club["salaries"].items():
                salaries[position].extend(pay)
    if not clubs:
        return None
    balances = [club["carried"] for club in clubs]
    win_groups = {}
    for label, group in (
        ("six_wins_or_fewer", [c for c in clubs if c["previousWins"] <= 6]),
        ("ten_wins_or_more", [c for c in clubs if c["previousWins"] >= 10]),
    ):
        if group:
            win_groups[label] = {
                "clubs": len(group),
                "opening_payroll": round(mean(c["payroll"] for c in group), 1),
                "median_carry": round(median(c["carried"] for c in group), 1),
            }
    result = {
        "clubs": len(clubs),
        "opening_payroll": round(mean(c["payroll"] for c in clubs), 1),
        "carry": {
            "min": min(balances), "median": round(median(balances), 1), "max": max(balances),
            "over_20m": sum(x > 20_000 for x in balances),
            "over_100m": sum(x > 100_000 for x in balances),
        },
        "clubs_spending_carry": over_base,
        "over_adjusted_cap": sum(c["room"] < 0 for c in clubs),
        "by_previous_wins": win_groups,
        "salary_by_position": {
            pos: {"mean": round(mean(values), 1), "top": max(values)}
            for pos, values in sorted(salaries.items()) if values
        },
    }
    if restructures:
        result["restructures"] = {
            "total": sum(restructures),
            "leagues_with_a_restructure": sum(count > 0 for count in restructures),
        }
    return result


def compare(baseline, rollover, seeds, years=(1, 5, 10)):
    results = {}
    for year in years:
        pairs = sorted(seeds & baseline[year].keys() & rollover[year].keys())
        results[year] = {
            "matched_seeds": pairs,
            "baseline": summarize(baseline[year][seed] for seed in pairs),
            "rollover": summarize(rollover[year][seed] for seed in pairs),
        }
    return results


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline", type=Path)
    parser.add_argument("rollover", type=Path)
    parser.add_argument("--all-years", action="store_true")
    args = parser.parse_args()
    baseline, baseline_failures = read_runs(args.baseline)
    rollover, rollover_failures = read_runs(args.rollover)
    years = range(1, 11) if args.all_years else (1, 5, 10)
    print(json.dumps({
        "development": compare(baseline, rollover, set(range(63101, 63104)), years),
        "held_out": compare(baseline, rollover, set(range(63111, 63119)), years),
        "baseline_failures": baseline_failures,
        "rollover_failures": rollover_failures,
    }, indent=2))
