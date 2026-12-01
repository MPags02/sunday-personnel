"""Follow late selections and their archived scout reports through three regular seasons."""

import argparse
import json
from pathlib import Path
import re
import shutil

from replay_tight_end_careers import advance_market, pickable, read_career, session


def write(path, data):
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False), encoding="utf8")


def choices(board):
    return {r["key"]: r for r in board["rows"] if r.get("scouting")}


def prepare(engine, root, seed):
    case = root / str(seed)
    case.mkdir(parents=True)
    draft = case / "draft"
    draft.mkdir()
    with session(engine, draft) as send:
        jobs = send("new", seed=seed)
        career = jobs["careerID"]
        club = jobs["rows"][0]
        send("job", key=club["key"])
        board = send("view", screen="Scouting")
        target = {}
        for pos, role, rank in [
            ("WR", "Field stretcher", 152),
            ("S", "Zone coverage", 165),
            ("TE", "Receiving tight end", 188),
            ("WR", "Possession receiver", 206),
        ]:
            rooms = [
                r
                for r in choices(board).values()
                if r["scouting"]["position"] == pos and r["key"] not in target
            ]
            study = min(rooms, key=lambda r: abs(r["scouting"]["rank"] - rank))
            key = study["key"]
            board = send("boardRole", screen="Scouting", key=key, option=role)
            board = send("film", screen="Scouting", key=key, option=role)
            board = send("pin", screen="Scouting", key=key)
            send("week")
            board = send("workout", screen="Scouting", key=key)
            target[key] = choices(board)[key]["scouting"]
        send("seasonEnd")
        advance_market(send)
        board = send("draft")
        cohort = {}
        while board.get("phase") == "Draft":
            room = pickable(board)
            round_no = int(re.search(r"Round (\d+)", board["subtitle"]).group(1))
            chosen = None
            if round_no >= 4:
                viable = [r for r in room if r["key"] in target]
                if viable:
                    chosen = min(viable, key=lambda r: r["scouting"]["rank"])
                    if seed == 90625:
                        chosen = next(
                            (r for r in viable if r["scouting"]["position"] == "S"),
                            chosen,
                        )
                        role = target[chosen["key"]]["brief"]["role"]
                        if not chosen["scouting"]["visits"]:
                            board = send(
                                "boardRole",
                                key=chosen["key"],
                                option=role,
                                screen="Scouting",
                            )
                            board = send(
                                "film",
                                key=chosen["key"],
                                option=role,
                                screen="Scouting",
                            )
                            chosen = choices(board)[chosen["key"]]
                    cohort[chosen["key"]] = {
                        "clock": board["subtitle"],
                        "report": chosen["scouting"],
                    }
            if chosen is None:
                chosen = next(
                    (
                        r
                        for r in room
                        if r["scouting"]["position"] in ("LB", "CB", "EDGE", "OT")
                        and r["key"] not in target
                    ),
                    room[0],
                )
            board = send("pick", key=chosen["key"], screen="Scouting")
        write(
            case / "class.json",
            {
                "career": career,
                "club": club["cells"][0],
                "studied": target,
                "drafted": cohort,
            },
        )
        send("finishPreseason")
        send("camp")
        send("next")
        shutil.copyfile(draft / (career + ".career"), case / "opening.career")
        print(
            seed,
            club["cells"][0],
            [(r["report"]["name"], r["report"]["rank"]) for r in cohort.values()],
            flush=True,
        )


def follow(engine, root, seed, arm):
    case = root / str(seed)
    class_file = json.loads((case / "class.json").read_text(encoding="utf8"))
    career, cohort = class_file["career"], class_file["drafted"]
    dest = case / arm
    dest.mkdir()
    save = dest / (career + ".career")
    shutil.copyfile(case / "opening.career", save)
    for season in range(1, 4):
        with session(engine, dest, career) as send:
            if season > 1:
                advance_market(send)
                board = send("draft")
                while board.get("phase") == "Draft":
                    room = pickable(board)
                    pick = next(
                        (
                            r
                            for r in room
                            if r["scouting"]["position"] in ("OG", "CB", "OT", "DT")
                        ),
                        room[0],
                    )
                    board = send("pick", key=pick["key"], screen="Scouting")
                send("finishPreseason")
                send("camp")
                send("next")
            roster = send("view", screen="Roster")
            if arm == "opportunity" and season >= 2:
                for key, player in cohort.items():
                    if player["report"]["position"] != "WR":
                        continue
                    row = next((r for r in roster["rows"] if r["key"] == key), None)
                    if row is None:
                        continue
                    while int(re.search(r"(\d+)", row["cells"][1]).group(1)) > 2:
                        if not any(a["code"] == "raise" for a in row["actions"]):
                            break
                        roster = send("raise", key=key, screen="Roster")
                        row = next(r for r in roster["rows"] if r["key"] == key)
                    break
            chart = [
                r["cells"]
                for r in roster["rows"]
                if r["cells"][1].startswith(("WR", "TE", "S"))
            ]
            opening_units = []
            for week in range(1, 19):
                send("week")
                state = read_career(save, include_history=False)
                club = state["userClub"]
                fixture = next(
                    (
                        g
                        for g in state["schedule"]
                        if g["week"] == week and club in (g["home"], g["away"])
                    ),
                    None,
                )
                if fixture is None:
                    continue
                box = state["latestGame"]
                assert (box["homeID"], box["awayID"]) == (
                    fixture["home"],
                    fixture["away"],
                )
                snaps = [
                    e
                    for e in box["events"]
                    if e["kind"]
                    in (
                        "run",
                        "scramble",
                        "sack",
                        "completion",
                        "incompletion",
                        "interception",
                        "fumble",
                    )
                ]
                lineup = {}
                for key, player in cohort.items():
                    offense = player["report"]["position"] in ("WR", "TE")
                    play = next(
                        (e for e in snaps if (e["offenseID"] == club) == offense), None
                    )
                    if play is not None:
                        lineup[key] = (
                            int(key)
                            in play["offensiveUnit" if offense else "defensiveUnit"]
                        )
                opening_units.append(
                    {
                        "week": week,
                        "opponent": fixture["away"]
                        if club == fixture["home"]
                        else fixture["home"],
                        "lineup": lineup,
                    }
                )
            send("seasonEnd")
            state = read_career(save)
            file_page = send("view", screen="Roster")
            result = {
                "year": state["year"],
                "employer": state["clubs"][state["userClub"]]["name"],
                "chart": chart,
                "firstScrimmageSnaps": opening_units,
                "players": {},
            }
            club_rooms = {}
            for key, player in cohort.items():
                row = next((r for r in file_page["rows"] if r["key"] == key), {})
                employer = next(
                    (
                        t
                        for t in state["clubs"]
                        if any(str(a["id"]) == key for a in t["players"])
                    ),
                    None,
                )
                if not row and employer:
                    club_id = employer["id"]
                    if club_id not in club_rooms:
                        club_rooms[club_id] = send("view", screen=f"Club/{club_id}")
                    row = next(
                        (r for r in club_rooms[club_id]["rows"] if r["key"] == key), {}
                    )
                result["players"][key] = {
                    "name": player["report"]["name"],
                    "card": row.get("reports"),
                    "careerNotes": row.get("careerNotes"),
                    "club": employer["name"] if employer else None,
                    "line": state["statistics"].get(key, {}),
                    "archive": state.get("playerHistory", {}).get(key, []),
                }
            write(dest / f"season-{season}.json", result)
            shutil.copyfile(save, dest / f"season-{season}.career")
            print(
                seed,
                arm,
                season,
                [
                    (
                        r["name"],
                        r["line"].get("snaps", 0),
                        r["line"].get("specialSnaps", 0),
                    )
                    for r in result["players"].values()
                ],
                flush=True,
            )


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("engine", type=Path)
    cli.add_argument("root", type=Path)
    cli.add_argument("seed", type=int)
    cli.add_argument("--arm", choices=["staff", "opportunity"])
    args = cli.parse_args()
    if args.arm:
        follow(args.engine.resolve(), args.root.resolve(), args.seed, args.arm)
    else:
        prepare(args.engine.resolve(), args.root.resolve(), args.seed)
