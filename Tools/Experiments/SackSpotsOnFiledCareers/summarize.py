"""Summarize the matched inputs, tracked gamebooks, and normal reopened career checks."""
import argparse
import json
import statistics
from pathlib import Path


def load(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def losses(rows, key):
    values = [r[key] for r in rows]
    return dict(n=len(values), yards=sum(values), mean=round(statistics.mean(values),2),
                short=sum(v <= 2 for v in values), long=sum(v >= 10 for v in values), maximum=max(values))


def run(folder):
    paired, safety_examples, totals = {}, [], []
    names = {"bayou":"Leandro Bishop", "independent":"Gabriel Emery"}
    for name, qb in names.items():
        data = load(folder / f"same-sack-spot-{name}.json")
        rows = data["sacks"]
        pairs = {"all_8_calendars":rows,
                 "filed_qb":[r for r in rows if r["rep"] == 0 and r["qb"] == qb],
                 "filed_other_passers":[r for r in rows if r["rep"] == 0 and r["qb"] != qb]}
        paired[name] = dict(passSnaps=data["passSnaps"], groups={k:dict(before=losses(v,"before"),
            after=losses(v,"after"), differentFinisher=sum(r["finisher"] != r["revisedFinisher"] for r in v))
            for k,v in pairs.items()})
        totals.extend(rows)
        safety_examples.extend(dict(r,league=name) for r in rows if r["after"] == r["field"] and r["finish"] < r["field"])
    tracking = load(folder / "named-physical-nfl-at-pressure.json")
    groups = {"short":[p for p in tracking if p["loss"] <= 2], "other":[p for p in tracking if 2 < p["loss"] < 10],
              "long":[p for p in tracking if p["loss"] >= 10]}
    filed = {}
    for variant in ["control","spot"]:
        filed[variant] = {}
        for save in ["bayou-career","independent-league"]:
            arm = load(folder/f"reopen-{variant}-{save}.json")
            filed[variant][save] = arm
    witnesses = [r for r in tracking if (r["game"],r["play"]) in {
        ("2021092613","3182"),("2021100311","3887"),("2021091200","4346"),("2021091203","601")}]
    return dict(paired=paired, bothCalendars=dict(passSnaps=sum(p["passSnaps"] for p in paired.values()),
        before=losses(totals,"before"), after=losses(totals,"after"),
        goalCrossingsByRounding=sum(r["after"]==r["field"] for r in totals), falseSafeties=safety_examples),
        tracked={k:dict(n=len(v), namedFinisher=sum(bool(p["finishers"]) for p in v),
            initialRusherCredited=sum(p["credited"] for p in v),
            medians={x:round(statistics.median(p[x] for p in v),2) for x in ["at","stop","pressure","finish","after"]})
            for k,v in groups.items()}, trackedExamples=witnesses, windows=filed)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    args.output.write_text(json.dumps(run(args.folder), indent=2,ensure_ascii=False)+"\n",encoding="utf8")
