"""Compare the retirement directory with and without one healthy tackle moving down one slot."""
from argparse import ArgumentParser
import json
from pathlib import Path
import shutil

from audit_simulation import read_career
from replay_scouting_choices import board_row, session


def advance(engine, folder, review, move):
    state = read_career(review, include_history=False)
    cid = state["id"]
    save = folder / (cid + ".career")
    shutil.copyfile(review, save)
    with session(engine, folder, cid) as send:
        row = board_row(send("view", screen="Roster"), "1518")
        if row["cells"][:2] != ["Mario Ferguson", "OT1"]:
            raise ValueError("This control needs High Desert's original QB-season-review.career from seed 90652")
        if move:
            if not any(action["code"] == "lower" for action in row["actions"]):
                raise ValueError("The year-end roster does not offer the required depth change")
            updated = board_row(send("lower", key="1518", screen="Roster"), "1518")
            assert updated["cells"][:2] == ["Mario Ferguson", "OT2"]
        send("retention")
    state = read_career(save)
    directory = {row["athlete"]["id"]: {"name": row["athlete"]["name"], "age": row["athlete"]["age"],
                                       "club": state["clubs"][row["clubID"]]["name"]}
                 for row in state.get("retirees", [])}
    return directory, state["random"]["state"]


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("review", type=Path, help="QB-season-review.career from replay_spring_ir_depth.py")
    parser.add_argument("output", type=Path, help="New folder for both ordinary retention saves and results")
    args = parser.parse_args()
    if not args.engine.is_file() or not args.review.is_file() or args.output.exists():
        parser.error("Provide a built engine, an existing review save and a new output folder")
    args.output.mkdir()
    trials = []
    for label, move in (("original", False), ("lower-tackle", True)):
        folder = args.output / label
        folder.mkdir()
        trials.append(advance(args.engine.resolve(), folder.resolve(), args.review, move))
    (before, initial), (after, final) = trials
    report = {"total_retired": [len(before), len(after)], "ending_random_state": [initial, final],
              "newly_retired": [after[k] for k in sorted(after.keys() - before.keys())],
              "instead_returned": [before[k] for k in sorted(before.keys() - after.keys())]}
    evidence = json.dumps(report, indent=2, ensure_ascii=False)
    (args.output / "report.json").write_text(evidence, encoding="utf-8")
    print(evidence)


if __name__ == "__main__":
    main()
