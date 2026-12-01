"""Check role exposure, age, retirement and forecast errors in ordinary spring markets."""
import argparse
from collections import Counter
import json
from pathlib import Path
from statistics import mean, median

from compare import HOLDOUT, SKILLS, TRAIN, age_band, rows_for
from rank_controls import LATER
from record import read_career


def exposure(row):
    if row["prior"] == 0:
        return "no attempts"
    if row["prior"] >= (20 if row["position"] == "K" else 35):
        return "regular workload"
    return "limited attempts"


def check(root):
    rows = []
    games = 0
    for seed in (*TRAIN,*HOLDOUT,*LATER):
        directory = root/f"league-{seed}"
        rows += rows_for(directory)
        name, = (directory/"career").glob("*.career")
        state = read_career(name,include_history=False)
        finished = sorted((s for s in state["history"] if 2026<=s["year"]<=2030),key=lambda s:s["year"])
        assert [s["year"] for s in finished] == list(range(2026,2031))
        for season in finished:
            clubs = season["standings"]
            assert len(clubs)==32 and all(c["wins"]+c["losses"]+c["ties"]==17 for c in clubs)
            games += sum(c["wins"]+c["losses"]+c["ties"] for c in clubs)//2
    vets=[r for r in rows if r["origin"]=="Free agent"]
    training=[r for r in vets if r["seed"] in TRAIN and r["change"]]
    report={}
    for sample, seeds in (("initial holdout",HOLDOUT),("confirmation",LATER)):
        held=[r for r in vets if r["seed"] in seeds]
        checks={}
        for band in ("25–29","30–33","34+"):
            study=[r for r in training if age_band(r)==band]
            cohort=[r for r in held if age_band(r)==band]
            projections={k:median(r["change"][k] for r in study) for k in SKILLS}
            checks[band]={"entries":len(cohort),"retired":sum(r["status"]=="retired" for r in cohort),
                          "missing":sum(r["status"]=="absent" for r in cohort),
                          "finishedWithWeakerLeg":sum(r["change"]["power"]<0 for r in cohort if r["change"]),
                          "completedComparisons":sum(bool(r["change"]) for r in cohort),"byPriorOpportunities":{}}
            for workload in ("no attempts","limited attempts","regular workload"):
                supported=[r for r in cohort if r["change"] and exposure(r)==workload]
                if not supported:
                    continue
                measures={}
                for k in SKILLS:
                    changes=[r["change"][k] for r in supported]
                    measures[k]={"steadyMAE":round(mean(abs(v) for v in changes),3),
                                 "ageMedianMAE":round(mean(abs(v-projections[k]) for v in changes),3)}
                checks[band]["byPriorOpportunities"][workload]={"n":len(supported),"errors":measures}
        report[sample]=checks
    return {"verifiedCompletedRegularSeasonGames":games,"allEntries":dict(Counter(r["origin"] for r in rows)),"market":report}


if __name__ == "__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("root",type=Path)
    cli.add_argument("output",type=Path)
    args=cli.parse_args()
    report=check(args.root)
    args.output.write_text(json.dumps(report,ensure_ascii=False,indent=2)+"\n",encoding="utf8")
    print(report["verifiedCompletedRegularSeasonGames"],"games",report["allEntries"])
