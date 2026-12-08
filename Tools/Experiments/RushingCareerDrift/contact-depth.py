"""Split recorded handoff yardage from the completed #314 and #381 career runs."""

import argparse
from math import isclose
from pathlib import Path
from runpy import run_path
from statistics import fmean

prior = run_path(str(Path(__file__).with_name("compare-escape-careers.py")))
load = prior["load"]
paired_estimate = prior["paired_estimate"]
SEEDS = prior["SEEDS"]

HANDOFFS = ("Other handoffs", "Option handoffs")
OUTCOMES = ("held", "escaped", "uncharted")
YARDAGE = ("Before first contact", "After held contact", "After escaped contact",
           "No first-contact record", "Contact with distance missing")


def handoff(season):
    groups = [season["rushing"][kind] for kind in HANDOFFS]
    for group in groups:
        outcomes = group["byFirstContact"]
        if outcomes.keys() - set(OUTCOMES):
            raise ValueError(f"Unknown contact outcome {outcomes.keys() - set(OUTCOMES)}")
        for total, category in (("runs", "runs"), ("yards", "yards"), ("carryContact", "chartedDistance"),
                                ("yardsBeforeContact", "yardsBeforeContact"), ("yardsAfterContact", "yardsAfterContact")):
            if group[total] != sum(row[category] for row in outcomes.values()):
                raise ValueError(f"Handoff total {total} disagrees with its contact groups")
        if outcomes.get("uncharted", {}).get("chartedDistance", 0):
            raise ValueError("A carry without a contact record has recorded contact depth")

    def count(key):
        return sum(group[key] for group in groups)

    def count_outcome(outcome, key):
        return sum(group["byFirstContact"].get(outcome, {}).get(key, 0) for group in groups)

    runs = count("runs")
    recorded = count("carryContact")
    no_contact = count_outcome("uncharted", "yards")
    no_contact_runs = count_outcome("uncharted", "runs")
    before = count("yardsBeforeContact")
    after = count("yardsAfterContact")
    no_distance_yards = count("yards") - before - after - no_contact
    if not (0 < recorded <= runs and 0 < no_contact_runs <= runs - recorded
            and 0 <= count("contactBeforeLine") <= recorded
            and season["backfield"]["carries"] <= runs <= season["rushing"]["All designed runs"]["runs"]):
        raise ValueError("Handoff count or contact count falls outside its parent group")
    metrics = {
        "Yards per handoff": count("yards") / runs,
        "Before first contact": before / runs,
        "After held contact": count_outcome("held", "yardsAfterContact") / runs,
        "After escaped contact": count_outcome("escaped", "yardsAfterContact") / runs,
        "No first-contact record": no_contact / runs,
        "Contact with distance missing": no_distance_yards / runs,
        "Contact depth recorded (%)": 100 * recorded / runs,
        "No first-contact record (%)": 100 * no_contact_runs / runs,
        "Yards per handoff without first-contact record": no_contact / no_contact_runs,
        "First-contact depth (yards)": before / recorded,
        "Contact at or behind line (%)": 100 * count("contactBeforeLine") / recorded,
        "Handoffs in contact breakdown": runs,
        "Handoffs outside RB subset (%)": 100 * (runs - season["backfield"]["carries"]) / runs,
    }
    if not isclose(metrics["Yards per handoff"], sum(metrics[key] for key in YARDAGE), abs_tol=1e-12):
        raise ValueError("The five components must add to observed yards per handoff")
    return metrics


def split_change(old, new, total, share, yardage):
    before_rate, after_rate = (sample[share] / 100 for sample in (old, new))
    before_yards, after_yards = (sample[yardage] for sample in (old, new))
    frequency = (after_rate - before_rate) * fmean((before_yards, after_yards))
    distance = (after_yards - before_yards) * fmean((before_rate, after_rate))
    if not isclose(frequency + distance, new[total] - old[total], abs_tol=1e-12):
        raise ValueError(f"Distance and frequency must reconcile for {total}")
    return frequency, distance


def averages(data, age, key):
    return fmean(data[seed, age][key] for seed in SEEDS)


def comparison(old, new, age, key):
    return paired_estimate([new[seed, age][key] - old[seed, age][key] for seed in SEEDS])


def cell(result):
    low, high = result["interval"]
    return f'{result["mean"]:+.3f} [{low:+.4f}, {high:+.4f}]'


def render(released, wrap, escape):
    print("| Metric | Main, season 1 | Main, season 6 | First-wrap trial vs main, season 6 | Full escape trial vs main, season 6 |")
    print("| --- | ---: | ---: | ---: | ---: |")
    for key in ("Yards per handoff", *YARDAGE, "Contact depth recorded (%)", "First-contact depth (yards)",
                "Contact at or behind line (%)", "No first-contact record (%)",
                "Yards per handoff without first-contact record"):
        print(f"| {key} | {averages(released, 1, key):.3f} | {averages(released, 6, key):.3f}"
              f" | {cell(comparison(released, wrap, 6, key))} | {cell(comparison(released, escape, 6, key))} |")
    print("\n| Comparison | Recorded depth frequency | Average recorded depth | No recorded contact frequency | Average yards without recorded contact |")
    print("| --- | ---: | ---: | ---: | ---: |")
    for label, pairs in (
        ("Main, season 6 minus season 1", [(released[s, 1], released[s, 6]) for s in SEEDS]),
        ("First-wrap trial vs main, season 6", [(released[s, 6], wrap[s, 6]) for s in SEEDS]),
        ("Full escape trial vs main, season 6", [(released[s, 6], escape[s, 6]) for s in SEEDS]),
    ):
        recorded = [split_change(old, new, "Before first contact", "Contact depth recorded (%)",
                                 "First-contact depth (yards)") for old, new in pairs]
        uncharted = [split_change(old, new, "No first-contact record", "No first-contact record (%)",
                                  "Yards per handoff without first-contact record") for old, new in pairs]
        columns = (*zip(*recorded), *zip(*uncharted))
        print(f"| {label} | " + " | ".join(cell(paired_estimate(column)) for column in columns) + " |")
    print()
    for label, data in (("Main", released), ("First-wrap trial", wrap), ("Full escape trial", escape)):
        runs = sum(row["Handoffs in contact breakdown"] for row in data.values())
        outside = fmean(row["Handoffs outside RB subset (%)"] for row in data.values())
        print(f"{label} has {runs:,} tabulated handoffs across {len(data)} seasons, with an average of {outside:.2f}%"
              " above the running-back-only counts per season.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifacts", type=Path, help="unpacked cohort artifacts from the two hosted runs")
    args = parser.parse_args()
    released, wrap, escape = ({key: handoff(row) for key, row in load(args.artifacts, arm).items()}
                             for arm in ("released-474", "first-wrap", "escape-trial"))
    render(released, wrap, escape)


if __name__ == "__main__":
    main()
