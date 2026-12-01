"""Check the named defender on secured and broken-up interception chances after loading an ordinary career."""
import argparse
import json
from pathlib import Path
import shutil
from season import engine, read_career


def play(executable, folder):
    folder.mkdir()
    witnesses = {}
    with engine(executable, folder) as send:
        key = send("new", seed=51272)["careerID"]
        send("job", key="3")
        send("raise", screen="Roster", key="342")
        for week in range(1, 19):
            send("week")
            state = read_career(folder / (key + ".career"), include_history=False)
            game = state.get("latestGame")
            if not game or game["playedFixture"]["scheduled"]["week"] != week:
                continue
            names = {p["id"]: p["name"] for team in state["clubs"] for p in team["players"]}
            for event in game["events"]:
                evidence = event.get("pass", {})
                defender = evidence.get("interceptionAttemptID")
                if defender is None or evidence["result"] in witnesses:
                    continue
                assert evidence["catchPointDefenderID"] == defender
                caught = evidence["result"] == "intercepted"
                assert (event.get("defenderID") == defender if caught else evidence["breakupByID"] == defender)
                assert game["players"][str(defender)]["interceptionsMade" if caught else "passBreakups"] >= 1
                send("load", key=key)
                film = send("view", screen="Film")
                row = next(r for r in film["rows"] if r["key"] == str(event["id"]))
                action = "secured" if caught else "knocked away"
                name = names[defender]
                assert f"Interception chance: {name} · {action}" in row.get("snapChart", []), row
                witnesses[evidence["result"]] = dict(week=week, play=event["id"], time=row["cells"][0],
                    game=film["subtitle"], result=row["cells"][2], defender=name, action=action,
                    airYards=evidence["targetAirYards"], receiver=names[event["targetID"]])
            if len(witnesses) == 2:
                return witnesses
    raise AssertionError(f"Missing an outcome in ordinary Fox River games: {witnesses}")


def legacy(executable, original, folder):
    folder.mkdir()
    file = folder / original.name
    shutil.copyfile(original, file)
    game = read_career(file, include_history=False)["latestGame"]
    picks = [event for event in game["events"] if event.get("pass", {}).get("result") == "intercepted"]
    assert picks and all("interceptionAttemptID" not in event.get("pass", {}) for event in game["events"])
    with engine(executable, folder) as send:
        send("load", key=file.stem)
        rows = send("view", screen="Film")["rows"]
        assert len(rows) == len(game["events"])
        assert all(not any(fact.startswith("Interception chance:") for fact in row.get("snapChart", [])) for row in rows)
    return dict(plays=len(rows), recordedInterceptions=len(picks), retroactiveChances=0)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("folder", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--legacy", type=Path)
    args = parser.parse_args()
    result = play(args.engine, args.folder)
    if args.legacy:
        result["oldGame"] = legacy(args.engine, args.legacy, args.folder / "old-save")
    args.output.write_text(json.dumps(result, indent=2), encoding="utf-8")
