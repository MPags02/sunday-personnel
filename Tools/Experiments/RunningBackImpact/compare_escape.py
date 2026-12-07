"""Compare the escape calibration on identical opening-roster schedules."""
import json
from pathlib import Path
from statistics import fmean
import sys

from compare_traits import COHORTS, outcomes


def compare(control, trial):
    seed_ids = {str(seed) for cohort in COHORTS.values() for seed in cohort}
    schedules = (control["fixtureDigests"], trial["fixtureDigests"])
    if schedules[0] != schedules[1] or set(schedules[0]) != seed_ids:
        raise ValueError("Expected matched fixtures across the original six seeds")
    for arm in (control, trial):
        if set(arm["seeds"]) != seed_ids or any(
            set(rows) != {"opening"} or rows["opening"]["clubGames"] != 544
            for rows in arm["seeds"].values()
        ):
            raise ValueError("Expected one complete opening-roster schedule per seed")

    print("# Pro running-back escape trial\n")
    print(f"Control: {control['engineRevision']}. Trial: {trial['engineRevision']}.\n")
    for name, cohort in COHORTS.items():
        print(f"## {name}\n")
        arms = [[report["seeds"][str(seed)]["opening"] for seed in cohort] for report in (control, trial)]
        print("| Metric | Control | Trial | Paired change |")
        print("| --- | ---: | ---: | ---: |")

        def show(label, extract):
            old, new = [[extract(row) for row in arm] for arm in arms]
            delta = fmean(after - before for before, after in zip(old, new))
            print(f"| {label} | {fmean(old):.3f} | {fmean(new):.3f} | {delta:+.3f} |")

        for label, key in (
            ("Raw spread", "rawSpread"), ("Situation-adjusted spread", "adjustedSpread"),
            ("League YPC", "yardsPerCarry"), ("Bottom-quartile YPC", "bottomQuartile"),
            ("Points per club-game", "points"), ("After-contact variance", "afterChartedContact"),
        ):
            show(label, lambda row: outcomes(row)[key])
        show("20+ carries per 100 attempts", lambda row: 100 * row["counts"]["gains20Plus"] / row["counts"]["backCarries"])
        show("Fumbles per 100 attempts", lambda row: 100 * row["counts"].get("fumbles", 0) / row["counts"]["backCarries"])
        show("Escapes per 100 charted contacts",
             lambda row: 100 * row["chartYardsAfterContact"]["chartedEscaped"]["carries"] / row["chartedContact"])
        for label, category in (("Held YAC", "chartedHeld"), ("Escaped YAC", "chartedEscaped")):
            show(label, lambda row: row["chartYardsAfterContact"][category]["yards"] /
                 row["chartYardsAfterContact"][category]["carries"])
        print()


if __name__ == "__main__":
    compare(*(json.loads(Path(path).read_text()) for path in sys.argv[1:]))
