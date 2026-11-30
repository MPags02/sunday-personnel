"""Follow a scored safety into film in the Windows UI protocol, then reopen the same save."""
import argparse
import json
from pathlib import Path
import runpy
import shutil
import sys

ROOT=Path(__file__).resolve().parents[3]
sys.path.insert(0,str(ROOT/"Tools"))
from audit_simulation import read_career

engine=runpy.run_path(str(ROOT/"Windows/test-spring-bid-order.py"))["engine"]


def film(args):
    directory=args.directory.resolve()
    directory.mkdir(parents=True,exist_ok=False)
    key=read_career(args.career,include_history=False)["id"]
    save=directory/(key+".career")
    shutil.copyfile(args.career,save)
    with engine(args.engine,directory) as act:
        act("load",key=key)
        for _ in range(1 if args.existing_game else 18):
            if not args.existing_game:
                act("week")
            state=read_career(save,include_history=False)
            book=state.get("latestGame") or {}
            events=book.get("events",[])
            pair=next(((s,k) for s,k in zip(events,events[1:]) if s["points"]==2
                       and s["scoringTeam"]!=s["offenseID"] and s["quarter"]==k["quarter"]),None)
            if pair: break
        else: raise ValueError("The career did not produce a same-period safety and next play.")
        score,kick=pair
        wanted={str(score["id"]),str(kick["id"])}
        def rows():
            return [r for r in act("view",screen="Film")["rows"] if r["key"] in wanted]
        before=rows()
        act("load",key=key)
        after=rows()
        assert len(before)==2 and before==after
        if kick.get("safetyKick"):
            assert "Safety kick" in after[-1]["cells"][2] or "safety kick" in after[-1]["cells"][2]
        archive=act("view",screen="Archive")
        last=archive["rows"][0]
        entry=act("view", screen=last["actions"][0]["option"])
        return dict(week=book["playedFixture"]["scheduled"]["week"],scoreboard=[book["homePoints"],book["awayPoints"]],
                    rows=[dict(cells=r["cells"],details=r.get("detail"),chart=r.get("snapChart")) for r in after],
                    archiveHasScore=any(r["key"]==str(score["id"]) for r in entry["rows"]),
                    archiveHasNextPlay=any(r["key"]==str(kick["id"]) for r in entry["rows"]))


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine",type=Path)
    parser.add_argument("career",type=Path)
    parser.add_argument("directory",type=Path)
    parser.add_argument("--existing-game",action="store_true",help="Open the previously filed game without advancing a week.")
    print(json.dumps(film(parser.parse_args()),indent=2))
