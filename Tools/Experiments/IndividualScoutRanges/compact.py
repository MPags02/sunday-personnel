"""Reopen the public pick-80 save with both clients and compare the underlying projection values."""
import argparse
import json
from pathlib import Path
import shutil
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import read_career, session


def capture(engine, save):
    state = read_career(save, include_history=False)
    with tempfile.TemporaryDirectory() as d:
        folder = Path(d)
        shutil.copyfile(save, folder / (state["id"] + ".career"))
        with session(engine, folder, state["id"]) as send:
            board = send("view", screen="Scouting")
            selected = [r for r in board["rows"] if r["scouting"].get("boardRole") == "Movement blocker"]
            assert len(selected) == 2
            data = []
            for row in selected:
                key = row["key"]
                stages = {"chosen": row["scouting"]["ratings"]}
                for option in ("Pass protector", None):
                    args = {"key":key, "screen":"Scouting"}
                    if option:args["option"] = option
                    changed = send("boardRole", **args)
                    report = next(r["scouting"] for r in changed["rows"] if r["key"] == key)
                    stages[option or "scheme"] = report["ratings"]
                data.append({"name": row["scouting"]["name"], "stages": stages})
            return sorted(data, key=lambda x:x["name"])


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    for key in ("original", "candidate", "save", "output"): cli.add_argument(key, type=Path)
    a = cli.parse_args()
    original, new = (capture(e.resolve(), a.save.resolve()) for e in [a.original,a.candidate])
    proof=[]
    for before, after in zip(original,new,strict=True):
        assert before["name"] == after["name"]
        orders = {}
        for stage, rows in before["stages"].items():
            updated = after["stages"][stage]
            assert sorted(rows,key=lambda r:r["id"]) == sorted(updated,key=lambda r:r["id"])
            if stage == "scheme": assert rows == updated
            orders[stage] = {"before":[r["label"] for r in rows], "after":[r["label"] for r in updated]}
        assert orders["chosen"]["after"][:2] == ["Movement speed", "Anchor strength"]
        proof.append({"player":before["name"],"ratings":orders})
    a.output.write_text(json.dumps(proof,ensure_ascii=False,indent=2)+"\n",encoding="utf8")
