"""Compare a real free-agent quote while the GM assigns and releases each return job."""
import argparse
from pathlib import Path
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import session


def replay(engine, source, directory, target):
    directory.mkdir(parents=True, exist_ok=False)
    shutil.copyfile(source, directory / source.name)

    def quote(send):
        rows = send("view", screen="Free agents")["rows"]
        return next(row["cells"] for row in rows if row["key"] == str(target))

    with session(engine, directory, source.stem) as send:
        initial = quote(send)
        snapshots = [initial]
        for duty in ("PR", "KR"):
            screen = "Return depth/" + duty
            page = send("view", screen=screen)
            assert page["subtitle"].endswith("Coach selects")
            incumbent = next(r for r in page["rows"] if r["actions"] and "Staff projection" in r["cells"][1])
            page = send("setReturner", key=incumbent["key"], option=duty, screen=screen)
            snapshots.append(quote(send))
            print(page["subtitle"], snapshots[-1], flush=True)
        assert [card[3].split(" + ")[-1] for card in snapshots[:2]] == ["KR/PR", "KR"]
        assert " + " not in snapshots[2][3] and all(card[:3] == initial[:3] for card in snapshots)
        dollars = [float(card[4].strip("$M")) for card in snapshots]
        assert dollars[0] > dollars[1] > dollars[2]
    with session(engine, directory, source.stem) as send:
        assert quote(send) == snapshots[2]
        for duty, expected in zip(("KR", "PR"), snapshots[1::-1]):
            screen = "Return depth/" + duty
            page = send("clearReturner", option=duty, screen=screen)
            restored = quote(send)
            assert restored == expected
            print(page["subtitle"], restored, flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("spring", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--player", type=int, default=913)
    args = parser.parse_args()
    replay(args.engine.resolve(), args.spring.resolve(), args.output.resolve(), args.player)
