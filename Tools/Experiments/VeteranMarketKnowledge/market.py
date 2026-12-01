"""Play into spring, compare every market card to its filed opinion, then reopen a real offer."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import sys

root = Path(__file__).resolve().parents[3]
sys.path.insert(0,str(root / "Tools/Experiments/FinalWeekDivisionRace"))
from season import engine, read_career


def play(executable, audit, directory, seed):
    directory.mkdir(parents=True)
    with engine(executable,directory) as send:
        jobs = send("new",seed=seed)
        cid = jobs["careerID"]
        send("job",key=jobs["rows"][0]["key"])
        send("seasonEnd")
        review = read_career(directory / (cid + ".career"),include_history=False)
        interview = send("retention")
        if not interview.get("phase"):
            send("job",key=interview["rows"][0]["key"])
        send("freeAgency")
    saved = directory / (cid + ".career")
    spring = read_career(saved,include_history=False)
    before_bid = directory.parent / f"untouched-market-{seed}"
    before_bid.mkdir()
    shutil.copyfile(saved,before_bid / saved.name)
    club = spring["userClub"]
    active = {p["id"] for p in review["clubs"][club]["players"]}
    raw = directory.parent / f"opinions-{seed}.json"
    subprocess.run([audit,directory,raw],check=True)
    players = json.loads(raw.read_bytes())
    known = [p for p in players if p["opinions"][club]["known"]]
    assert known and all(p["opinions"][club]["known"] for p in players if p["id"] in active)
    scheme = []
    for p in players:
        opinions = [o for o in p["opinions"] if not o["known"]]
        shared = [o for o in opinions if o["matchingSnaps"] >= 150]
        different = [o for o in opinions if o["matchingSnaps"] == 0]
        if shared and different:
            same, other = shared[0], different[0]
            scheme.append(dict(player=p["name"],position=p["position"],recent=p["recentSnaps"],schemeSnaps=same["matchingSnaps"],
                               familiarWidth=same["widthWithEqualScouts"],otherWidth=other["widthWithEqualScouts"]))
    assert scheme and any(r["familiarWidth"] < r["otherWidth"] for r in scheme)
    lookup = {p["id"]:p for p in players}
    with engine(executable,directory) as send:
        send("load",key=cid)
        board = send("view",screen="Free agents")
        for row in board["rows"]:
            p = lookup[int(row["key"])]
            opinion = p["opinions"][club]
            assert row["cells"][2] == row["card"]["grade"] == opinion["grade"]
            assert row["card"]["gradeLabel"] == ("Known OVR" if opinion["known"] else "Scout range")
            if opinion["known"]:
                assert int(opinion["grade"]) == p["actualGrade"] and "On your roster last season" in row["detail"]
        assert len(board["rows"]) == len(players)
        for p in sorted(known,key=lambda p:p["actualGrade"]):
            key = str(p["id"])
            terms = dict(key=key, option="Even", annual=1200, years=1, guaranteed=750)
            if send("previewTerms",**terms)["offerCheck"]["canSubmit"]:
                send("offer",screen="Free agents",**terms)
                break
        else:
            raise AssertionError("No former player could receive a valid offer")
    with engine(executable,directory) as send:
        send("load",key=cid)
        pending = next(r for r in send("view",screen="Pending offers")["rows"] if r["key"]==key)
        send("resolve")
        result = next(r for r in send("view",screen="Bidding results")["rows"] if r["key"]==key)
        for row in (pending,result):
            assert row["card"]["grade"] == str(p["actualGrade"]) and row["card"]["gradeLabel"] == "Known OVR"
    rivals = [o["grade"] for o in p["opinions"] if not o["known"]]
    familiar = next(v for v in players if not v["opinions"][club]["known"] and v["opinions"][club]["matchingSnaps"] >= 150)
    return dict(seed=seed,club=review["clubs"][club]["name"],market=len(players),known=len(known),
                offered=dict(player=p["name"],position=p["position"],grade=p["actualGrade"],rival=rivals[0],
                             filedResult=result["cells"][2]),
                familiarOutsider=dict(player=familiar["name"],scout=familiar["opinions"][club]["grade"],
                                      schemeSnaps=familiar["opinions"][club]["matchingSnaps"]),schemeComparisons=scheme)


if __name__ == "__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine",type=Path)
    parser.add_argument("observer",type=Path)
    parser.add_argument("output",type=Path)
    parser.add_argument("seed",type=int)
    args=parser.parse_args()
    result=play(args.engine.resolve(),args.observer.resolve(),args.output / str(args.seed),args.seed)
    (args.output / f"result-{args.seed}.json").write_text(json.dumps(result,indent=2)+"\n",encoding="utf8")
