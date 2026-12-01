"""Hold out whole careers, compare two-year kicking development to assuming no change."""
import argparse
from collections import Counter, defaultdict
import json
import math
from pathlib import Path
from statistics import mean, median

from record import read_career

TRAIN = (38701, 38719, 39137)
HOLDOUT = (48907, 48941, 49223)
SKILLS = ("power", "technique")


def quantile(items, probability):
    s = sorted(items)
    pos = probability * (len(s) - 1)
    i = math.floor(pos)
    return s[i] + (pos-i) * (s[min(i+1,len(s)-1)] - s[i])


def work(p, line):
    return line.get("fieldGoalAttempts",0) if p == "K" else (line.get("punting") or {}).get("punts",0)


def rows_for(directory):
    data = json.loads((directory/"seasons.json").read_text(encoding="utf8"))
    save, = (directory/"career").glob("*.career")
    state = read_career(save,include_history=False)
    # The immutable college files supply the same dates, including undrafted players.
    # Reading them at the end also allows a previously captured class to be rechecked.
    files = list(state["draftArchive"].values())
    seen = set()
    rows = []
    for year, spring in sorted(data["spring"].items()):
        y = int(year)
        if str(y+1) not in data["snapshots"]:
            continue
        draft = [{**f["athlete"], "rank":f["publicRank"], "slot":f.get("draftSlot"),"year":y,"origin":"College"}
                 for f in files if f.get("collegeClassYear") == y and f["athlete"]["position"] in ("K","P")]
        market = [{**p,"year":y,"origin":"Free agent","prior":work(p["position"],p["work"])}
                  for p in spring["market"].values() if p["id"] not in seen]
        seen.update(p["id"] for p in market)
        for p in draft+market:
            key = str(p["id"])
            first = data["snapshots"][str(y)].get(key)
            last = data["snapshots"][str(y+1)].get(key)
            status = last["status"] if last else "absent"
            changes = ({skill:round(last["skills"][skill]-p["skills"][skill],4) for skill in SKILLS}
                       if last and status != "retired" else {})
            rows.append({k:p[k] for k in ("id","name","age","position","year","origin","prior","rank","slot") if k in p}
                        | {"seed":data["seed"], "status":status,"change":changes,
                           "outcomes":[{"year":season,"status":q["status"],"work":q["work"]} if q else None
                                       for season,q in ((y,first),(y+1,last))]})
    return rows


def age_band(row):
    if row["origin"] == "College":
        return "draft"
    age = row["age"]
    return "25–29" if age < 30 else "30–33" if age < 34 else "34+"


def keys(row):
    age = age_band(row)
    pos = row["position"]
    if row["origin"] == "College":
        return ["draft", "draft/" + pos, "draft/"+pos+("/top224" if row["rank"] <= 224 else "/later")]
    return ["market","market/"+age, "market/"+age+"/"+pos]


def compare(directories):
    all_rows = [r for d in directories for r in rows_for(d)]
    calibration = defaultdict(list)
    held = defaultdict(list)
    for r in all_rows:
        groups = calibration if r["seed"] in TRAIN else held
        for key in keys(r):
            groups[key].append(r)
    results = {}
    for group, training in sorted(calibration.items()):
        testing = held.get(group,[])
        sample = [r for r in training if r["change"]]
        observed = [r for r in testing if r["change"]]
        if not sample or not observed:
            continue
        scores = {}
        for skill in SKILLS:
            train = [r["change"][skill] for r in sample]
            lo, point, hi = [quantile(train,q) for q in (0.2,0.5,0.8)]
            # Use the same integer labels a fan would see. Keep exact outcomes for scoring.
            rounded_lo, rounded_hi = round(lo), round(hi)
            def check(group):
                ds = [r["change"][skill] for r in group]
                if not ds: return {}
                return {"n":len(ds),"errorWhenSteady":round(mean(abs(v) for v in ds),3),
                        "errorForecast":round(mean(abs(v-point) for v in ds),3),
                        "insideRaw":round(mean(lo<=v<=hi for v in ds),3),
                        "insideWholePointInterval":round(mean(rounded_lo-0.5<=v<=rounded_hi+0.5 for v in ds),3)}
            scores[skill] = {"20/50/80":[round(v,2) for v in (lo,point,hi)],"display":[rounded_lo,rounded_hi],
                             "all":check(observed),"bySeed":{s:check([r for r in observed if r["seed"]==s]) for s in HOLDOUT},
                             "byTwoYearWork":{k:check([r for r in observed if (
                                 sum(work(r["position"],s["work"]) for s in r["outcomes"] if s)>0)==active])
                                 for k,active in (("had assignment",True),("no recorded assignment",False))}}
        results[group] = {"training":len(sample),"holdout":len(observed),
                          "holdoutRetiredOrMissing":len(testing)-len(observed),"skills":scores}
    return all_rows, results


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("root",type=Path)
    cli.add_argument("results",type=Path)
    cli.add_argument("--rows",type=Path)
    args = cli.parse_args()
    rows,results = compare([args.root/f"league-{s}" for s in TRAIN+HOLDOUT])
    args.results.write_text(json.dumps(results,indent=2,ensure_ascii=False)+"\n",encoding="utf8")
    if args.rows:
        args.rows.write_text(json.dumps(rows,ensure_ascii=False)+"\n",encoding="utf8")
    print("Two-year eligible records", len(rows), Counter(r["origin"] for r in rows))
    for group,res in results.items():
        print(group,res["training"],res["holdout"],res["holdoutRetiredOrMissing"],
              [(k,t["display"],t["all"]["errorWhenSteady"],t["all"]["errorForecast"],t["all"]["insideRaw"])
               for k,t in res["skills"].items()])
