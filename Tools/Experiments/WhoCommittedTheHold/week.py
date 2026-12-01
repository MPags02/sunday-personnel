"""Play one week from a copied GM checkpoint, reopen it and read a named holding call on Windows."""
import argparse
from pathlib import Path
import json
import shutil

from season import engine, read_career


def week(binary, original, fresh, number):
    fresh.mkdir(parents=True)
    save=fresh/original.name
    shutil.copyfile(original,save)
    with engine(binary.resolve(),fresh.resolve()) as send:
        send("load",key=save.stem)
        send("week")
        send("load",key=save.stem)
        state=read_career(save,include_history=False)
        book=state["latestGame"]
        play=next(p for p in book["events"] if p["id"]==number)
        assert "holding" in play["detail"].casefold()
        team=play["offenseID"]
        film=send("view",screen="Film")
        row=next(r for r in film["rows"] if r["key"]==str(number))
        flags=send("view",screen=f"Box/{team}/stat/Accepted penalties")
        assert (str(number) in {r["key"] for r in flags["rows"]})==(play["kind"]=="offensivePenalty")
        block=play.get("offensiveHolding",{}).get("block")
        if block:
            assert block["blockerID"] in play["offensiveUnit"] and block["defenderID"] in play["defensiveUnit"]
            for club,pid in [(team,block["blockerID"]),(book["awayID"] if team==book["homeID"] else book["homeID"],block["defenderID"])]:
                snaps=send("view",screen=f"Box/{club}/player/{pid}")
                assert str(number) in {r["key"] for r in snaps["rows"]}
        return {"week":book["playedFixture"],"score":[book["homePoints"],book["awayPoints"]],
                "play":play["id"],"kind":play["kind"],"yards":play["yards"],"detail":play["detail"],
                "main_row":row["cells"],"holding_chart":[s for s in (row.get("snapChart") or []) if "holding" in s.casefold()],
                "who_played_the_block":block}


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    for arg in ("binary","checkpoint","fresh"): parser.add_argument(arg,type=Path)
    parser.add_argument("play",type=int)
    args=parser.parse_args()
    print(json.dumps(week(args.binary,args.checkpoint,args.fresh,args.play),indent=2))
