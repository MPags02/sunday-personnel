"""Compare the bounded wrap against the unmodified engine over the original paired seasons."""
import json
from math import sqrt
from pathlib import Path
from statistics import fmean
import sys


def paired_summary(control, trial):
    groups = {"Development": [31401, 31402, 31403], "Independent": [31411, 31412, 31413]}
    expected = {str(seed) for seeds in groups.values() for seed in seeds}
    if set(control["seeds"]) != expected or set(trial["seeds"]) != expected:
        raise ValueError("Both arms must cover the original six seasons")
    print("# Run-wrap strength trial")
    print()
    print(f"Control: {control['engineRevision']}  ")
    print(f"Trial: {trial['engineRevision']}")
    print()
    for name, seeds in groups.items():
        print(f"## {name}")
        print()
        print("| Roster arm | Remaining raw SD | Remaining adjusted SD | YPC | Lowest quartile YPC | Points/team-game |")
        print("| --- | --- | --- | --- | --- | --- |")
        for roster in ("opening", "halfPower", "halfPowerSpeedAwareness"):
            rows = [[arm["seeds"][str(seed)][roster] for seed in seeds] for arm in (control, trial)]
            values = []
            for field in ("rawClubYPCSD", "adjustedClubYPCSD"):
                values.append([sqrt(fmean(row[field]["remaining"] ** 2 for row in cohort)) for cohort in rows])
            for field in ("backYPC", "lowestQuartileClubYPC", "pointsPerClubGame"):
                values.append([fmean(row[field] for row in cohort) for cohort in rows])
            cells = " | ".join(f"{old:.3f} → {new:.3f}" for old, new in values)
            print(f"| {roster} | {cells} |")
        print()
        print("| Opening rosters | 3 YPC or less clubs | Charted held YAC | Charted escaped YAC | 20+ carries |")
        print("| --- | --- | --- | --- | --- |")
        for arm_name, arm in (("Control", control), ("Trial", trial)):
            rows = [arm["seeds"][str(seed)]["opening"] for seed in seeds]
            low = sum(row["clubsAtOrBelowThreeYPC"] for row in rows)
            tails = sum(row["counts"]["gains20Plus"] for row in rows)
            cuts = []
            for kind in ("chartedHeld", "chartedEscaped"):
                shape = [row["chartYardsAfterContact"][kind] for row in rows]
                cuts.append(sum(row["yards"] for row in shape) / sum(row["carries"] for row in shape))
            print(f"| {arm_name} | {low} | {cuts[0]:.3f} | {cuts[1]:.3f} | {tails} |")
        print()
    print("Original NFL comparison: 0.289 raw and 0.340 situation-adjusted remaining club SD.")


if __name__ == "__main__":
    paired_summary(*(json.loads(Path(path).read_text()) for path in sys.argv[1:]))
