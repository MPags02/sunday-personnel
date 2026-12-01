"""Reopen the following season and compare the prior history menu with the boxes still on file."""
import argparse
import json
from pathlib import Path
import shutil
import tempfile

from season import engine, read_career
from audit_simulation import advance_offseason


def check(exe, source, directory):
    save = directory / source.name
    shutil.copyfile(source, save)
    year = read_career(save,include_history=False)["year"]
    with engine(exe,directory) as play:
        play("load",key=save.stem)
        advance_offseason(play,save.stem,year)
        history = play("view",screen=f"History/{year}")
        new_schedule = play("view",screen="Schedule/19")
        state = read_career(save,include_history=False)
        other = [g for g in state["otherPlayoffBooks"] if g["year"]==year]
        first = min(other,key=lambda g:g["fixture"])
        return dict(currentSeason=state["year"],currentWeek=state["week"],
                    seasonHistory=history["subtitle"],actions=history["actions"],
                    championship=history["rows"][0]["actions"],newWildCards=len(new_schedule["rows"]),
                    recordedOpponentBoxes=len(other),firstOpponentBox={
                        k:first[k] for k in ("year","week","fixture","away","home","awayPoints","homePoints")})


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("engine",type=Path)
    p.add_argument("review",type=Path)
    a=p.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        print(json.dumps(check(a.engine,a.review,Path(tmp)),indent=2))
