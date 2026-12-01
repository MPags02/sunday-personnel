"""Reopen a real exit, then replay both GM depth choices from the same save."""

import argparse
import json
from pathlib import Path
import shutil
from tempfile import TemporaryDirectory

from career import engine, read_career, units


STARTER = 1015
RESERVE = 1016


def roster_card(send, player):
    return next(r for r in send("view", screen="Roster")["rows"] if r["key"] == str(player))


def fieldwork(book, club, player):
    # First tight end has a stable assigned slot in both 11 and 12 personnel.
    return sum(
        e["offensiveUnit"][9] == player
        for e in book["events"]
        if e["offenseID"] == club and len(e.get("offensiveUnit", [])) == 11 and "personnel" in e
    )


def main(args, study):
    origin = study / "original"
    origin.mkdir()
    with engine(args.engine, origin) as send:
        jobs = send("new", seed=31741)
        key = jobs["careerID"]
        send("job", key=jobs["rows"][0]["key"])
        for _ in range(3):
            send("week")
        save = origin / (key + ".career")
        data = read_career(save, include_history=False)
        club = data["userClub"]
        book = data["latestGame"]
        incident = book["events"][5]
        assert incident["injuredID"] == STARTER and incident["recoveryWeeks"] == 0
        assert [incident["quarter"], incident["seconds"]] == [1, 747]
        assert [book["events"][idx]["offensiveUnit"][9] for idx in (5, 6)] == [STARTER, RESERVE]
        assert not any(STARTER in units(play) for play in book["events"][6:])
        send("load", key=key)
        notes = [n for n in roster_card(send, STARTER)["careerNotes"] if "2026 · Week 3" in n]
        if args.previous:
            assert not notes, notes
        else:
            assert len(notes) == 1 and notes[0].splitlines()[1:] == [
                "Exit play · Q1 12:27 · Out for this game only",
                "Next at TE · Cyrus Acosta",
            ], notes
        assert next(p for p in data["clubs"][club]["players"] if p["id"] == STARTER)["weeksOut"] == 0
    choices = {}
    for promote in (False, True):
        target = study / ("promote" if promote else "retain")
        target.mkdir()
        copy = target / save.name
        shutil.copyfile(save, copy)
        with engine(args.engine, target) as send:
            send("load", key=key)
            if promote:
                action = next(a for a in roster_card(send, RESERVE)["actions"] if a["title"] == "Move up")
                send(action["code"], key=str(RESERVE), screen="Roster")
            send("week")
            send("load", key=key)
            out = read_career(copy, include_history=False)
            played = out["latestGame"]
            assert played["playedFixture"]["scheduled"]["week"] == 4
            order = [p["id"] for p in out["clubs"][club]["players"] if p["position"] == "TE"]
            assert order[0] == (RESERVE if promote else STARTER)
            work = {
                str(pid): {
                    "snaps": played["players"].get(str(pid), {}).get("snaps", 0),
                    "atFirstTE": fieldwork(played, club, pid),
                }
                for pid in (STARTER, RESERVE)
            }
            assert work[str(order[0])]["atFirstTE"] > work[str(order[1])]["atFirstTE"]
            assert [n for n in roster_card(send, STARTER)["careerNotes"] if "2026 · Week 3" in n] == notes
            choices[target.name] = {
                "depthOrder": order,
                "work": work,
                "score": [played["awayPoints"], played["homePoints"]],
            }
    print(json.dumps({"club": data["clubs"][club]["name"], "week3": notes, "week4": choices}, indent=2))


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("engine", type=Path)
    p.add_argument(
        "--previous", action="store_true", help="Check the older executable, which omits game-only exits."
    )
    args = p.parse_args()
    with TemporaryDirectory() as folder:
        main(args, Path(folder))
