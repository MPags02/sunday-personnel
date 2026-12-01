"""Reopen both older draft-day saves and compare the two filed pass-protection reports."""
import argparse
from pathlib import Path
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import read_career, save_json, session
from windows import SUBJECTS, row, study


def reports(engine, original, folder):
    folder.mkdir()
    career = read_career(original, include_history=False)["id"]
    shutil.copyfile(original, folder / (career + ".career"))
    with session(engine, folder, career) as send:
        board = send("view", screen="Scouting")
        results = []
        for key in SUBJECTS:
            board = study(send, board, key)
            scouted = row(board, key)["scouting"]
            role = next(role for role in scouted["roles"] if role["name"] == "Pass protector")
            results.append({"name": scouted["name"], "brief": scouted["brief"], "ratings": scouted["ratings"],
                            "role": role, "filed": scouted["visits"], "production": scouted["production"]})
    with session(engine, folder, career) as send:
        board = send("view", screen="Scouting")
        for key, filed in zip(SUBJECTS, results):
            assert row(board, key)["scouting"]["brief"] == filed["brief"]
    save_json(folder / "reports.json", results)
    return [(r["name"], r["brief"]["takeaway"], r["role"]["low"], r["role"]["high"]) for r in results]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("before", type=Path, help="Directory produced by windows.py on the baseline")
    parser.add_argument("output", type=Path, help="A new private directory")
    args = parser.parse_args()
    engine, out = args.engine.resolve(), args.output.resolve()
    out.mkdir()
    for club in (2, 31):
        print(club, reports(engine, args.before / f"club{club}" / "pick.career", out / f"club{club}"), flush=True)


if __name__ == "__main__":
    main()
