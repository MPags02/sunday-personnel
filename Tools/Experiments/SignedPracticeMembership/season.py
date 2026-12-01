"""Reopen an active-only spring archive, then play a practice signing and release before the first snap."""

import argparse
import json
from pathlib import Path
import runpy
import shutil
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Tools"))
from audit_simulation import read_career

engine = runpy.run_path(str(ROOT / "Windows/test-spring-bid-order.py"))["engine"]


def card(send, screen, player):
    return next(r for r in send("view", screen=screen)["rows"] if r["key"] == str(player))["card"]


def archived(engine_path, source, folder, previous):
    folder.mkdir()
    copy = folder / source.name
    shutil.copyfile(source, copy)
    state = read_career(copy, include_history=False)
    assert (
        state["market"]["lastRosterSeason"]["complete"]
        and "practiceByClub" not in state["market"]["lastRosterSeason"]
    )
    with engine(engine_path, folder) as send:
        send("load", key=copy.stem)
        garza = card(send, "Free agents", 4054)
        malone = card(send, "Free agents", 3108)
        assert garza["grade"] == ("72–80" if previous else "75")
        assert malone["grade"] == "94"
        if not previous:
            assert garza["gradeLabel"] == "Known OVR"
            send(
                "offer", screen="Free agents", key="4054", annual=1000, guaranteed=500, years=1, option="Even"
            )
            send("load", key=copy.stem)
            assert card(send, "Pending offers", 4054)["grade"] == "75"
        return {"Garza": garza["grade"], "Malone": malone["grade"]}


def play(engine_path, folder):
    folder.mkdir()
    with engine(engine_path, folder) as send:
        jobs = send("new", seed=4812)
        key = jobs["careerID"]
        send("job", key=jobs["rows"][0]["key"])
        file = folder / (key + ".career")
        # The third quarterback leaves this week's active roster and opens room for minimum wages.
        send("release", key="3101")
        page = send("view", screen="Free agents")
        chosen = next(r for r in page["rows"] if any(a["code"] == "practice" for a in r["actions"]))
        id = int(chosen["key"])
        send("practice", key=str(id))
        send("load", key=key)
        at_signing = card(send, "Reserves", id)
        assert not at_signing["grade"].isdigit()
        send("releasePractice", key=str(id))
        send("load", key=key)
        same_week = read_career(file, include_history=False)
        user = same_week["userClub"]
        assert id not in [p["id"] for p in same_week["clubs"][user]["players"]]
        assert id not in [p["id"] for p in same_week["market"]["reserves"]["practice"].get(str(user), [])]
        assert str(id) not in same_week["statistics"] and not same_week["market"].get("trainingThisSeason")
        assert not card(send, "Free agents", id)["grade"].isdigit()
        send("seasonEnd")
        end = read_career(file, include_history=False)
        filed = end["market"]["lastRosterSeason"]
        assert id in filed["practiceByClub"][str(user)] and id not in filed["playersByClub"][str(user)]
        assert not end["teamStatistics"].get(str(user), {}).get(str(id), {}).get("snaps", 0)
        assert (
            not end["market"]["trainingThisSeason"]
            .get("healthyWeeksByClub", {})
            .get(str(user), {})
            .get(str(id), 0)
        )
        send("retention")
        send("freeAgency")
        send("load", key=key)
        spring = read_career(file, include_history=False)
        employer = next((t["id"] for t in spring["clubs"] if any(p["id"] == id for p in t["players"])), None)
        current = card(send, "Free agents" if employer is None else f"Club/{employer}", id)
        assert current["grade"].isdigit() and current["gradeLabel"] == "Known OVR"
        return dict(
            id=id,
            name=current["name"],
            club=user,
            atSigning=at_signing["grade"],
            priorPractice=current["grade"],
            activeSnaps=0,
            recordedPracticeWeeks=0,
        )


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("engine", type=Path)
    p.add_argument("previous_engine", type=Path)
    p.add_argument("original_free_agency", type=Path)
    p.add_argument("directory", type=Path)
    a = p.parse_args()
    a.directory.mkdir()
    print(
        json.dumps(
            dict(
                original=archived(a.previous_engine, a.original_free_agency, a.directory / "original", True),
                candidate=archived(a.engine, a.original_free_agency, a.directory / "candidate", False),
                shortStint=play(a.engine, a.directory / "short"),
            ),
            indent=2,
        )
    )
