"""Follow actual injuries, exits, replacements and medical files through an ordinary Windows career."""

import argparse
from collections import Counter
import json
from pathlib import Path
import runpy
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Tools"))
from audit_simulation import advance_offseason, read_career

engine = runpy.run_path(str(ROOT / "Windows/test-spring-bid-order.py"))["engine"]


def units(event):
    ids = set(event.get("offensiveUnit", []) + event.get("defensiveUnit", []))
    for kind, sides in [
        ("scrimmageTry", ("offense", "defense")),
        ("extraPointPersonnel", ("kicking", "rushing")),
    ]:
        extra = event.get(kind, {})
        for side in sides:
            ids.update(extra.get(side, []))
    return ids


def check_cover(event, later, club, player, named):
    attack = event["offenseID"] == club
    side = "offensiveUnit" if attack else "defensiveUnit"
    same = [play for play in later if play["offenseID"] == event["offenseID"]]
    if "personnel" in event:
        next_play = next(
            (p for p in same if p["kind"] not in ("fieldGoal", "missedKick", "kickoff", "punt")), None
        )
        assert next_play and "personnel" in next_play
        slot = event[side].index(player)
        assert next_play[side][slot] == named["id"]
    else:
        kind = event["kind"]
        family = ("fieldGoal", "missedKick") if kind in ("fieldGoal", "missedKick") else (kind,)
        next_play = next(
            p
            for p in same
            if p["kind"] in family and (kind != "kickoff" or ("safetyKick" in event) == ("safetyKick" in p))
        )
        if named["job"] == "kickoff kicker":
            assert event["defensiveUnit"][0] == player and next_play["defensiveUnit"][0] == named["id"]
        else:
            field = "returnerID" if "returner" in named["job"] else "carrierID"
            assert event[field] == player
            assert (next_play.get(field) or next_play.get("puntFairCatch", {}).get("receiverID")) == named[
                "id"
            ]
    return next_play["id"]


def run(args):
    args.directory.mkdir(parents=True)
    cases = []
    seen = {}
    rosters = {}
    missed = Counter()
    games = []
    years = []
    with engine(args.engine, args.directory) as send:
        market = send("new", seed=args.seed)
        key = market["careerID"]
        send("job", key=market["rows"][args.offer]["key"])
        file = args.directory / (key + ".career")
        for season in range(args.years):
            for week in range(1, 23):
                before = read_career(file, include_history=False)
                user = before["userClub"]
                year = before["year"]
                own = before["clubs"][user]
                for t in before["clubs"]:
                    for p in t["players"]:
                        rosters[p["id"]] = [p["name"], p["position"], t["id"]]
                send("week")
                state = read_career(file, include_history=False)
                book = state.get("latestGame") or {}
                fixture = (book.get("playedFixture") or {}).get("scheduled") or {}
                if fixture.get("week") != week or fixture.get("year") != year:
                    continue
                events = book["events"]
                for team in state["clubs"]:
                    for player in team["players"]:
                        rosters[player["id"]] = [player["name"], player["position"], team["id"]]
                gamekey = dict(
                    year=year,
                    week=week,
                    home=book["homeID"],
                    away=book["awayID"],
                    homePoints=book["homePoints"],
                    awayPoints=book["awayPoints"],
                )
                games.append(gamekey)
                active = {p["id"]: p for p in own["players"]}
                for p in active.values():
                    if p["weeksOut"] > 0:
                        missed[p["id"]] += 1
                        assert all(p["id"] not in units(e) for e in events)
                for (pid, which), case in list(seen.items()):
                    if rosters.get(pid, [None, None, None])[2] != user or pid not in active:
                        continue
                    line = book["players"].get(str(pid), {})
                    if line.get("snaps", 0):
                        position = active[pid]["position"]
                        group = [p["id"] for p in own["players"] if p["position"] == position]
                        case["returned"] = dict(
                            year=year,
                            week=week,
                            snaps=line["snaps"],
                            depth=group.index(pid) + 1,
                            missed=missed[pid] - case["previousMissed"],
                        )
                        del seen[pid, which]
                for i, e in enumerate(events):
                    pid = e.get("injuredID")
                    if pid is None:
                        continue
                    player, position, club = rosters[pid]
                    sides = [name for name in ["offensiveUnit", "defensiveUnit"] if pid in e.get(name, [])]
                    if len(sides) == 1:
                        attacking = e["offenseID"]
                        club = (
                            attacking
                            if sides[0] == "offensiveUnit"
                            else next(t for t in (book["homeID"], book["awayID"]) if t != attacking)
                        )
                    later = events[i + 1 :]
                    assert all(pid not in units(other) for other in later)
                    cover = None
                    if len(sides) == 1 and "personnel" in e:
                        side = sides[0]
                        index = e[side].index(pid)
                        nxt = next(
                            (
                                other
                                for other in later
                                if "personnel" in other
                                and other["offenseID"] == e["offenseID"]
                                and other["personnel"] == e["personnel"]
                                and len(other.get(side, [])) > index
                            ),
                            None,
                        )
                        if nxt:
                            candidate = nxt[side][index]
                            cover = dict(
                                snap=nxt["id"],
                                id=candidate,
                                name=rosters[candidate][0],
                                position=rosters[candidate][1],
                            )
                    hist = [
                        r
                        for r in state.get("injuriesByPlayer", {}).get(str(pid), [])
                        if r["year"] == year and r["week"] == week and not r["preseason"]
                    ]
                    filed = hist[-1].get("exit", {}) if hist else {}
                    cover_play = None
                    if args.filed:
                        assert len(hist) == 1 and filed.get("clock"), (pid, year, week)
                        if e["recoveryWeeks"] == 0:
                            assert hist[-1].get("followUp") is None
                        if filed.get("next"):
                            cover_play = check_cover(e, later, club, pid, filed["next"])
                    group = [p["id"] for p in before["clubs"][club]["players"] if p["position"] == position]
                    case = dict(
                        **gamekey,
                        club=club,
                        user=user,
                        name=player,
                        position=position,
                        id=pid,
                        depth=group.index(pid) + 1 if pid in group else None,
                        snap=e["id"],
                        quarter=e["quarter"],
                        seconds=e["seconds"],
                        kin=e["kind"],
                        description=e["detail"],
                        weeks=e.get("recoveryWeeks"),
                        onMedicalFile=bool(hist),
                        nextSameSlot=cover,
                        filedExit=filed,
                        nextFiledSnap=cover_play,
                        unit=sides,
                        previousMissed=missed[pid],
                        nextSeconds=later[0]["seconds"] if later else None,
                        nextQuarter=later[0]["quarter"] if later else None,
                        timeout=e.get("timeoutTeam"),
                        offense=e["offenseID"],
                        out=e.get("outOfBounds"),
                        points=e["points"],
                        snapCount=len(events),
                    )
                    cases.append(case)
                    if club == user:
                        seen[pid, len(cases)] = case
            send("load", key=key)
            end = read_career(file, include_history=False)
            season_rows = [
                r for rs in end.get("injuriesByPlayer", {}).values() for r in rs if r["year"] == end["year"]
            ]
            years.append(
                dict(
                    year=end["year"],
                    user=end["userClub"],
                    competitiveDuration=Counter(
                        r["expectedWeeks"] for r in season_rows if not r["preseason"]
                    ),
                    preseasonDuration=Counter(r["expectedWeeks"] for r in season_rows if r["preseason"]),
                )
            )
            if season + 1 < args.years:
                advance_offseason(send, key, end["year"])
    print(
        json.dumps(
            dict(seed=args.seed, years=years, individual=cases, games=games), ensure_ascii=True, indent=2
        )
    )


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("engine", type=Path)
    p.add_argument("directory", type=Path)
    p.add_argument("seed", type=int)
    p.add_argument("--years", type=int, default=2)
    p.add_argument("--offer", type=int, default=0)
    p.add_argument(
        "--filed",
        action="store_true",
        help="Verify each observed exit and named replacement on the candidate.",
    )
    run(p.parse_args())
