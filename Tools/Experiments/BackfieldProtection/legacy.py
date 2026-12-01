"""Open the same already-filed RB and unfinished 2027 board with two Windows engines."""
import argparse
import json
from pathlib import Path
import shutil

from choices import find, read_career, session


def copy_session(engine,original,folder,room):
    state=read_career(original,include_history=False)
    folder.mkdir(parents=True,exist_ok=False)
    shutil.copyfile(original,folder/(state["id"]+".career"))
    with session(engine,folder,state["id"]) as send:
        return send("view",screen=room)


def check(control,candidate,league,output):
    meta=json.loads((league/"choices.json").read_text(encoding="utf8"))
    player=meta["alternatives"][0]["id"]
    draft=league/"on-clock.career"
    old=copy_session(control,draft,output/"control-board","Scouting")
    new=copy_session(candidate,draft,output/"candidate-board","Scouting")
    total=0
    for entry in old["rows"]:
        original=entry.get("scouting")
        if not original:continue
        current=find(new,entry["key"])
        today=current["scouting"]
        assert today["ratings"]==original["ratings"] and today["brief"]==original["brief"]
        assert [role for role in today["roles"] if role["name"]!="Backfield protection"]==original["roles"]
        assert not any(a["code"]=="film" and a.get("option")=="Backfield protection" for a in current.get("actions",[]))
        total+=1
    state=read_career(draft,include_history=False)
    with session(candidate,output/"candidate-board",state["id"]) as send:
        selected=send("boardRole",key=player,option="Backfield protection",screen="Scouting")
        note=find(selected,player)["scouting"]["brief"]
        assert note["takeaway"]=="No college pickups to evaluate."
        try:
            send("film",key=player,option="Backfield protection",screen="Scouting")
        except ValueError:
            pass
        else:
            raise AssertionError("Missing old film was invented")
    finished,=(league/"choice-0").glob("*.career")
    a=find(copy_session(control,finished,output/"control-player","Roster"),player)
    b=find(copy_session(candidate,finished,output/"candidate-player","Roster"),player)
    assert a["reports"]["draft"]==b["reports"]["draft"]
    assert a["reports"]["draftOverview"]==b["reports"]["draftOverview"]
    receipt={"checkedReports":total,"original":a["reports"]["draftOverview"],"unrecordedCollegeFilm":note}
    (output/"legacy.json").write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+"\n",encoding="utf8")


if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    for field in ("control","candidate","league","output"):cli.add_argument(field,type=Path)
    a=cli.parse_args()
    check(a.control.resolve(),a.candidate.resolve(),a.league,a.output)
