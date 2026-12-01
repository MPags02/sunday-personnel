"""Set split duties at cutdown, approve the 53, exit, and reopen Week 1."""
import argparse
from pathlib import Path
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import read_career, save_json, session

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("engine", type=Path)
parser.add_argument("cutdown", type=Path)
parser.add_argument("empty_folder", type=Path)
parser.add_argument("--check-workload-and-exhibition", action="store_true")
args = parser.parse_args()
folder = args.empty_folder.resolve()
folder.mkdir(parents=True)
career = read_career(args.cutdown, include_history=False)["id"]
shutil.copyfile(args.cutdown, folder / (career + ".career"))
with session(args.engine.resolve(), folder, career) as send:
    cuts = send("view", screen="Cutdown")
    assert cuts["actions"][0]["code"] == "camp"
    assert any(c["option"] == "Return depth/KR" for c in cuts["actions"] if c["code"] == "navigate")
    for duty, player in (("KR", "1610"), ("PR", "1510")):
        before = send("view", screen="Return depth/" + duty)
        assert "Coach selects" in before["subtitle"]
        row = next(r for r in before["rows"] if r["key"] == player)
        if args.check_workload_and_exhibition and duty == "KR":
            assert "2027 preseason" in row["cells"][2] and "7 for 185 yd" in row["cells"][2]
        if args.check_workload_and_exhibition and duty == "PR":
            beck = next(r for r in before["rows"] if r["key"] == "1612")
            assert "2027 preseason" in beck["cells"][2] and "5 for 106 yd" in beck["cells"][2]
            assert "2026 regular season" in beck["detail"] and "2 muffs, 0 lost" in beck["detail"]
        action = next(a for a in row["actions"] if a["code"] == "setReturner")
        send(action["code"], screen=before["screen"], key=player, option=action["option"])
    send("camp")
    send("next")
with session(args.engine.resolve(), folder, career) as send:
    pages = [send("view", screen="Return depth/" + x) for x in ("KR", "PR")]
    assert pages[0]["rows"][0]["cells"][:2] == ["Mateo Hayes", "WR1 · KR1"]
    assert pages[1]["rows"][0]["cells"][:2] == ["Abraham Walden", "WR7 · PR1"]
    assert "13 for 222 yd" in pages[1]["rows"][0]["cells"][2]
    assert any(r["key"] == "3027158" and r["cells"][2] == "No recorded punt returns" for r in pages[1]["rows"])
    if args.check_workload_and_exhibition:
        restored = send("clearReturner", screen="Return depth/KR", option="KR")
        assert restored["rows"][0]["cells"][0] == "Laurence Collins"
        assert "Coach’s choice" in restored["rows"][0]["cells"][1]
        assert send("view", screen="Return depth/PR")["subtitle"] == "PR1 · Abraham Walden"
    save_json(folder / "reopened.json", pages)
    print([p["subtitle"] for p in pages])
