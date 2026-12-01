"""Sign a veteran DT and reopen his recorded backside work through the Windows game."""
import argparse
from pathlib import Path
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[4]))
from replay_interior_run_scouting import player
from replay_tight_end_careers import choose, pickable, read_career, save_json, session


def run_notes(row):
    return [line for line in row.get("reports", {}).get("seasonStats", []) if "backside blocks" in line]


def sign_fields(engine, out):
    subject = 134
    with session(engine, out) as send:
        jobs = send("new", seed=98242)
        career = jobs["careerID"]
        save = out / (career + ".career")
        send("job", key=jobs["rows"][-1]["key"])
        send("seasonEnd")
        retention = send("retention")
        if not retention.get("phase"):
            send("job", key=retention["rows"][0]["key"])
        send("freeAgency")
        market = send("view", screen="Free agents")
        choices = [row for row in market["rows"] if row["cells"][1] == "DT" and run_notes(row)]
        before = player(market, subject)
        assert before in choices and before["cells"][0] == "Adrian Fields"
        shutil.copyfile(save, out / "free-agency.career")
        send("offer", screen="Free agents", key=str(subject), years=2, annual=14700,
             guaranteed=29200, option="Even")
        for _ in range(6):
            send("resolve")
        signed = player(send("view", screen="Roster"), subject)
        assert signed["cells"][1] == "DT3"
    with session(engine, out, career) as send:
        reopened = player(send("view", screen="Roster"), subject)
    note, = run_notes(before)
    assert "2/12" in note and run_notes(reopened) == [note]
    shutil.copyfile(save, out / "signed.career")
    return {"name": before["cells"][0], "choicesWithEvidence": len(choices),
            "contractAndRole": reopened["cells"], "guaranteed": 29200, "before": note,
            "reopened": run_notes(reopened)[0],
            "reportRow": reopened["reports"]["seasonStats"].index(note) + 1}


def sign_salazar(engine, out, retention):
    subject = 332
    original = read_career(retention, include_history=False)
    career = original["id"]
    save = out / (career + ".career")
    shutil.copyfile(retention, save)

    def stored_style(state):
        return next(a["style"] for c in state["clubs"] for a in c["players"] if a["id"] == subject)

    weeks, choices = set(), []
    with session(engine, out, career) as send:
        send("tag", screen="Roster", key="1932")
        send("freeAgency")
        before = player(send("view", screen="Free agents"), subject)
        assert before["cells"][0] == "Colby Salazar" and run_notes(before) == []
        send("offer", screen="Free agents", key=str(subject), annual=14800, years=2,
             guaranteed=27000, option="Even")
        for _ in range(6):
            send("resolve")
        board = send("draft")
        while board.get("phase") == "Draft":
            choice = choose(pickable(board), ("WR", "TE", "S", "OT"))
            board = send("pick", screen="Scouting", key=choice["key"])
        cut = send("finishPreseason")
        if player(cut, subject)["cells"][2] == "Release":
            send("protect", screen="Cutdown", key=str(subject))
        send("camp")
        send("next")
        roster = send("view", screen="Roster")
        while (rank := int(player(roster, subject)["cells"][1][2:])) != 2:
            roster = send("raise" if rank > 2 else "lower", screen="Roster", key=str(subject))
        for _ in range(18):
            send("week")
            state = read_career(save, include_history=False)
            game = state.get("latestGame", {})
            fixture = game.get("playedFixture", {}).get("scheduled", {})
            week = fixture.get("week")
            if not week or week in weeks or fixture["year"] != 2027:
                continue
            weeks.add(week)
            names = {a["id"]: a["name"] for c in state["clubs"] for a in c["players"]}
            for event in game["events"]:
                read = event.get("runRead", {})
                block = read.get("backsideBlock", {})
                if block.get("tackleID") != subject:
                    continue
                assert subject in event["defensiveUnit"] and block["guardID"] in event["offensiveUnit"]
                choices.append({"week": week, "id": event["id"],
                                "opponent": state["clubs"][event["offenseID"]]["name"],
                                "block": block, "guard": names[block["guardID"]],
                                "back": names[event["carrierID"]], "track": read.get("fitTrack"),
                                "yards": event["yards"]})
        send("seasonEnd")
    with session(engine, out, career) as send:
        reopened = player(send("view", screen="Roster"), subject)
    assert stored_style(read_career(save, include_history=False)) == stored_style(original)
    assert len(weeks) == 17 and len(choices) == 7 and run_notes(reopened) == []
    return {"name": before["cells"][0], "regularGames": len(weeks), "choices": choices,
            "opponents": len({choice["opponent"] for choice in choices}), "reopened": run_notes(reopened)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("output", type=Path, help="New save directory")
    parser.add_argument("--retention", type=Path, help="Seed 98242 pre-prototype retention save for Salazar")
    args = parser.parse_args()
    out = args.output.resolve()
    out.mkdir()
    engine = args.engine.resolve()
    result = sign_salazar(engine, out, args.retention) if args.retention else sign_fields(engine, out)
    save_json(out / "result.json", result)
    print(result)


if __name__ == "__main__":
    main()
