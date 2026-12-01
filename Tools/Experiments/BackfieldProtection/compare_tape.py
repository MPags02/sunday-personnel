"""Check from public scout files how the new read transfers to the same six pro opponents."""
import argparse
import json
from pathlib import Path
from statistics import linear_regression,mean


def score(path):
    rows=json.loads(path.read_text(encoding="utf8"))
    def rate(r):
        return r["proContacts"]/r["proPickups"]
    groups={}
    for label in sorted({r["takeaway"] for r in rows}):
        subset=[r for r in rows if r["takeaway"]==label]
        groups[label]={"prospects":len(subset),"collegeAssignments":sum(r["collegePickups"] for r in subset),
                       "proAssignments":sum(r["proPickups"] for r in subset),"proContacts":sum(r["proContacts"] for r in subset),
                       "boughtReleases":sum(r["boughtReleases"] for r in subset),"teamSacks":sum(r["sacksOnTeam"] for r in subset)}
    errors={"before":[],"after":[]}
    by_seed={}
    for seed in sorted({r["seed"] for r in rows}):
        train=[r for r in rows if r["seed"]!=seed]
        held=[r for r in rows if r["seed"]==seed]
        pair={}
        for grade in errors:
            slope,intercept=linear_regression([r[grade] for r in train],[rate(r) for r in train])
            league=[abs(rate(r)-intercept-slope*r[grade]) for r in held]
            errors[grade].extend(league)
            pair[grade]=round(100*mean(league),3)
        by_seed[seed]=pair
    return {"players":len(rows),"proAssignedRushes":sum(r["proPickups"] for r in rows),"byRead":groups,
            "leaveOneClassOutMeanAbsoluteErrorPercentagePoints":{k:round(100*mean(v),3) for k,v in errors.items()},
            "perLeague":by_seed}


if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("rows",type=Path)
    cli.add_argument("output",type=Path)
    a=cli.parse_args()
    measures=score(a.rows)
    a.output.write_text(json.dumps(measures,ensure_ascii=False,indent=2)+"\n",encoding="utf8")
    print(measures["players"],measures["proAssignedRushes"],measures["leaveOneClassOutMeanAbsoluteErrorPercentagePoints"])
