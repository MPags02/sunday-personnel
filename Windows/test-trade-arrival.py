"""Replay the deadline trade from issue #54 through the normal Windows engine.

python Windows/test-trade-arrival.py path/to/PersonnelEngine.exe
Pass --source-engine path/to/original.exe to generate the Week 9 save with an
older release before reviewing and completing the trade with the new build.
Use --follow decline, filed, promote or extend to follow either side through the
next season on the specified engine, including releases that predate the fix.
"""

import argparse
from contextlib import contextmanager
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile


@contextmanager
def engine(path, saves):
    process = subprocess.Popen(
        [str(path.resolve())], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
        encoding="utf-8", env=dict(os.environ, SUNDAY_PERSONNEL_SAVES=str(saves)),
        creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
    )

    def send(action, *, rejected=False, **parameters):
        process.stdin.write(json.dumps({"action": action, **parameters}) + "\n")
        process.stdin.flush()
        page = json.loads(process.stdout.readline())
        assert bool(page.get("error")) == rejected, (action, page.get("error"))
        return page

    try:
        yield send
    finally:
        process.stdin.close()
        process.wait(timeout=60)
        assert process.returncode == 0


def arrival(page):
    row = next(row for row in page["rows"] if row["key"] == "1727")
    assert row["cells"][:2] == ["Acquired", "Devon Collins"]
    return row


def test(candidate, source, saves):
    with engine(source, saves) as send:
        jobs = send("new", seed=74123)
        career_id = jobs["careerID"]
        send("job", key=jobs["rows"][0]["key"])
        for _ in range(8):
            send("week")

    with engine(candidate, saves) as send:
        send("load", key=career_id)
        screen = "Trade/17"
        send("view", screen=screen)
        for key in ["17/player/1727", "23/player/2331", "23/pick/2027103"]:
            page = send("addTradeAsset", key=key, screen=screen)
        assert page["rows"][0]["cells"][-1] == "Declined"
        counter = send("tradeCounter", screen=screen)
        assert counter["rows"][0]["cells"][-1] == "Agreed"
        assert "2029 R2" in counter["rows"][0]["detail"]
        assert "Devon Collins (enters at EDGE5)" in counter["subtitle"]
        submit = next(action for action in counter["actions"] if action["code"] == "completeProposal")
        assert "Devon Collins (enters at EDGE5)" in submit["confirm"]
        done = send("completeProposal", screen=screen)
        assert done["screen"] == "Trade calls"
        assert "EDGE5" in arrival(done)["cells"][2]

    with engine(candidate, saves) as send:
        send("load", key=career_id)
        row = arrival(send("view", screen="Trade calls"))
        move = next(action for action in row["actions"] if action["code"] == "placeTradeArrival")
        assert move["title"] == "Move to EDGE1 ahead of Nico Young"
        placed = send("placeTradeArrival", screen="Trade calls", key=row["key"], option=move["option"])
        assert "EDGE1" in arrival(placed)["cells"][2]
        send("placeTradeArrival", screen="Trade calls", key=row["key"], option=move["option"], rejected=True)
        send("load", key=career_id)
        roster = send("view", screen="Roster")
        collins = next(player for player in roster["rows"] if player["key"] == row["key"])
        assert "EDGE1" in collins["cells"]
        send("week")
        assert all(row["cells"][0] != "Acquired" for row in send("view", screen="Trade calls")["rows"])


def follow(path, decision, saves):
    sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "Tools"))
    from audit_simulation import advance_offseason, read_career

    with engine(path, saves) as send:
        jobs = send("new", seed=74123)
        save_id = jobs["careerID"]
        send("job", key=jobs["rows"][0]["key"])
        for _ in range(8):
            send("week")
        route = "Trade/17"
        send("view", screen=route)
        for asset in ["17/player/1727", "23/player/2331", "23/pick/2027103"]:
            offer = send("addTradeAsset", screen=route, key=asset)
        assert offer["rows"][0]["cells"][-1] == "Declined"
        counter = send("tradeCounter", screen=route)
        print(counter["subtitle"])
        if decision != "decline":
            send("completeProposal", screen=route)
            if decision in ["promote", "extend"]:
                roster = send("view", screen="Roster")
                for _ in range(len(roster["rows"])):
                    if next(row for row in roster["rows"] if row["key"] == "1727")["cells"][1] == "EDGE1":
                        break
                    roster = send("raise", screen="Roster", key="1727")
                else:
                    raise AssertionError("Collins never reached the first EDGE slot")
            if decision == "extend":
                send("extend", screen="Roster", key="1727", option="Even", annual=20000, years=2, guaranteed=24000)
                state = read_career(saves / (save_id + ".career"), include_history=False)
                if "1727" not in state["market"].get("extensions", {}):
                    send("counter", screen="Roster", key="1727")
                    state = read_career(saves / (save_id + ".career"), include_history=False)
                deal = state["market"]["extensions"]["1727"]
                print("Signed extension (thousands):", deal["salaries"], "guaranteed", deal["guaranteed"])

        draft_pick = {}
        def record_draft_pick(action, **fields):
            page = send(action, **fields)
            if action == "finishPreseason":
                draft = read_career(saves / (save_id + ".career"), include_history=False)["draft"]
                slot = next(i + 1 for i, pick in enumerate(draft["order"])
                            if (pick["year"], pick["round"], pick["original"]) == (2027, 2, 23))
                prospect = next(player for player in draft["board"] if player.get("draftSlot") == slot)
                draft_pick.update(slot=slot, id=prospect["athlete"]["id"], name=prospect["athlete"]["name"],
                                  owner=prospect["teamID"])
            return page

        for season in [2026, 2027]:
            send("seasonEnd")
            send("load", key=save_id)
            game = read_career(saves / (save_id + ".career"), include_history=False)
            for club_id in [23, 17]:
                club = game["clubs"][club_id]
                line = game["teamStatistics"].get(str(club_id), {}).get("1727", {})
                print(season, club["name"], "Collins", line.get("snaps", 0), "snaps,",
                      line.get("pressures", 0), "pressures,", line.get("defensiveSacks", 0), "sacks")
            if season == 2026:
                advance_offseason(record_draft_pick, save_id, season)
        team = game["clubs"][draft_pick["owner"]]["name"]
        print("2027 second:", draft_pick["slot"], draft_pick["name"], team,
              game["statistics"].get(str(draft_pick["id"]), {}).get("snaps", 0), "rookie snaps")
        future = next(right for right in game["pickRights"]
                      if (right["year"], right["round"], right["original"]) == (2029, 2, 23))
        print("2029 second held by", game["clubs"][future["owner"]]["name"])


if __name__ == "__main__":
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("engine", type=Path)
    args.add_argument("--source-engine", type=Path)
    args.add_argument("--follow", choices=["decline", "filed", "promote", "extend"])
    opts = args.parse_args()
    with tempfile.TemporaryDirectory(prefix="sunday-deadline-trade-") as directory:
        if opts.follow:
            follow(opts.engine, opts.follow, Path(directory))
        else:
            test(opts.engine, opts.source_engine or opts.engine, Path(directory))
            print("Verified the declined offer, accepted counter and optional depth change after reopening.")
