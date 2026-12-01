"""Compare the rank/opportunity candidate with position-only estimates in independent leagues."""
import argparse
import json
import math
from pathlib import Path
from statistics import mean, median
from compare import TRAIN, HOLDOUT, SKILLS, quantile, rows_for

LATER = (59353,59417)


def estimate(landmarks, rank):
    left, right = landmarks[:2] if rank <= landmarks[1][0] else landmarks[1:]
    amount = min(1, max(0, (rank-left[0])/(right[0]-left[0])))
    return [a + (b-a)*amount for a,b in zip(left[1:],right[1:])]


def measure(records):
    train = [r for r in records if r["seed"] in TRAIN and r["origin"]=="College"]
    report = {}
    for skill in SKILLS:
        baselines = {p:median(r["change"][skill] for r in train if r["position"]==p) for p in ("K","P")}
        points = []
        for lower, upper in ((1,192),(193,240),(241,999)):
            sub = [r for r in train if lower<=r["rank"]<=upper]
            assert len(sub) >= 20
            changes = [r["change"][skill] for r in sub]
            points.append([median(r["rank"] for r in sub)] + [quantile(changes,q) for q in (0.2,0.5,0.8)])
        totals = {}
        for group in ((s,) for s in (*HOLDOUT,*LATER)):
            subset = [r for r in records if r["seed"] in group and r["origin"]=="College"]
            if not subset: continue
            checks=[]
            for r in subset:
                lo, point, hi = estimate(points,r["rank"])
                actual=r["change"][skill]
                checks.append((abs(actual),abs(baselines[r["position"]]-actual),abs(point-actual),
                               lo<=actual<=hi,math.floor(lo+0.5)-0.5<=actual<=math.floor(hi+0.5)+0.5))
            totals[group[0]] = {"records": len(subset), **dict(zip(
                ("steadyMAE","positionMAE","rankMAE","rawCoverage","wholePointCoverage"),
                (round(mean(values),4) for values in zip(*checks))))}
        report[skill] = {"rank/20th/median/80th":points,"leagues":totals}
    return report


if __name__ == "__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("root",type=Path)
    cli.add_argument("output",type=Path)
    args=cli.parse_args()
    data=[]
    for s in (*TRAIN,*HOLDOUT,*LATER):
        data.extend(rows_for(args.root/f"league-{s}"))
    out=measure(data)
    args.output.write_text(json.dumps(out,ensure_ascii=False,indent=2)+"\n",encoding="utf8")
    for k,v in out.items():
        print(k,v["rank/20th/median/80th"])
        for s,line in v["leagues"].items(): print(s,line)
