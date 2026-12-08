"""Compare the exact projected engine with slower yearly passing growth."""

from collections import Counter
from pathlib import Path
from runpy import run_path
from statistics import mean
import sys


PASSERS = run_path(str(Path(__file__).with_name("current-release-passer.py")))


def initial_game_rows(ledger):
    return [
        dict(row, passers=[
            {name: value for name, value in passer.items() if name != "afterAnnualOverall"}
            for passer in row["passers"]
        ])
        for (seed, age), row in sorted(ledger.items()) if age == 0
    ]


def veteran_summary(ledger):
    rookie, veteran = [], []
    for season in ledger.values():
        for passer in season["passers"]:
            if passer["attempts"] >= 200:
                (rookie if passer["rookie"] else veteran).append(PASSERS["any_a"](passer))
    return len(rookie), mean(rookie), mean(veteran)


def league_summary(ledger):
    totals = Counter()
    for season in ledger.values():
        for player in season["passers"]:
            totals.update({name: player[name] for name in PASSERS["PRESSURE"]["REGULAR_PASS_KEYS"]})
    return PASSERS["any_a"](totals), 100 * totals["sacks"] / (totals["attempts"] + totals["sacks"])


def main(control_directory, trial_directory):
    control, trial = (PASSERS["validate"](directory) for directory in (control_directory, trial_directory))
    if initial_game_rows(control) != initial_game_rows(trial):
        raise ValueError("Career games before the first annual development must match exactly")
    baseline, reduced = (PASSERS["compare"](arm) for arm in (control, trial))
    standings = []
    for arm, summary in ((control, baseline), (trial, reduced)):
        rookies, rookie_anya, veteran_anya = veteran_summary(arm)
        league_anya, league_sack_rate = league_summary(arm)
        standings.append((
            summary["young"][0], summary["young"][1], summary["same"][0], summary["same"][1],
            rookies / len(arm), rookie_anya, veteran_anya, veteran_anya - rookie_anya,
            summary["spread"][1], summary["carryover"][1], league_anya, league_sack_rate,
        ))

    print("# Young quarterback annual passing growth in full careers\n")
    print("Each arm covers six careers and 14,688 regular-season games. All six opening seasons match "
          "before the first annual development. Later performance, transactions and qualifiers may diverge.\n")
    print("| Measure | Control | Half positive annual gains | Change |")
    print("| --- | ---: | ---: | ---: |")
    labels = (
        "Qualifying young pairs", "ANY/A gain ages 22–24", "Qualifying young same-club opening QB1 pairs",
        "ANY/A gain ages 22–24, same-club opening QB1", "Qualifying rookies per season",
        "Rookie ANY/A", "Veteran ANY/A", "Veteran minus rookie ANY/A", "Completion rate spread (pp)",
        "Adjacent ANY/A correlation", "League ANY/A", "League sack rate (pp)",
    )
    for label, left, right in zip(labels, *standings):
        print(f"| {label} | {left:.3f} | {right:.3f} | {right - left:+.3f} |")

    print("\n| Career seed | Control young pairs | Control young gain | Trial young pairs | Trial young gain |")
    print("| --- | ---: | ---: | ---: | ---: |")
    for seed in PASSERS["SEEDS"]:
        left, right = (measures["by_seed"][seed] for measures in (baseline, reduced))
        cells = [f"{mean(group):+.3f}" if group else "—" for group in (left, right)]
        print(f"| {seed} | {len(left)} | {cells[0]} | {len(right)} | {cells[1]} |")


if __name__ == "__main__":
    main(*(Path(argument) for argument in sys.argv[1:]))
