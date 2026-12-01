"""Open both Felix Smith interception returns from the regular-season finale of seed 51272."""
import argparse
import json
from pathlib import Path
import runpy
import shutil
import sys
ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Tools"))
from audit_simulation import read_career
engine = runpy.run_path(str(ROOT / "Windows/test-spring-bid-order.py"))["engine"]

def create(executable, folder):
    folder.mkdir()
    with engine(executable, folder) as send:
        jobs = send("new", seed=51272)
        send("job", key="3")
        send("raise", screen="Roster", key="342")
        for week in range(18):
            send("week")
    return folder / (jobs["careerID"] + ".career")

def check(executable, original, folder, changed):
    folder.mkdir()
    file = folder / original.name
    shutil.copyfile(original, file)
    state = read_career(file, include_history=False)
    game = state["latestGame"]
    assert game["homePoints"] == 30 and game["awayPoints"] == 3
    picks = [p for p in game["events"] if p.get("defenderID") == 342 and p.get("pass", {}).get("result") == "intercepted"]
    assert [(p["id"], p["returnYards"], p["yards"]) for p in picks] == [(64,42,0),(127,11,0)]
    start = next(p for p in game["events"] if p["id"] > 127)
    assert start["offenseID"]==3 and start["spot"]==66 and start["down"]==1
    with engine(executable, folder) as send:
        send("load", key=file.stem)
        page=send("view",screen="Box/3/player/342")
        assert page["title"]=="Felix Smith"
        rows=[next(r for r in page["rows"] if r["key"]==str(p["id"])) for p in picks]
        assert rows[0]["cells"][3]=="42 return" and rows[1]["cells"][3]==("11 return" if changed else "0")
        assert ["touchdown" in r["cells"][2] for r in rows]==[True,False]
        assert all("Interception: Felix Smith" in r["detail"] for r in rows)
        return dict(score="Fox River 30, Lake City 3",scoring=rows[0]["cells"],
                    nonScoring=rows[1]["cells"],nextOffense="Fox River",nextSpot=66)

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("previous",type=Path);p.add_argument("candidate",type=Path);p.add_argument("output",type=Path)
    p.add_argument("--career",type=Path)
    a=p.parse_args();a.output.mkdir()
    source=a.career or create(a.previous,a.output/"filed")
    print(json.dumps({k:check(exe,source,a.output/k,k=="candidate") for k,exe in [("previous",a.previous),("candidate",a.candidate)]},indent=2))
