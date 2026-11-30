"""Follow a headless Windows GM career from the final regular-season games into the postseason."""
import argparse
import json
import runpy
from pathlib import Path
import shutil
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Tools"))
from audit_simulation import read_career

engine = runpy.run_path(str(ROOT / "Windows/test-spring-bid-order.py"))["engine"]


def snapshot(send, state):
    fields = [send("view", screen=f"Playoff picture/{conference}") for conference in range(2)]
    pages = {name: send("view", screen=name) for name in ["Office", "Schedule", "Archive", "History"]}
    playoff = [f for f in state["schedule"] if f["week"] > 18]
    return {
        "fields": [[dict(club=int(row["key"]), cells=row["cells"], detail=row.get("detail"))
                    for row in field["rows"]] for field in fields],
        "regular": [f for f in state["schedule"] if f["week"] <= 18],
        "postseason": playoff,
        "names": [t["name"] for t in state["clubs"]],
        "office": [pages["Office"]["subtitle"], pages["Office"]["rows"][0]],
        "schedule": pages["Schedule"], "history": pages["History"], "archive": pages["Archive"],
    }


def run(exe, directory, seed, offer):
    directory.mkdir(parents=True)
    with engine(exe, directory) as send:
        jobs = send("new", seed=seed)
        key = jobs["careerID"]
        club = int(jobs["rows"][offer]["key"])
        send("job", key=str(club))
        save = directory / (key+".career")
        observation = {}
        for week in range(1, 24):
            if week >= 17:
                state = read_career(save, include_history=False)
                assert state["week"] == week
                observation[week] = snapshot(send, state)
                if week in (18,19):
                    shutil.copyfile(save, directory / f"week-{week}.fixture")
            if week < 23:
                send("week")
        send("load", key=key)
        after = snapshot(send, read_career(save, include_history=False))
        assert all(after[k] == observation[23][k] for k in
                   ["fields","postseason","office","schedule","history","archive"])
    (directory / "study.json").write_text(json.dumps(dict(seed=seed, offer=offer, club=club, weeks=observation)),
                                          encoding="utf8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("directory", type=Path)
    parser.add_argument("seed", type=int)
    parser.add_argument("offer", type=int, nargs="?", default=0)
    args = parser.parse_args()
    run(args.engine, args.directory, args.seed, args.offer)
