"""Replay the same second-year pre-approval career on stock and candidate engines."""
import argparse
from pathlib import Path
import shutil
import sys
from tempfile import TemporaryDirectory

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import read_career, session


def inspect(engine, fixture, player):
    with TemporaryDirectory() as temp:
        folder = Path(temp)
        state = read_career(fixture, include_history=False)
        shutil.copyfile(fixture, folder / (state["id"] + ".career"))
        with session(engine, folder, state["id"]) as send:
            cuts = send("view", screen="Cutdown")
            entry = next(r for r in cuts["rows"] if r["cells"][0] == player)
            key = entry["key"]
            original = {r["key"]: r["cells"] for r in cuts["rows"]}
            protected = send("protect", screen="Cutdown", key=key)
            changes = protected["subtitle"]
            changed = {r["key"]: r["cells"] for r in protected["rows"]}
            assert changed[key][2] == "Protected"
            restored = send("unprotect", screen="Cutdown", key=key)
            assert {r["key"]: r["cells"] for r in restored["rows"]} == original
            roster = send("view", screen="Roster")
            reports = next(r for r in roster["rows"] if r["key"] == key)["reports"]
            return original, changed, changes, entry, reports


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stock", type=Path)
    parser.add_argument("candidate", type=Path)
    parser.add_argument("fixture", type=Path)
    parser.add_argument("player")
    args = parser.parse_args()
    stock = inspect(args.stock.resolve(), args.fixture, args.player)
    candidate = inspect(args.candidate.resolve(), args.fixture, args.player)
    assert stock[:3] == candidate[:3], "Cutdown decisions, cost or displacement changed."
    assert stock[4] == candidate[4], "The existing file changed."
    new = candidate[3]
    assert not any(a["title"] == "Player file" for a in stock[3]["actions"])
    assert any(a["title"] == "Player file" and a["option"] == "Roster" for a in new["actions"])
    print(args.player, "-", new["detail"].splitlines()[0])
    for note in (candidate[4].get("draftOverview") or [])[:3]:
        print(note)
    print(len(stock[0]), "identical player decisions and costs; protecting and reversing produced:", candidate[2])
