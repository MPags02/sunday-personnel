"""Compare both packaged games opening the same old retention file before and after free agency."""
import argparse
from pathlib import Path
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import read_career, session


def audit(engine, original, directory):
    directory.mkdir(parents=True, exist_ok=False)
    state = read_career(original, include_history=False)
    saved = directory / (state["id"] + ".career")
    shutil.copyfile(original, saved)
    with session(engine, directory, state["id"]) as send:
        send("freeAgency")
    with session(engine, directory, state["id"]) as send:
        market = send("view", screen="Free agents")
    return {r["key"]: (r["cells"][2], r["cells"][3], r["cells"][4]) for r in market["rows"]}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ("control", "candidate", "career", "output"):
        parser.add_argument(arg, type=Path)
    args = parser.parse_args()
    live = read_career(args.career, include_history=False)
    film = live["market"]["lastSeason"]
    assert not any("returnBreakdown" in line for line in film.values())
    returns = sum(line.get("returns", 0) for line in film.values())
    assert returns > 0
    original = audit(args.control.resolve(), args.career, args.output / "control")
    current = audit(args.candidate.resolve(), args.career, args.output / "candidate")
    assert current == original, [(p, original.get(p), v) for p, v in current.items() if original.get(p) != v][:6]
    print("Authenticated retention-to-market save:", len(current), "identical free-agent grades, roles and quotes;",
          returns, "unclassified historical returns")
