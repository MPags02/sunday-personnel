"""Read the safety, restart and first subsequent down in an ordinary season's Windows books."""
import argparse
import json
from pathlib import Path
import shutil

from film import engine, read_career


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


def play(args):
    folder=args.directory.resolve()
    folder.mkdir(parents=True,exist_ok=False)
    with engine(args.engine, folder) as send:
        if args.career:
            state=read_career(args.career,include_history=False)
            assert state["week"]==1
            key=state["id"]
            save=folder/(key+".career")
            shutil.copyfile(args.career,save)
            send("load",key=key)
        else:
            jobs=send("new",seed=args.seed)
            key=jobs["careerID"]
            save=folder/(key+".career")
            send("job",key=jobs["rows"][0]["key"])
        games=[]
        for week in range(1,19):
            send("week")
            state=read_career(save,include_history=False)
            book=state.get("latestGame") or {}
            fixture=(book.get("playedFixture") or {}).get("scheduled") or {}
            if fixture.get("week")==week: games.append(dict(week=week,game=book))
        assert state["week"]==19 and len(games)==17
        (folder/"books.json").write_text(json.dumps(games),encoding="utf8")
        send("load",key=key)
        assert read_career(save,include_history=False)["statistics"]==state["statistics"]


if __name__ == "__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory",type=Path)
    parser.add_argument("--engine",type=Path,help="Play a new season in an empty directory before inspecting the gamebooks.")
    start=parser.add_mutually_exclusive_group()
    start.add_argument("--career",type=Path,help="Existing week-one career.")
    start.add_argument("--seed",type=int,help="New 2026 league using the first ordinary job offer.")
    args=parser.parse_args()
    if args.engine:
        if not args.career and args.seed is None: parser.error("--engine requires --career or --seed")
        play(args)
    print(json.dumps(read(args.directory),indent=2))
