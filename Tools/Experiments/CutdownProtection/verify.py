"""Compare real camp plans against the independent protection replay and the original game."""
import argparse
import json
from pathlib import Path
import shutil
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import read_career, session


def entries(page):
    return {r["key"]: tuple(r["cells"]) for r in page["rows"]}


def play(engine, fixture, root, targets, revised):
    state = read_career(fixture, include_history=False)
    career = state["id"]
    with tempfile.TemporaryDirectory(dir=root) as tmp:
        folder = Path(tmp)
        save = folder / (career + ".career")
        shutil.copyfile(fixture, save)
        with session(engine, folder, career) as send:
            initial = send("view", screen="Cutdown")
            assert "changes to the proposed 53" not in initial["subtitle"]
            pages = []
            for key in targets:
                pages.append(send("protect", key=key, screen="Cutdown"))
            singles = pages[0]
            if revised and targets[0] == "3027027":
                assert singles["subtitle"].splitlines()[0] == "Keep Keane Coleman · Skip signing Alec Jordan"
            if revised and targets[0] == "3027145":
                assert singles["subtitle"].splitlines()[0] == "Keep Silas Joseph · Release Mateo Ortiz"
            multi = []
            if len(targets) > 1 and revised:
                assert pages[-1]["subtitle"].startswith("4 changes to the proposed 53")
                assert any(a.get("option") == "Cutdown changes" for a in pages[-1]["actions"])
                multi = [r["cells"] for r in send("view", screen="Cutdown changes")["rows"]]
                assert len(multi) == 4
        with session(engine, folder, career) as send:
            reloaded = send("view", screen="Cutdown")
            assert reloaded["subtitle"] == pages[-1]["subtitle"]
            assert entries(reloaded) == entries(pages[-1])
            for key in reversed(targets):
                restored = send("unprotect", key=key, screen="Cutdown")
            assert entries(restored) == entries(initial)
            assert restored["subtitle"] == initial["subtitle"]
            for key in targets:
                send("protect", key=key, screen="Cutdown")
            send("camp")
            roster = entries(send("view", screen="Roster"))
        assert len(roster) == 53
        return {"plan": entries(pages[-1]), "active": roster, "summary": reloaded["subtitle"], "review": multi}


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("original", type=Path)
    cli.add_argument("candidate", type=Path)
    cli.add_argument("leagues", type=Path)
    args = cli.parse_args()
    for seed, targets in [(90588, ["3027027"]), (90581, ["3027145"]), (90588, ["3027027", "3027109"])]:
        path = args.leagues / str(seed) / "challenge" / "before-cuts.career"
        old = play(args.original.resolve(), path, args.leagues, targets, False)
        new = play(args.candidate.resolve(), path, args.leagues, targets, True)
        assert old["plan"] == new["plan"] and old["active"] == new["active"]
        assert new["summary"].splitlines()[-1] == old["summary"]
        print(seed, targets, new["summary"], json.dumps(new["review"], ensure_ascii=False), flush=True)
