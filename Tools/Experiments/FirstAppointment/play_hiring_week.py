"""Play a new league and check what every offered club inherits through the ordinary Windows game."""
import argparse
import json
from pathlib import Path
import runpy
import shutil
import sys
from time import perf_counter

root = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(root / "Tools"))
from audit_simulation import advance_offseason, read_career

engine = runpy.run_path(str(root / "Windows/test-spring-bid-order.py"))["engine"]


def reconcile_season(state):
    season, = state["history"]
    tape = state["filmArchive"]
    books = [entry for entry in tape if entry["year"] == season["year"]]
    regular = [entry for entry in books if entry["week"] <= 18]
    assert len(books) == 285 and len(regular) == 272
    assert len({entry["fixture"] for entry in books}) == 285 and all(entry.get("gameBook") for entry in books)
    for club in state["clubs"]:
        team = club["id"]
        scores = [(g["homePoints"], g["awayPoints"]) if g["home"] == team else (g["awayPoints"], g["homePoints"])
                  for g in regular if team in (g["home"], g["away"])]
        row = next(r for r in season["standings"] if r["id"] == team)
        assert len(scores) == 17
        assert (row["wins"], row["losses"], row["ties"]) == (
            sum(a > b for a, b in scores), sum(a < b for a, b in scores), sum(a == b for a, b in scores))
        assert (row["pointsFor"], row["pointsAgainst"]) == tuple(map(sum, zip(*scores)))
        assert len(club["players"]) == 53 and str(team) in state["openingDepthReports"]
    return season


def inspect_club(send, state, team, season):
    club = state["clubs"][team]
    offer = send("view", screen=f"Interview/{team}")
    offered = next(row for row in offer["rows"] if row["key"] == "offer")
    send("job", key=str(team))
    send("load", key=state["id"])
    roster = send("view", screen="Roster")["rows"]
    free_agents = send("view", screen="Free agents")["rows"]
    membership = state["market"]["lastRosterSeason"]
    assert membership["year"] == season["year"] and membership["complete"]
    known = set(membership["playersByClub"][str(team)])
    known.update(membership.get("practiceByClub", {}).get(str(team), []))
    available = {int(r["key"]) for r in free_agents}
    assert {int(r["key"]) for r in free_agents if r["cells"][2].isdigit()} == known & available
    def has_stats(row):
        return any(f"{season['year']} regular season" in s for s in row.get("reports", {}).get("seasonStats", []))
    archive = send("view", screen="Archive")
    own_film = [r for r in archive["rows"] if club["name"] in r["cells"][1]]
    assert len(own_film) >= 17 and len(archive["rows"]) <= 21
    first = next(r for r in own_film if "Week " in r["cells"][0])
    book = send("view", screen="Archive/" + first["key"] + "/Book")
    assert book["rows"]
    playoffs = send("view", screen=f"History/{season['year']}/Playoffs")
    assert len(playoffs["rows"]) == 13
    own_games = {film["key"] for film in own_film}
    def outside_appearances():
        for player in free_agents:
            log = player.get("reports", {}).get("gameLog")
            if int(player["key"]) in known or not log or not has_stats(player):
                continue
            game_log = send("view", screen=log)
            if any(note == f"{season['year']} regular season · 0 snaps" for note in player["reports"]["seasonStats"]):
                assert not game_log["rows"] and "0 snaps" in game_log["subtitle"]
            for row in game_log["rows"]:
                if row["key"] not in own_games:
                    yield player, row
    outsider, opponent_game = next(outside_appearances())
    box_action = next(a for a in opponent_game["actions"] if a["title"] == "Open player's box score")
    box = send("view", screen=box_action["option"])
    assert any(r["key"] == outsider["key"] for r in box["rows"])
    return dict(club=club["name"], reason=offered["detail"].splitlines()[0], knownFreeAgents=len(known & available),
                rosterWithLastSeason=sum(map(has_stats, roster)), roster=len(roster), market=len(free_agents),
                freeAgentsWithLastSeason=sum(map(has_stats, free_agents)), archiveRows=len(archive["rows"]),
                exampleBook=first["cells"], outsiderBox=dict(player=outsider["cells"][0], game=opponent_game["cells"]),
                seasonCard=next(r["reports"]["seasonStats"][:2] for r in roster if has_stats(r)))


def play(executable, output, seed, full_year):
    directory = output / "interviews"
    directory.mkdir(parents=True, exist_ok=False)
    with engine(executable, directory) as send:
        start = perf_counter()
        jobs = send("new", seed=seed)
        elapsed = perf_counter() - start
    save = directory / (jobs["careerID"] + ".career")
    before = read_career(save, include_history=False)
    assert before.get("userClub") is None and not before["staffOffice"]["jobs"]
    assert len(set(before["openings"])) == len(jobs["rows"]) == 3
    season = reconcile_season(before)
    for row in jobs["rows"]:
        record = next(team for team in season["standings"] if team["id"] == int(row["key"]))
        fields = [record["wins"], record["losses"]] + ([record["ties"]] if record["ties"] else [])
        assert row["cells"][1] == "–".join(map(str, fields))
    results = []
    for index, club in enumerate(before["openings"]):
        branch = output / str(club)
        branch.mkdir()
        copy = branch / save.name
        shutil.copyfile(save, copy)
        with engine(executable, branch) as send:
            send("load", key=save.stem)
            row = inspect_club(send, before, club, season)
            send("week")
            send("load", key=save.stem)
            live = read_career(copy, include_history=False)
            assert live["week"] == 2 and live["history"] == before["history"]
            assert live["staffOffice"]["jobs"] == [f"{before['year']} · Hired by {row['club']}."]
            if full_year and index == 0:
                send("seasonEnd")
                advance_offseason(send, save.stem, before["year"])
                later = read_career(copy, include_history=False)
                assert [s["year"] for s in later["history"]] == [season["year"], before["year"]]
                row["secondOpeningDay"] = later["year"]
                row["secondOpeningBytes"] = copy.stat().st_size
        results.append(row)
    report = dict(seed=seed, hiringYear=before["year"], previousYear=season["year"], priorGamebooks=285,
                  openingSeconds=round(elapsed, 2), openingBytes=save.stat().st_size, jobs=results)
    (output / "hiring-week.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf8")
    print(seed, report["openingSeconds"], report["openingBytes"], [(r["club"], r["rosterWithLastSeason"]) for r in results])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("seed", type=int)
    parser.add_argument("--full-year", action="store_true")
    args = parser.parse_args()
    play(args.engine.resolve(), args.output.resolve(), args.seed, args.full_year)
