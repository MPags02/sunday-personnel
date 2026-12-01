"""Open identical released saves in both engines, then draft and reopen the filed report."""
import argparse
import json
from pathlib import Path
import shutil

from record import pickable, read_career, session


def copy_save(source, directory):
    directory.mkdir(parents=True, exist_ok=False)
    identity = read_career(source, include_history=False)["id"]
    save = directory / (identity + ".career")
    shutil.copyfile(source, save)
    return identity, save


def inspect(engine, source, directory, prospect, draft):
    identity, save = copy_save(source, directory)
    with session(engine, directory, identity) as send:
        scouting = send("view", screen="Scouting")
        rows = {r["key"]:r["scouting"] for r in scouting["rows"] if "scouting" in r}
        profile = rows[prospect]
        market = send("view", screen="Free agents")
        veterans = {r["key"]:{"name":r["cells"][0], "detail":r["detail"], "reports":r.get("reports",{})}
                    for r in market["rows"] if r["cells"][1] in ("K","P")}
        if draft:
            for _ in range(6):
                send("resolve")
            board = send("draft")
            picked = False
            while board.get("phase") == "Draft":
                pool = pickable(board)
                if not picked and int(board["subtitle"].split("Round ")[1][0]) >= 4:
                    pick = next(r for r in pool if r["key"] == prospect)
                    picked = True
                else:
                    pick = next((r for r in pool if r["scouting"]["position"] in ("OT","CB","WR","LB")),pool[0])
                board = send("pick", key=pick["key"], screen="Scouting")
            assert picked
            camp = send("finishPreseason")
            proposal = next(r for r in camp["rows"] if r["key"] == prospect)
            if proposal["cells"][2] != "Keep":
                send("protect", key=prospect, screen="Cutdown")
            send("camp")
            send("next")
    outcome = None
    if draft:
        with session(engine, directory, identity) as send:
            row = next(r for r in send("view",screen="Roster")["rows"] if r["key"] == prospect)
            notes = row["reports"]["draft"]
        archive = read_career(save, include_history=False)
        filed = archive["draftArchive"][prospect]["filedSkillRatings"][str(archive["userClub"])]
        assert filed == [r for r in profile["ratings"] if "low" in r], (filed, profile["ratings"])
        for r in filed:
            if r.get("twoYearChange"):
                assert any(r["label"] in line and r["twoYearChange"] in line for line in notes)
        outcome = {"notes":notes,"filed":filed}
    return rows, veterans, outcome


def verify(control, candidate, league, output, prospect):
    source = league / "first-free-agency.career"
    a, af, _ = inspect(control, source, output/"baseline", prospect, False)
    b, bf, file = inspect(candidate, source, output/"candidate", prospect, True)
    assert set(a) == set(b) and set(af) == set(bf)
    earned = 0
    for key in a:
        if a[key]["position"] not in ("K","P"):
            assert a[key]["ratings"] == b[key]["ratings"]
            continue
        for old,new in zip(a[key]["ratings"],b[key]["ratings"],strict=True):
            assert {k:v for k,v in new.items() if k != "twoYearChange"} == old
            if new["id"] in (0,2) and "low" in new:
                assert new.get("twoYearChange")
                earned += 1
            else:
                assert "twoYearChange" not in new
    assert earned >= 2
    market_notes=[]
    for k in af:
        assert af[k]["detail"]==bf[k]["detail"]
        x,y = af[k]["reports"],bf[k]["reports"]
        assert {k:v for k,v in x.items() if k!="development"} == {k:v for k,v in y.items() if k!="development"}
        orig, new = x.get("development",[]), y.get("development",[])
        if orig != new:
            assert new[:-1] == orig and new[-1].startswith("2-year outlook")
            market_notes.append([bf[k]["name"],new[-1]])
    assert market_notes
    # The baseline camp has already filed the original. The new engine must keep its
    # prior view even when the same draft class has an active outlook in the other save.
    identity, save = copy_save(league/"first-cutdown.career",output/"old-camp")
    with session(candidate, save.parent, identity) as send:
        camp = send("view", screen="Cutdown")
        proposal = next(r for r in camp["rows"] if r["key"]==prospect)
        if proposal["cells"][2] != "Keep":
            send("protect", key=prospect, screen="Cutdown")
        send("camp")
        send("next")
    with session(candidate, save.parent, identity) as send:
        old = next(r for r in send("view",screen="Roster")["rows"] if r["key"]==prospect)["reports"]["draft"]
    assert not any("2-year change" in line for line in old)
    assert any("Leg strength" in line for line in old)
    receipt={"name":b[prospect]["name"],"rank":b[prospect]["rank"],"live":b[prospect]["ratings"],
             "prospectsCompared":len(a),"earnedSpecialistSkillOutlooks":earned,"veterans":market_notes,
             "newOriginal":file,"oldOriginal":old}
    (output/"receipt.json").write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+"\n",encoding="utf8")
    print(receipt["name"],receipt["rank"],earned,"earned skills",len(market_notes),"market comparisons")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    for k in ("control","candidate","league","empty_output"):
        cli.add_argument(k,type=Path)
    cli.add_argument("prospect")
    args=cli.parse_args()
    verify(args.control.resolve(),args.candidate.resolve(),args.league,args.empty_output,args.prospect)
