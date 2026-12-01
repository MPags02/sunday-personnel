"""Check the actual perimeter blocker in a normal saved touchdown game, including the player's box."""

import argparse
from collections import Counter
import json
from pathlib import Path

from gm_replay import engine, read_career


def inspect(binary, folder, checked):
    folder.mkdir(parents=True)
    with engine(binary.resolve(), folder.resolve()) as send:
        jobs = send("new", seed=28501)
        save = folder / (jobs["careerID"] + ".career")
        send("job", key="4")
        for _ in range(5):
            send("week")
        send("load", key=save.stem)
        state = read_career(save, include_history=False)
        book = state["latestGame"]
        handoffs = [
            p for p in book["events"] if (p.get("receiverMotion") or {}).get("handoff")
        ]
        play = next(
            p
            for p in handoffs
            if p["points"] >= 6 and p["scoringTeam"] == p["offenseID"]
        )
        motion = play["receiverMotion"]
        lead = motion["blockerID"]
        line = book["players"][str(lead)]
        blocks = (line["film"].get("assignments") or {}).get("blocks", 0)
        athlete = next(
            p for team in state["clubs"] for p in team["players"] if p["id"] == lead
        )
        assert athlete["position"] == "WR" and athlete["name"] == "Mason Castillo"
        named_blocks = Counter(p["receiverMotion"]["blockerID"] for p in handoffs)
        page = send("view", screen=f"Box/{play['offenseID']}/player/{lead}")
        film = next(r for r in page["rows"] if r["key"] == str(play["id"]))
        assert any("Mason Castillo vs Colby Guzmán" in row for row in film["snapChart"])
        if checked:
            assert blocks == named_blocks[lead]
        return {
            "week": book["playedFixture"]["scheduled"]["week"],
            "play": play["id"],
            "player": athlete["name"],
            "outcome": film["cells"],
            "chart": film["snapChart"],
            "named_blocking_assignments": named_blocks[lead],
            "recorded_blocking_assignments": blocks,
        }


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("engine", type=Path)
    cli.add_argument("new_directory", type=Path)
    cli.add_argument("--check", action="store_true")
    args = cli.parse_args()
    print(
        json.dumps(
            inspect(args.engine, args.new_directory, args.check),
            ensure_ascii=True,
            indent=2,
        )
    )
