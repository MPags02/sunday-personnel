"""Follow dated history rows into their actual boxes after two seasons reuse playoff fixture IDs."""
import argparse
import json
from pathlib import Path
import plistlib
import shutil
import tempfile

from season import engine, read_career
from audit_simulation import advance_offseason


def inspect(send,state,year):
    history = send("view",screen=f"History/{year}")
    results = next(a for a in history["actions"] if a["title"] == "Playoff results")
    page = send("view",screen=results["option"])
    stored = {e["fixture"]: e for e in state.get("otherPlayoffBooks",[]) if e["year"] == year}
    featured = {e["fixture"]: e for e in state.get("filmArchive",[]) if e["year"] == year and e["week"] > 18}
    stored.update(featured)
    assert len(stored) == len(page["rows"])
    if len(stored) < 13: assert page["subtitle"] == f"{len(stored)} of 13 playoff results on file"
    first = None
    checked = players = 0
    for row in page["rows"]:
        game = stored[int(row["key"]) % 1000]
        assert int(row["key"]) == year*1_000 + game["fixture"]
        assert row["cells"][2] == f'{game["awayPoints"]}–{game["homePoints"]}'
        away, home = [state["clubs"][game[k]]["name"] for k in ("away","home")]
        assert row["cells"][1] == f"{away} at {home}"
        actions = {a["title"]:a["option"] for a in row["actions"]}
        assert ("Open game film" in actions) == (game["fixture"] in featured)
        encoded = game.get("gameBook") or game.get("book")
        if encoded is None:
            assert "Box score" not in actions
            continue
        box = send("view",screen=actions["Box score"])
        assert str(year) in box["subtitle"]
        data = plistlib.loads(encoded["data"])
        assert {r["cells"][0]:r["cells"][1:] for r in box["rows"]} == {
            r["label"]:[str(r["away"]),str(r["home"])] for r in data["totals"]}
        for side, club in [("away",away),("home",home)]:
            action = next(a for a in box["actions"] if a["title"] == club+" players")
            people = send("view",screen=action["option"])
            assert [r["cells"][0] for r in people["rows"]] == [p["name"] for p in data[side]]
            players += len(data[side])
        checked += 1
        if game["fixture"] == 272:
            first=dict(id=int(row["key"]),matchup=row["cells"][1],score=row["cells"][2],
                       passer=data["away"][0]["name"],passYards=data["away"][0]["line"]["passYards"])
    return dict(label=page["subtitle"],filed=len(stored),boxes=checked,players=players,openingWildCard=first)


if __name__ == "__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("engine",type=Path)
    p.add_argument("save",type=Path)
    p.add_argument("--advance",action="store_true",help="Start at review, play the next season and reopen the following camp.")
    args=p.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        folder=Path(tmp)
        save=folder/args.save.name
        shutil.copyfile(args.save,save)
        with engine(args.engine,folder) as send:
            send("load",key=save.stem)
            state=read_career(save,include_history=False)
            first_year=state["year"]
            years=[first_year]
            if args.advance:
                advance_offseason(send,save.stem,first_year)
                send("seasonEnd")
                advance_offseason(send,save.stem,first_year+1)
                years.append(first_year+1)
            send("load",key=save.stem)
            state=read_career(save,include_history=False)
            print(json.dumps(dict(reopened=[state["year"],state["week"]],
                                  seasons={year:inspect(send,state,year) for year in years}),indent=2))
