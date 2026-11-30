"""Replay the Redwood City WR room with two naturally injured receivers, then activate in either order."""
from argparse import ArgumentParser
from pathlib import Path
import json
import shutil

from audit_simulation import read_career
from replay_scouting_choices import board_row, session


RECEIVERS = ["3012", "3008"]  # Pablo McBride and Devon Tanner
HEALTHY_RECEIVER = "3013"   # Mario Beasley


def depth(send):
    return [{"id": row["key"], "name": row["cells"][0], "slot": row["cells"][1]}
            for row in send("view", screen="Roster")["rows"] if row["cells"][1].startswith("WR")]


def replay(engine, output, decision, existing=None):
    saves = output / "saves"
    saves.mkdir()
    if existing:
        career_id = str(read_career(existing, include_history=False)["id"])
        save = saves / (career_id + ".career")
        shutil.copyfile(existing, save)
    else:
        with session(engine, saves) as send:
            jobs = send("new", seed=90654)
            career_id = jobs["careerID"]
            send("job", key=jobs["rows"][0]["key"])
            for _ in range(7):
                send("week")
        save = saves / (career_id + ".career")
    initial = output / "injured.career"
    shutil.copyfile(save, initial)
    evidence = {"choice": decision, "clearance": [], "returns": []}
    with session(engine, saves, career_id) as send:
        evidence["original"] = depth(send)
        roster = send("view", screen="Roster")
        for key in RECEIVERS:
            player = board_row(roster, key)
            if not any(a["code"] == "ir" for a in player["actions"]):
                raise ValueError(f"{player['cells'][0]} is unavailable for this IR trial on this game version")
            send("ir", key=key)
        if decision == "promote":
            roster = send("view", screen="Roster")
            while board_row(roster, HEALTHY_RECEIVER)["cells"][1] != "WR1":
                roster = send("raise", key=HEALTHY_RECEIVER, screen="Roster")
        fills = []
        if decision == "release":
            for _ in RECEIVERS:
                free = send("view", screen="Free agents")["rows"]
                eligible = [r for r in free if any(a["code"] == "practice" for a in r["actions"])]
                signing = next((r for r in eligible if r["cells"][1] == "WR"), eligible[0])
                send("practice", key=signing["key"])
                send("activate", key=signing["key"])
                fills.append(signing["key"])
        for _ in range(11):
            page = send("view", screen="Reserves")
            rows = [board_row(page, key) for key in RECEIVERS]
            evidence["clearance"].append([r["detail"] for r in rows])
            if all(any(a["code"] == "activate" or a.get("option", "").startswith("IR return/") for a in r["actions"]) for r in rows):
                break
            send("week")
        else:
            raise ValueError("Both receivers did not recover in this regular season")
    cleared = output / "cleared.career"
    shutil.copyfile(save, cleared)
    for order in (RECEIVERS, list(reversed(RECEIVERS))):
        shutil.copyfile(cleared, save)
        receipts = []
        for index, key in enumerate(order):
            with session(engine, saves, career_id) as send:
                if decision == "release":
                    cut = HEALTHY_RECEIVER if index == 0 else fills[0]
                    review = send("view", screen=f"IR return/{key}/all")
                    outgoing = board_row(review, cut)
                    action = outgoing["actions"][0]
                    receipts.append(outgoing["detail"])
                    send(action["code"], key=cut, option=action["option"], screen=review["screen"])
                else:
                    review = send("view", screen=f"IR return/{key}")
                    receipts.append([review["subtitle"],review["actions"][0]["title"]])
                    send("activate", key=key)
        with session(engine, saves, career_id) as send:
            returned = depth(send)
            send("week")
            game = read_career(save, include_history=False)["latestGame"]
            evidence["returns"].append({
                "order": order, "receipts": receipts, "depth": returned, "fixture": game.get("playedFixture"),
                "score": [game["homePoints"], game["awayPoints"]],
                "game_lines": {p["name"]: game["players"].get(p["id"], {}) for p in returned},
            })
    (output / "report.json").write_text(json.dumps(evidence, ensure_ascii=False, indent=2), encoding="utf-8")
    return evidence


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("output", type=Path, help="New folder for fictional saves and comparison")
    parser.add_argument("--decision", choices=("unchanged", "promote", "release"), default="unchanged")
    parser.add_argument("--injured-save", type=Path, help="Existing unchanged Week 8 save for cross-version comparison")
    args = parser.parse_args()
    if not args.engine.is_file() or args.output.exists():
        parser.error("Provide an existing engine and a new output folder")
    args.output.mkdir()
    report = replay(args.engine.resolve(), args.output.resolve(), args.decision, args.injured_save)
    for trial in report["returns"]:
        print(trial["order"], [(p["slot"],p["name"]) for p in trial["depth"]], trial["score"])
