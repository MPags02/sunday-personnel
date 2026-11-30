"""Compare final schedule navigation to the actual saved team totals and both player books."""
import argparse
import json
from pathlib import Path
import plistlib
import shutil
import tempfile

from season import engine, read_career


def check(exe, folder):
    save, = folder.glob("*.career")
    state = read_career(save, include_history=False)
    year = state["year"]
    source = {e["fixture"]: e for e in (state.get("otherPlayoffBooks") or []) if e["year"] == year}
    source.update({e["fixture"]: e for e in state["filmArchive"] if e["year"] == year and e["week"] > 18})
    results = []
    with tempfile.TemporaryDirectory() as directory, engine(exe, Path(directory)) as send:
        shutil.copyfile(save, Path(directory) / save.name)
        send("load", key=state["id"])
        for week in range(19,23):
            schedule = send("view",screen=f"Schedule/{week}")
            for row in schedule["rows"]:
                saved = source[int(row["key"])]
                assert row["cells"][2] == f'{saved["awayPoints"]}–{saved["homePoints"]} · Final'
                book = plistlib.loads((saved.get("gameBook") or saved["book"])["data"])
                actions = row["actions"]
                opened = None
                if link := next((a for a in actions if a["title"] in ["Open game film","Box score","Open box score"]),None):
                    opened = send("view",screen=link["option"])
                    if link["title"] == "Open game film":
                        action = next(a for a in opened["actions"] if a["title"]=="Box score")
                        opened = send("view",screen=action["option"])
                    all_totals = {t["label"]: [str(t["away"]),str(t["home"])] for t in book["totals"]}
                    assert {r["cells"][0]: r["cells"][1:] for r in opened["rows"]} == all_totals
                    if link["title"] != "Open game film":
                        actions_on_box = {a["title"]:a["option"] for a in opened["actions"]}
                        assert actions_on_box["Back to round"] == f"Schedule/{week}"
                        assert "Key plays" not in actions_on_box and "Scoring plays" not in actions_on_box
                    for side in ["away","home"]:
                        team_name = state["clubs"][saved[side]]["name"]
                        action = next(a for a in opened["actions"] if a["title"] == team_name+" players")
                        players = send("view",screen=action["option"])
                        assert [r["cells"][0] for r in players["rows"]] == [p["name"] for p in book[side]]
                        for row_on_page, player in zip(players["rows"], book[side]):
                            line = player["line"]
                            if player.get("position") == "QB" and line["attempts"]:
                                actual = row_on_page["cells"][2]
                                assert f'{line["completions"]}/{line["attempts"]} comp/att' in actual
                                assert f'{line["passYards"]} pass yd' in actual
                                assert f'{line["passTD"]} TD' in actual
                                assert f'{line["interceptions"]} INT' in actual
                results.append(dict(week=week, fixture=saved["fixture"], matchup=row["cells"], canOpen=opened is not None,
                    actions=[a["title"] for a in actions], firstVisitor=book["away"][0]["name"],
                    passerLine={k:book["away"][0]["line"][k] for k in ["attempts","completions","passYards","passTD"]},
                    teamTotals=len(book["totals"]),playerLines=len(book["home"])+len(book["away"])))
    assert len(results)==13
    return results


def unfiled(exe, fixture):
    state = read_career(fixture, include_history=False)
    known = {row["fixture"] for row in state.get("otherPlayoffBooks",[]) if row["year"] == state["year"]}
    featured = {row["fixture"] for row in state.get("filmArchive",[]) if row["year"] == state["year"] and row["week"] > 18}
    counts = dict(upcoming=0, unrecorded=0, featured=0)
    with tempfile.TemporaryDirectory() as directory:
        folder = Path(directory)
        shutil.copyfile(fixture,folder/(state["id"]+".career"))
        with engine(exe,folder) as send:
            send("load",key=state["id"])
            for week in range(19,23):
                schedule = send("view",screen=f"Schedule/{week}")
                for row in schedule["rows"]:
                    game_id = int(row["key"])
                    actions = {a["title"] for a in row["actions"]}
                    if game_id in featured:
                        assert "Open game film" in actions
                        counts["featured"] += 1
                    elif game_id not in known:
                        assert not actions.intersection({"Open game film","Open box score","Box score"})
                        counts["upcoming" if row["cells"][2] == "Upcoming" else "unrecorded"] += 1
    return counts


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine",type=Path)
    parser.add_argument("root",type=Path)
    parser.add_argument("--unfiled",type=Path,help="Reopen a legacy or upcoming playoff schedule and check missing boxes.")
    args=parser.parse_args()
    if args.unfiled:
        print(json.dumps(unfiled(args.engine,args.unfiled)))
        raise SystemExit(0)
    totals={}
    for folder in sorted(args.root.glob("career-*")):
        totals[folder.name]=check(args.engine,folder)
    print(json.dumps(totals,indent=2,ensure_ascii=True))
