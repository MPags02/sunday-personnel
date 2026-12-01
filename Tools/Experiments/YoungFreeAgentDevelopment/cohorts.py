"""Collect spring quarterback observations from ordinary calendars or report a frozen cohort."""
import argparse
import json
import lzma
import runpy
import tempfile
from pathlib import Path
from statistics import median

REFERENCE = (351183, 683947, 219607)
HOLDOUT = (714229, 930541)


def collect(executable, destination, seed, springs):
    runtime = runpy.run_path(str(Path(__file__).resolve().parents[3] / "Windows/test-offer-comparison.py"))
    with tempfile.TemporaryDirectory() as tmp:
        where = Path(tmp)
        with runtime["engine"](executable, where) as send:
            page = send("new", seed=seed)
            disk = where / (page["careerID"] + ".career")
            send("job", key=page["rows"][0]["key"])
            observations = {}
            for index in range(springs):
                send("seasonEnd")
                page = send("retention")
                if runtime["read_career"](disk, include_history=False).get("userClub") is None:
                    send("job", key=page["rows"][0]["key"])
                send("freeAgency")
                game = runtime["read_career"](disk, include_history=False)
                market = game["market"]
                pool = {p["id"] for p in market["freeAgents"]}
                people = {p["id"]: p for p in market["freeAgents"]}
                for club in game["clubs"]:
                    people.update((p["id"], p) for p in club["players"])
                for key in ("injured", "practice"):
                    for club in ((market.get("reserves") or {}).get(key) or {}).values():
                        for player in club:
                            if "id" in player:
                                people[player["id"]] = player
                year = game["year"] + 1
                observations[year] = [
                    [p["id"], p["age"], p["id"] in pool, p["skills"]["awareness"],
                     market.get("lastSeason", {}).get(str(p["id"]), {}).get("attempts", 0)]
                    for p in sorted(people.values(), key=lambda p: p["id"]) if p["position"] == "QB"
                ]
                if index + 1 == springs:
                    break
                for _ in range(6):
                    send("resolve")
                page = send("draft")
                while page["phase"] == "Draft":
                    page = send("pick", screen="Scouting", key=page["rows"][0]["key"])
                send("finishPreseason")
                send("camp")
                send("next")
        with lzma.open(destination, "wt", encoding="utf-8") as out:
            json.dump({seed: observations}, out, separators=(",", ":"))


def enroll(springs, free_agents):
    years = {int(year): {p[0]: p for p in people} for year, people in springs.items()}
    seen = set()
    rows = []
    unavailable = 0
    for year, players in sorted(years.items()):
        if year + 2 not in years:
            continue
        for key, (_, age, entering, awareness, _) in players.items():
            if key in seen or not 22 <= age <= 25 or (free_agents and not entering):
                continue
            seen.add(key)
            first = years[year + 1].get(key)
            second = years[year + 2].get(key)
            if first is None or second is None:
                unavailable += 1
                continue
            rows.append((first[4] + second[4], second[3] - awareness))
    return rows, unavailable


def describe(cases, seeds, free_agents):
    groups = [[], [], []]
    unavailable = 0
    for seed in seeds:
        rows, missing = enroll(cases[str(seed)], free_agents)
        unavailable += missing
        for attempts, change in rows:
            group = 0 if attempts <= 50 else (1 if attempts < 400 else 2)
            groups[group].append(change)
    return {"unavailable": unavailable, "bands": [
        {"n": len(changes), "medianGain": round(median(changes), 2) if changes else None}
        for changes in groups
    ]}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_subparsers(dest="action", required=True)
    take = actions.add_parser("collect")
    take.add_argument("executable", type=Path)
    take.add_argument("output", type=Path)
    take.add_argument("seed", type=int, choices=REFERENCE + HOLDOUT)
    report = actions.add_parser("report")
    report.add_argument("source", type=Path, nargs="+")
    args = parser.parse_args()
    if args.action == "collect":
        collect(args.executable, args.output, args.seed, 9 if args.seed in REFERENCE else 7)
    else:
        games = {}
        for source in args.source:
            with lzma.open(source, "rt", encoding="utf-8") as stream:
                games.update(json.load(stream))
        for name, seeds in [("Reference", REFERENCE), ("Held out", HOLDOUT)]:
            for free, label in [(False, "all young QBs"), (True, "spring free agents")]:
                print(name, label, json.dumps(describe(games, seeds, free)))
