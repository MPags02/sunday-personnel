"""Read the safety, restart and first subsequent down in an ordinary season's Windows books."""
import argparse
import json
from pathlib import Path


def read(folder):
    books = json.loads((folder/"books.json").read_text(encoding="utf8"))
    found=[]
    for week in books:
        events=week["game"]["events"]
        for index,s in enumerate(events):
            if s["points"] != 2 or s.get("scoringTeam") == s["offenseID"]: continue
            kick = events[index+1] if index+1<len(events) else None
            following = events[index+2] if index+2<len(events) else None
            restart = kick.get("safetyKick") if kick else None
            if restart:
                assert kick["kind"]=="kickoff" and restart["kickingClub"]==s["offenseID"]
                assert restart["kickerID"] in kick["defensiveUnit"] and len(kick["defensiveUnit"])==11
                assert kick["offenseID"]==s["scoringTeam"] and len(kick["offensiveUnit"])==11
                if kick.get("returnerID") is not None:
                    assert kick["returnerID"] in kick["offensiveUnit"]
                if following and not kick.get("onside") and kick["points"]==0 and kick["quarter"]==following["quarter"]:
                    if kick.get("returnerID") is not None: expected=kick["spot"]+kick["returnYards"]
                    elif restart.get("shortOfZone"): expected=max(50,kick["spot"])
                    else:
                        expected=35
                        assert kick["spot"]==expected
                    assert following["spot"]==expected and following["offenseID"]==s["scoringTeam"]
            found.append(dict(week=week["week"],snap=s["id"],score=s["detail"],quarter=s["quarter"],
                 clock=s.get("scoringSeconds", s["seconds"]), points=s["points"],scoringClub=s["scoringTeam"],
                 next=kick["detail"] if kick else None, nextQuarter=kick["quarter"] if kick else None,
                 nextKind=kick["kind"] if kick else None, nextSpot=kick["spot"] if kick else None,
                 returned=kick.get("returnYards") if kick else None, freeKick=restart,
                 subsequentSpot=following["spot"] if following else None,
                 subsequentClub=following["offenseID"] if following else None))
    return found


if __name__ == "__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory",type=Path)
    args=parser.parse_args()
    print(json.dumps(read(args.directory),indent=2))
