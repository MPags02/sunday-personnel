"""Explain the held-out lead-back transfer slopes using the verified season ledgers."""

from math import isclose
from pathlib import Path
from random import Random
from runpy import run_path
import sys


ROOT = Path(__file__).resolve().parent
HELD = run_path(str(ROOT / "compare-held-out-wrap.py"))
TERMS = run_path(str(ROOT.parent / "RunningBackImpact" / "lead-back-components.py"))
PREDICTOR = TERMS["PREDICTOR"]
METRICS = {
    "Total": TERMS["RESPONSE"],
    "Lead backs": "lead",
    "Other backs": "teammates",
    "Carry share": "carryShares",
}
ARMS = (HELD["RELEASED"], HELD["FULL"], HELD["HALF"])
SEEDS = HELD["SEEDS"]


def ledgers(downloads, work, arm):
    HELD["unpack"](downloads, work, arm)
    result = {}
    for cohort in HELD["COHORTS"]:
        source = work / f"career-trends-{arm}-{cohort}"
        result.update(HELD["TRANSFERS"].validate(source / f"{cohort}.jsonl", source / f"{cohort}-lead.jsonl", cohort))
    return result


def transitions(years, minimum):
    groups = {}
    for seed in SEEDS:
        seasons = years[seed]
        rows, _ = HELD["TRANSFERS"].transitions(seasons, minimum)
        result = {}
        for row in rows:
            outgoing = seasons[row["year"] - 1][3][row["team"]]
            identity = row["year"], row["team"], row["previousTeam"], int(row["back"]), outgoing
            if identity in result:
                raise ValueError(f"Duplicate lead-back move {identity} in seed {seed}")
            result[identity] = TERMS["add_components"](seasons, row)
        groups[seed] = result
    return groups


def slopes(groups, seeds):
    rows = [row for seed in seeds for row in groups[seed].values()]
    result = {label: HELD["TRANSFERS"].slope(rows, PREDICTOR, key) for label, key in METRICS.items()}
    if result["Total"] is not None:
        total = sum(result[key] for key in METRICS if key != "Total")
        if not isclose(total, result["Total"], abs_tol=1e-12):
            raise ValueError("The component slopes must sum to the overall effect")
    return result


def interval(control, trial):
    generator = Random(314381)
    draws = {metric: [] for metric in METRICS}
    for _ in range(5000):
        sample = generator.choices(SEEDS, k=len(SEEDS))
        original, changed = slopes(control, sample), slopes(trial, sample)
        for metric in METRICS:
            if original[metric] is not None and changed[metric] is not None:
                draws[metric].append(changed[metric] - original[metric])
    for metric, values in draws.items():
        values.sort()
        draws[metric] = [values[int(q * (len(values) - 1))] for q in (.025, .975)] if values else None
    return draws


def continuing_moves(control, trial, original_years, trial_years):
    parallel, with_first_year_backs = 0, 0
    for seed in SEEDS:
        before_players = {identifier for _, identifier in original_years[seed][1][2]}
        after_players = {identifier for _, identifier in trial_years[seed][1][2]}
        first_year = before_players & after_players
        shared = control[seed].keys() & trial[seed].keys()
        parallel += len(shared)
        with_first_year_backs += sum(incoming in first_year and outgoing in first_year
                                     for _, _, _, incoming, outgoing in shared)
    return parallel, with_first_year_backs


def main(downloads, work):
    years = {arm: ledgers(downloads, work, arm) for arm in ARMS}
    original = ARMS[0]
    groups = {arm: transitions(years[arm], 100) for arm in ARMS}
    control = groups[original]
    summary = {arm: slopes(group, SEEDS) for arm, group in groups.items()}
    count = {arm: sum(map(len, group.values())) for arm, group in groups.items()}
    assert [count[arm] for arm in ARMS] == [152, 178, 174]
    assert [round(summary[arm]["Total"], 3) for arm in ARMS] == [0.402, 0.477, 0.464]
    bounds = {arm: interval(control, groups[arm]) for arm in ARMS[1:]}

    print("# Who accounts for the held-out lead-back transfer slopes\n")
    print("Lead changes require at least 100 carries. Each arm follows eight equal-length calendars "
          "and fits the same situation-adjusted club rushing change per yard of prior lead-back advantage. "
          "The alternate arms may change which players switch clubs or reach the carry threshold.\n")
    print("| Contribution | Released slope | Full relief slope | Full relief change | Half relief slope | Half relief change |")
    print("| --- | ---: | ---: | ---: | ---: | ---: |")
    for label in METRICS:
        base = summary[original][label]
        cells = [f"{base:+.3f}"]
        for arm in ARMS[1:]:
            current = summary[arm][label]
            cells.extend((f"{current:+.3f}", HELD["TRANSFERS"].fmt(current - base, bounds[arm][label])))
        print(f"| {label} | {' | '.join(cells)} |")

    print("\nIntervals resample the eight career seeds in both arms. For each observed move, "
          "lead efficiency, teammate efficiency and carry-share changes sum to the complete club change.\n")
    print("| Trial | Released moves | Trial moves | Shared move keys | Shared moves with both backs in both first-year ledgers |")
    print("| --- | ---: | ---: | ---: | ---: |")
    for arm in ARMS[1:]:
        common, first_year = continuing_moves(control, groups[arm], years[original], years[arm])
        print(f"| {HELD['LABELS'][arm]} | {count[original]} | {count[arm]} | {common} | {first_year} |")
    print("\nA shared key requires the same seed, year, origin, destination, incoming back and outgoing lead. "
          "The final column limits identity matches to backs observed in the first season of both arms, "
          "before drafted replacements enter. The complete-sample slopes describe each engine's observed movers.")


if __name__ == "__main__":
    main(*(Path(value) for value in sys.argv[1:]))
