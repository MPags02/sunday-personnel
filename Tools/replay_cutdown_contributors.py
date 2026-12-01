"""Draft late-round reserves and preserve their three real exhibitions and proposed 53."""
import argparse
import json
from pathlib import Path
import re
import shutil

from replay_tight_end_careers import advance_market, choose, pickable, read_career, session


def write(path, data):
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False), encoding="utf8")


def explore(engine, root, seed):
    folder = root / str(seed)
    folder.mkdir(parents=True, exist_ok=False)
    with session(engine, folder) as send:
        jobs = send("new", seed=seed)
        career = jobs["careerID"]
        office = send("job", key=jobs["rows"][0]["key"])
        save = folder / (career + ".career")
        send("seasonEnd")
        advance_market(send)
        board = send("draft")
        picks = []
        positions = ["OT", "QB", "EDGE", "CB", "WR", "CB", "S"]
        while board.get("phase") == "Draft":
            number = int(re.search(r"Round (\d+)", board["subtitle"]).group(1))
            pool = pickable(board)
            pick = choose(pool, [positions[number - 1]])
            picks.append({"number": board["subtitle"], "key": pick["key"], "cells": pick["cells"]})
            board = send("pick", screen="Scouting", key=pick["key"])
        write(folder / "picks.json", picks)
        shutil.copyfile(save, folder / "before-camp.career")
        cut = send("view", screen="Cutdown")
        write(folder / "before.json", cut)
        games = []
        for week in range(1, 4):
            send("preseason")
            state = read_career(save, include_history=False)
            box = state["latestGame"]
            games.append({"home": box["homeID"], "away": box["awayID"],
                          "score": [box["homePoints"], box["awayPoints"]],
                          "players": box["players"]})
            if week == 3:
                shutil.copyfile(save, folder / "before-cuts.career")
        cut = send("view", screen="Cutdown")
        write(folder / "cuts.json", cut)
        write(folder / "games.json", games)
        print(seed, career, state["clubs"][state["userClub"]]["name"], flush=True)
        for pick in picks:
            row = next(r for r in cut["rows"] if r["key"] == pick["key"])
            print(pick["number"].split(" · ")[0], row["key"], row["cells"], row["detail"][:340], flush=True)


def compete(engine, root, seed):
    case = root / str(seed)
    folder = case / "challenge"
    folder.mkdir()
    start = case / "before-camp.career"
    state = read_career(start, include_history=False)
    career = state["id"]
    save = folder / (career + ".career")
    shutil.copyfile(start, save)
    with session(engine, folder, career) as send:
        pool = send("view", screen="Free agents")
        offers = []
        for position, count in (("CB", 2), ("S", 1)):
            group = []
            for row in pool["rows"]:
                offer = next((a for a in row.get("actions", []) if a["code"] == "offer"), None)
                if row["cells"][1] != position or not offer or offer.get("fixedYears"):
                    continue
                if 1400 <= offer["annual"] <= 6500:
                    group.append((row, offer))
            for row, offer in group[:count]:
                pay = offer["annual"] + 500
                send("offer", screen="Office", key=row["key"], annual=pay, years=1, guaranteed=pay, option="Even")
                offers.append((row["key"], row["cells"], pay))
        pool = send("view", screen="Scouting")
        for row in pool["rows"]:
            if row["cells"][1] in ("CB", "S", "WR"):
                offer = row["actions"][0]
                send("offer", screen="Office", key=row["key"], annual=750, years=3, guaranteed=250, option="Even")
                offers.append((row["key"], row["cells"], 750))
        games = []
        for _ in range(3):
            send("preseason")
            state = read_career(save, include_history=False)
            game = state["latestGame"]
            games.append({"score": [game["homePoints"], game["awayPoints"]], "home": game["homeID"],
                          "away": game["awayID"], "players": game["players"], "events": game["events"]})
        page = send("view", screen="Cutdown")
        write(folder / "offers.json", offers)
        write(folder / "games.json", games)
        write(folder / "cuts.json", page)
        shutil.copyfile(save, folder / "before-cuts.career")
        print(seed, page["subtitle"])
        for row in page["rows"]:
            if row["cells"][1] in ("CB", "S", "WR"):
                print(row["key"], *row["cells"], row["detail"][:170], flush=True)


def follow(engine, root, seed, key, protected):
    case = root / str(seed) / "challenge"
    folder = case / ("protect-" + key if protected else "release-" + key)
    folder.mkdir()
    start = case / "before-cuts.career"
    state = read_career(start, include_history=False)
    career = state["id"]
    save = folder / (career + ".career")
    shutil.copyfile(start, save)
    def by_key(page):
        return {r["key"]: r for r in page.get("rows", [])}
    def active(page):
        return {k for k, r in by_key(page).items() if r["cells"][2] != "Release"}
    def membership():
        state = read_career(save, include_history=False)
        places = [t["name"] for t in state["clubs"] if any(str(p["id"]) == key for p in t["players"])]
        return {"week": state["week"], "active": places}
    result = {"seed": seed, "id": key, "protected": protected}
    with session(engine, folder, career) as send:
        original = send("view", screen="Cutdown")
        result["before"] = by_key(original)[key]
        plan = send("protect", key=key, screen="Cutdown") if protected else original
        result["removed"] = [by_key(original)[k]["cells"] for k in sorted(active(original) - active(plan))]
        result["added"] = [by_key(plan)[k]["cells"] for k in sorted(active(plan) - active(original))]
        result["notice"] = plan.get("notice")
        result["after"] = by_key(plan)[key]
        result["subtitle"] = plan["subtitle"]
    with session(engine, folder, career) as send:
        reopened = send("view", screen="Cutdown")
        assert active(reopened) == active(plan)
        send("camp")
        send("next")
        result["opening"] = membership()
        result["roster"] = by_key(send("view", screen="Roster")).get(key, {}).get("cells")
        result["waivers"] = [r["cells"] for r in send("view", screen="Waiver wire report")["rows"]
                             if key == r["key"] or result["before"]["cells"][0] in str(r["cells"])]
        send("week")
        result["afterWeek"] = membership()
        result["waiverReport"] = [r["cells"] for r in send("view", screen="Waiver wire report")["rows"]
                                  if result["before"]["cells"][0] in str(r["cells"])]
        market = by_key(send("view", screen="Free agents")).get(key, {})
        result["market"] = [a["code"] for a in market.get("actions", [])]
        if "practice" in result["market"]:
            send("practice", key=key)
            result["practice"] = by_key(send("view", screen="Reserves")).get(key, {}).get("cells")
        for _ in range(2):
            send("week")
        state = read_career(save, include_history=False)
        result["threeWeeks"] = membership()
        result["stats"] = state["statistics"].get(key, {})
    write(folder / "result.json", result)
    print({k: v for k, v in result.items() if k not in ("before", "after", "stats")}, flush=True)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("engine", type=Path)
    cli.add_argument("destination", type=Path)
    cli.add_argument("seed", type=int)
    cli.add_argument("--challenge", action="store_true")
    cli.add_argument("--follow")
    cli.add_argument("--protect", action="store_true")
    args = cli.parse_args()
    if args.follow:
        follow(args.engine.resolve(), args.destination.resolve(), args.seed, args.follow, args.protect)
    else:
        (compete if args.challenge else explore)(args.engine.resolve(), args.destination.resolve(), args.seed)
