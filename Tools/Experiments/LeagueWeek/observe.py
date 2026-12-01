"""Read a fresh team's weekly injury notices, schedule and opponent rest through two seasons."""
import argparse
from collections import Counter
import json
from pathlib import Path
import runpy
import sys
from tempfile import TemporaryDirectory

root = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(root / "Tools"))
from audit_simulation import read_career, advance_offseason

engine = runpy.run_path(str(root / "Windows/test-spring-bid-order.py"))["engine"]


def byes(state):
    fixtures = [g for g in state["schedule"] if 1 <= g["week"] <= 18]
    assert len({g["id"] for g in fixtures}) == len(fixtures) == 272
    rest = {}
    for team in state["clubs"]:
        matches = [g for g in fixtures if team["id"] in (g["home"], g["away"])]
        weeks = {g["week"] for g in matches}
        assert len(weeks) == len(matches) == 17
        bye, = set(range(1, 19)) - weeks
        rest[team["id"]] = bye
        assert sum(g["home"] == team["id"] for g in matches) in (8, 9)
    return rest


def injury_names(send, office):
    notices = [a for a in office["actions"] if a.get("option") == "New starter injuries"
               or (a.get("option") == "Roster" and a.get("focusKey") and " · Out " in a["title"])]
    assert len(notices) <= 1
    if not notices:
        return []
    notice, = notices
    assert not notice.get("confirm") and not notice.get("disabled")
    if notice["option"] == "Roster":
        rows = send("view", screen="Roster")["rows"]
        row = next(r for r in rows if r["key"] == notice["focusKey"])
        assert row["cells"][0] in notice["title"]
        return [int(row["key"])]
    rows = send("view", screen=notice["option"])["rows"]
    assert all(any(a["code"] == "focus" and a.get("option") == "Roster" for a in r["actions"]) for r in rows)
    return [int(r["key"]) for r in rows]


def current_injuries(state, team, week):
    found = {}
    for player in state["clubs"][team]["players"]:
        if not player["weeksOut"]:
            continue
        for injury in state.get("injuriesByPlayer", {}).get(str(player["id"]), []):
            if injury["year"] == state["year"] and injury["week"] == week and injury["club"] == team and not injury["preseason"]:
                if injury.get("followUp", {}).get("otherStarters") is not None:
                    found[player["id"]] = {"player": player["name"], "out": player["weeksOut"]}
    return found


def lines_on_bye(state, team):
    lines = state["teamStatistics"].get(str(team), {})
    for line in lines.values():
        # Swift encodes an enum-keyed dictionary as alternating keys and values.
        for group, field in ((line.get("film", {}).get("receivingAlignment", {}), "locations"),
                             (line.get("rushUsage", {}), "runs")):
            entries = group.get(field)
            if isinstance(entries, list):
                decoded = dict(zip(entries[::2], entries[1::2], strict=True))
                assert len(decoded) * 2 == len(entries)
                group[field] = decoded
    return lines


def follow(executable, seed, seasons):
    reports = []
    previous = None
    with TemporaryDirectory() as folder, engine(executable, Path(folder)) as send:
        jobs = send("new", seed=seed)
        send("job", key=jobs["rows"][0]["key"])
        path = Path(folder) / (jobs["careerID"] + ".career")
        for index in range(seasons):
            state = read_career(path, include_history=False)
            team = state["userClub"]
            rest = byes(state)
            doctor = {}
            checked_weeks = 0
            by_week = Counter(rest.values())
            assert sum(by_week.values()) == 32
            year = state["year"]
            for week in range(1, 19):
                if week == rest[team]:
                    opening_lines = lines_on_bye(state, team)
                page = send("week")
                state = read_career(path, include_history=False)
                if week == rest[team]:
                    assert opening_lines == lines_on_bye(state, team), (year, team, week)
                if state["week"] > 18 or state["market"]["phase"] != "Season":
                    continue
                checked_weeks += 1
                reported = injury_names(send, page)
                medical = current_injuries(state, team, week)
                assert set(reported) == set(medical), (year, week, reported, medical)
                if reported:
                    send("load", key=path.stem)
                    assert set(injury_names(send, send("view", screen="Office"))) == set(reported)
                    doctor[week] = [medical[p] for p in reported]
            assert checked_weeks == 17, (year, checked_weeks)
            send("seasonEnd")
            finished = read_career(path, include_history=False)
            fixtures = [g for g in finished["schedule"] if g["week"] <= 18]
            assert all("homeScore" in g and "awayScore" in g for g in fixtures)
            assert rest == byes(finished)
            reports.append(dict(year=year, team=state["clubs"][team]["name"], bye=rest[team],
                                teamsOnByeByWeek=sorted(by_week.items()), injuryReports=doctor,
                                changedByes=sum(rest[k] != previous[k] for k in rest) if previous else None))
            previous = rest
            if index + 1 < seasons:
                advance_offseason(send, path.stem, year)
    return reports


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("seed", type=int)
    parser.add_argument("--seasons", type=int, default=2)
    args = parser.parse_args()
    print(json.dumps(follow(args.engine, args.seed, args.seasons), ensure_ascii=False, indent=2))
