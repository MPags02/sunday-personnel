"""Check a previous release's recorded draft-night report in both Windows engines."""
import argparse
import json
from pathlib import Path
import shutil
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import read_career, session


def seen(engine, save, key):
    state = read_career(save, include_history=False)
    with tempfile.TemporaryDirectory() as scratch:
        folder = Path(scratch)
        shutil.copyfile(save, folder / (state["id"] + ".career"))
        with session(engine, folder, state["id"]) as send:
            page = send("view", screen="Roster")
            row = next(row for row in page["rows"] if row["key"] == key)
            report = row["reports"]
            return {"draft": report["draft"], "overview": report["draftOverview"]}


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    for arg in ("original", "candidate", "save", "result"): cli.add_argument(arg, type=Path)
    cli.add_argument("player_id")
    a = cli.parse_args()
    original = seen(a.original.resolve(), a.save.resolve(), a.player_id)
    reviewed = seen(a.candidate.resolve(), a.save.resolve(), a.player_id)
    assert original == reviewed and any("Movement speed" in line for line in original["draft"])
    a.result.write_text(json.dumps(reviewed, indent=2, ensure_ascii=False) + "\n", encoding="utf8")
