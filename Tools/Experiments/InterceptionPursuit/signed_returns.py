"""Play and reopen a complete signed Windows career season; reconcile return spots, scores and player boxes."""
from collections import Counter
import argparse
import json
from pathlib import Path
import runpy
import sys

root = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(root / "Tools"))
from audit_simulation import read_career, scoring_credits
engine = runpy.run_path(str(root / "Windows/test-spring-bid-order.py"))["engine"]


def play(exe, folder, seed):
    folder.mkdir(parents=True)
    examples, fixtures = [], set()
    checks = Counter()
    with engine(exe.resolve(), folder.resolve()) as send:
        jobs = send("new", seed=seed)
        key = jobs["careerID"]
        send("job", key=jobs["rows"][0]["key"])
        for week in range(1,19):
            send("week")
            c = read_career(folder / (key + ".career"), include_history=False)
            book = c.get("latestGame", {})
            f = book.get("playedFixture", {}).get("scheduled", {})
            if f.get("week") != week or f["fixture"] in fixtures:
                continue
            fixtures.add(f["fixture"])
            rows = {r["key"]: r for r in send("view", screen="Film")["rows"]}
            people = {p["id"]: p for team in c["clubs"] for p in team["players"]}
            gains, scores, attempts, solos = Counter(), Counter(), Counter(), Counter()
            board = Counter()
            for p in book["events"]:
                for team, points in scoring_credits(p, "scoringTeam"):
                    board[team] += points
                if p.get("tackle") and not p["tackle"].get("assistID") and p["kind"] != "punt":
                    solos[p["tackle"]["playerID"]] += 1
            assert board[book["homeID"]] == book["homePoints"]
            assert board[book["awayID"]] == book["awayPoints"]
            checks["final_scores"] += 1
            for i, p in enumerate(book["events"]):
                if p["kind"] != "interception": continue
                who, origin = p["defenderID"], 100 - p["spot"] - p["pass"]["targetAirYards"]
                defense = book["awayID"] if p["offenseID"] == book["homeID"] else book["homeID"]
                next_play = book["events"][i+1] if i+1 < len(book["events"]) else None
                owner = p.get("returnerID")
                yards = p.get("returnYards", 0)
                td = p["points"] >= 6 and p.get("scoringTeam") == defense
                chart = p.get("interceptionRun")
                row = rows[str(p["id"])]
                if owner is not None:
                    assert owner == who and owner in p["defensiveUnit"]
                    gains[who] += yards
                    scores[who] += int(td)
                    attempts[who] += 1
                if td:
                    assert (max(0, origin) if chart is None else chart.get("returnFrom", chart["fieldedAt"])) + yards == 100 or origin >= 100
                    if next_play and next_play["quarter"] == p["quarter"]:
                        assert next_play["kind"] == "kickoff" and next_play["offenseID"] == p["offenseID"]
                    checks["touchdowns"] += 1
                if chart:
                    assert chart["fieldedAt"] == min(100, origin)
                    finisher = chart.get("pursuerID")
                    if finisher is not None:
                        assert p.get("tackle", {}).get("playerID") == finisher and finisher in p["offensiveUnit"]
                        assert people[finisher]["name"] in " ".join(row.get("snapChart", []))
                        assert book["players"][str(finisher)]["recordedTackles"]["solo"] == solos[finisher]
                        checks["named_stops"] += 1
                    else:
                        assert p.get("tackle") is None
                if next_play and not td and next_play["quarter"] == p["quarter"]:
                    spot = (chart.get("returnFrom", chart["fieldedAt"]) if chart else max(0, min(100, origin))) + yards
                    if owner is None and origin <= 0:
                        spot = 20
                    if chart and chart["finish"] == "momentum":
                        spot = chart["fieldedAt"]
                    assert next_play["offenseID"] == defense and next_play["down"] == 1 and next_play["spot"] == spot
                    checks["next_spots"] += 1
                elif not td:
                    checks["period_or_final"] += 1
                if len(examples) < 6 or td or origin <= 0 or yards < 0 or 14 <= yards <= 19:
                    box = send("view", screen=f"Box/{defense}/player/{who}")
                    assert str(p["id"]) in {r["key"] for r in box["rows"]}
                    examples.append(dict(week=week, play=p["id"], quarter=p["quarter"], seconds=p["seconds"],
                                         scorer=people[who]["name"], intended=people[p["targetID"]]["name"],
                                         origin=origin, yards=yards, score=td, chart=chart,
                                         next=next_play and [next_play["quarter"],next_play["kind"],next_play["spot"]],
                                         film=row))
                checks["picks"] += 1
            for who in attempts:
                line = book["players"][str(who)]["returnBreakdown"]["interceptions"]
                assert line["attempts"] == attempts[who] and line["touchdowns"] == scores[who] and line["yards"] == gains[who]
                checks["player_game_lines"] += 1
        send("load", key=key)
        assert len(fixtures) == 17
    return dict(seed=seed, games=len(fixtures), checks=checks, samples=examples)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine",type=Path)
    parser.add_argument("new_folder",type=Path)
    parser.add_argument("seed",type=int)
    args = parser.parse_args()
    print(json.dumps(play(args.engine, args.new_folder, args.seed),indent=2))
