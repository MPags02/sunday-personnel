"""Summarize completed fixture calendars and match individual throw inputs across builds."""
import argparse
from collections import Counter
import json
from pathlib import Path


OFFSETS = [0, 28523, 51499, 90719, 117353, 130021, 206209, 778831]
FIT_OFFSETS = [0, 51499]
DEPTHS = ["behind line", "0-5", "6-12", "13-19", "20+"]


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def matched(directory, arm, offset):
    before = read(directory / f"exact-original-{offset}.json")
    after = read(directory / f"exact-{arm}-{offset}.json")
    common = before.keys() & after.keys()
    change = Counter()
    for key in common:
        a, b = before[key], after[key]
        assert a[:4] == b[:4], (a,b)
        change[f"{a[6]} to {b[6]}"] += 1
    return dict(before=len(before), after=len(after), matched=len(common), outcomes=dict(change))


def league(directory, arm):
    runs = [read(directory / f"calendar-{arm}-{offset}.json") for offset in OFFSETS]
    keys = ["fixtures", "throws", "weak intercepted", "strong intercepted", "weak caught", "strong caught",
            "league INT", "league PBU", "league attempts", "league points", "league passing yards", "league passing TD"]
    return {key: [run.get(key,0) for run in runs] for key in keys}


def seasons(directory, prefix):
    output = []
    for club in [3,13]:
        for role in ["control", "promoted"]:
            run = read(directory / f"{prefix}-{club}-{role}.json")
            corners = {name: {key: p["season"].get(key, 0) for key in ("snaps", "interceptionsMade", "passBreakups")}
                       for name,p in run["corners"].items()}
            output.append(dict(team=run["team"], promoted=run["promoted"], corners=corners,
                               teamINT=run["league"][str(club)]["interceptions"],
                               leagueINT=sum(line["interceptions"] for line in run["league"].values()),
                               opponentYards=sum(week["opponentPassYards"] for week in run["weekly"])))
    return output


def depth_table(directory):
    sim = Counter()
    for offset in OFFSETS:
        sim.update(read(directory / f"field-depth-{offset}.json"))
    real = read(directory / "nfl-field-depth.json")
    out = {}
    for table, prefix in [("depth", "depth "), ("fieldDepth", "field depth ")]:
        for label in DEPTHS:
            recorded = Counter()
            for year in real:
                recorded.update(year[table][label])
            game = {key: sim[prefix + label + " " + key] for key in recorded}
            out.setdefault(table, {})[label] = {"released": game, "NFL": dict(recorded)}
    return out


def sweep(directory):
    counts = Counter()
    for offset in FIT_OFFSETS:
        original = read(directory / f"exact-original-{offset}.json")
        trial = read(directory / f"sweep-{offset}.json")
        for key in original.keys() & trial.keys():
            a, b = original[key], trial[key]
            if len(b) <= 7:
                continue
            counts["eligible"] += 1
            counts["eligible hands sum"] += float(b[7])
            counts["old picks"] += a[6] == "intercepted"
            for delta, result in zip([0, 4, 8, 12, 16, 20], b[8:]):
                counts[f"offset {delta} picks"] += result == "intercepted"
    return dict(counts)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--arms", nargs="+", default=["candidate"])
    args = parser.parse_args()
    results = {"calendarOffsets": OFFSETS, "fitOffsets": FIT_OFFSETS, "throwDepth": depth_table(args.directory),
               "opportunitySweep": sweep(args.directory), "league": {"released": league(args.directory,"original")},
               "ordinarySeasons": {"released": seasons(args.directory, "club")}, "sameThrows": {}}
    for arm in args.arms:
        results["league"][arm] = league(args.directory, arm)
        results["ordinarySeasons"][arm] = seasons(args.directory, arm)
        results["sameThrows"][arm] = {n: matched(args.directory,arm,n) for n in FIT_OFFSETS}
    args.output.write_text(json.dumps(results, indent=2), encoding="utf-8")
