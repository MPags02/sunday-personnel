"""Use the ordinary Cutdown page to protect a named alternative and compare both finalized rosters."""
import argparse
from pathlib import Path
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import read_career, save_json, session


def settle(engine, snapshot, folder, keep):
    folder.mkdir(parents=True, exist_ok=False)
    state = read_career(snapshot, include_history=False)
    save = folder / (state["id"] + ".career")
    shutil.copyfile(snapshot, save)
    with session(engine, folder, state["id"]) as send:
        before = send("view", screen="Cutdown")
        if keep:
            row = next(r for r in before["rows"] if r["key"] == str(keep))
            assert row["cells"][2] == "Release", row["cells"]
            selected = send("protect", screen="Cutdown", key=str(keep))
        else:
            selected = before
        send("camp")
        send("next")
    with session(engine, folder, state["id"]) as send:
        opened = send("view", screen="Roster")
    live = read_career(save, include_history=False)
    team = live["clubs"][live["userClub"]]
    assert len(team["players"]) == 53
    assert not keep or any(p["id"] == keep for p in team["players"])
    save_json(folder / "projected.json", selected)
    save_json(folder / "opened.json", opened)
    return {p["id"]: p["name"] + " (" + p["position"] + ")" for p in team["players"]}, selected["subtitle"]


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("camp", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("player", type=int)
    args = parser.parse_args()
    first, initial = settle(args.engine.resolve(), args.camp, args.output / "coach", None)
    other, changed = settle(args.engine.resolve(), args.camp, args.output / "held", args.player)
    print("Coach:", initial, "GM protected:", changed)
    print("Added", [other[i] for i in sorted(other.keys() - first.keys())])
    print("Replaced", [first[i] for i in sorted(first.keys() - other.keys())])
