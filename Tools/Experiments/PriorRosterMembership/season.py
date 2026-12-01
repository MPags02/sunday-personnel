"""Play one season, checking both clubs of a move and the players who never saw the field."""

import argparse
import json
from pathlib import Path
import runpy
import shutil
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Tools"))
from audit_simulation import advance_offseason, read_career

engine = runpy.run_path(str(ROOT / "Windows/test-spring-bid-order.py"))["engine"]


def capture(file, to):
    to.mkdir()
    shutil.copyfile(file, to / file.name)


def positions(state, key):
    return {
        (club["id"], p["id"])
        for club in state["clubs"]
        for p in (
            club["players"]
            if key == "active"
            else state["market"].get("reserves", {}).get(key, {}).get(str(club["id"]), [])
        )
    }


def run(args):
    args.directory.mkdir()
    central = args.directory / "season"
    central.mkdir()
    collected, practices, names, tickets = set(), set(), {}, []
    with engine(args.engine, central) as send:
        page = send("new", seed=4812)
        key = page["careerID"]
        send("job", key=page["rows"][0]["key"])
        file = central / (key + ".career")

        def track():
            state = read_career(file, include_history=False)
            collected.update(positions(state, "active") | positions(state, "injured"))
            practices.update(positions(state, "practice"))
            for team in state["clubs"]:
                for p in team["players"]:
                    names[p["id"]] = p["name"]
            return state

        initial = track()
        user = initial["userClub"]
        own = initial["clubs"][user]["players"]
        release = next(p for p in reversed(own) if p["position"] == "QB")
        send("release", key=str(release["id"]))
        choices = send("view", screen="Free agents")
        candidate = next(
            row for row in choices["rows"] if any(a["code"] == "practice" for a in row["actions"])
        )
        send("practice", key=candidate["key"])
        practice = int(candidate["key"])
        names[practice] = (
            candidate["card"]["name"] if "name" in candidate.get("card", {}) else candidate["cells"][0]
        )
        sent_to_ir = None
        for week in range(1, 23):
            before = track()
            if sent_to_ir is None:
                for row in send("view", screen="Roster")["rows"]:
                    if any(a["code"] == "ir" for a in row["actions"]):
                        sent_to_ir = int(row["key"])
                        send("ir", key=row["key"])
                        break
            send("week")
            state = track()
        send("load", key=key)
        review = read_career(file, include_history=False)
        capture(file, args.directory / "review")
        filed = {
            (int(club), player)
            for club, members in review["market"]["lastRosterSeason"]["playersByClub"].items()
            for player in members
        }
        assert collected <= filed
        between_week_files = []
        news = review["market"]["transactionSeasons"][str(review["year"])]
        for club, player in sorted(filed - collected):
            matching = [
                move
                for move in news
                if move["phase"] == "Season"
                and club in move.get("clubIDs", [])
                and player in move.get("playerIDs", [])
            ]
            assert matching, (club, player)
            between_week_files.append(
                {"club": club, "player": player, "moves": [m["summary"] for m in matching]}
            )
        assert (user, release["id"]) in filed and (user, practice) not in filed
        assert sent_to_ir is not None and (user, sent_to_ir) in filed
        played = {
            (int(club), int(pid))
            for club, lines in review["teamStatistics"].items()
            for pid, line in lines.items()
            if line["snaps"] > 0
        }
        no_snaps = sorted(collected - played)
        moved = [
            (pid, sorted(c for c, p in collected if p == pid))
            for pid in names
            if len({c for c, p in collected if p == pid}) >= 2
        ]
        examples = [
            ("released before opener", user, release["id"], True),
            ("practice-only", user, practice, False),
            ("sent to IR", user, sent_to_ir, True),
        ]
        season_long = positions(initial, "active") & positions(review, "active")
        reserve_club, reserve = next((c, pid) for c, pid in no_snaps if (c, pid) in season_long)
        examples.append(("zero regular-season snaps", reserve_club, reserve, True))
        if moved:
            pid, clubs = moved[0]
            examples.extend(("changed club", c, pid, True) for c in clubs)

        def progress(action, **fields):
            result = send(action, **fields)
            if action in ("retention", "freeAgency"):
                target = args.directory / action
                if not target.exists():
                    capture(file, target)
            return result

        advance_offseason(progress, key, review["year"])
        send("load", key=key)
        capture(file, args.directory / "following-season")
        later = read_career(file, include_history=False)
        saved = later["market"]["lastRosterSeason"]
        assert saved["year"] == review["year"] and saved["complete"]
        assert {(int(c), p) for c, ids in saved["playersByClub"].items() for p in ids} == filed
        retained = read_career(args.directory / "retention" / file.name, include_history=False)
        free_file = args.directory / "freeAgency" / file.name
        free = read_career(free_file, include_history=False)
        rights = retained["market"]["rights"]
        assert rights[str(practice)] == user
        current = positions(later, "active")
        for p in free["market"]["freeAgents"]:
            pid = p["id"]
            if (user, pid) not in filed or rights.get(str(pid)) != user:
                continue
            next_club = next((c for c, member in current if member == pid and c != user), None)
            if next_club is not None and (next_club, pid) not in filed:
                examples.extend(
                    [
                        ("expired veteran", user, pid, True),
                        ("signed by another club in spring", next_club, pid, False),
                    ]
                )
                break
        else:
            raise AssertionError("No expired veteran changed teams")
        capture(free_file, args.directory / "pending")
        with engine(args.engine, args.directory / "pending") as bid:
            bid("load", key=key)
            deal = dict(key=str(pid), option="Even", years=1, annual=1000, guaranteed=500)
            assert bid("previewTerms", **deal)["offerCheck"]["canSubmit"]
            bid("offer", screen="Free agents", **deal)
            bid("load", key=key)
            pending = read_career(args.directory / "pending" / file.name, include_history=False)
            assert any(o["playerID"] == pid and o["clubID"] == user for o in pending["market"]["offers"])
        tickets = [
            dict(kind=note, club=c, player=p, name=names.get(p, ""), expected=answer)
            for note, c, p, answer in examples
        ]
    output = {
        "seed": 4812,
        "club": initial["clubs"][user]["name"],
        "year": review["year"],
        "observedMemberships": len(collected),
        "filedMemberships": len(filed),
        "zeroRegularSeasonSnapMemberships": len(no_snaps),
        "multipleObservedClubs": len(moved),
        "practiceOnlyMemberships": len(practices - filed),
        "outsideWeeklySnapshots": between_week_files,
        "examples": tickets,
    }
    (args.directory / "observations.json").write_text(json.dumps(output, indent=2), encoding="utf8")
    print(json.dumps(output, indent=2))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("directory", type=Path)
    run(parser.parse_args())
