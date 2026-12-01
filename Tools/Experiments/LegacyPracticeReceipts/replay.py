"""Play the old seed 4812 career or reopen its saved spring with two headless Windows engines."""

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


def create(old_engine, directory):
    directory.mkdir()
    with engine(old_engine, directory) as send:
        jobs = send("new", seed=4812)
        key = jobs["careerID"]
        send("job", key=jobs["rows"][0]["key"])
        send("release", key="3101")
        send("practice", key="4054")
        send("releasePractice", key="4054")
        send("seasonEnd")
        send("retention")
        send("freeAgency")
    return directory / (key + ".career")


def inspect(source, before, after, directory):
    state = read_career(source, include_history=False)
    market = state["market"]
    club, player, year = state["userClub"], 4054, state["year"]
    assert club == 31 and year == 2026 and market["lastRosterSeason"]["complete"]
    assert "practiceByClub" not in market["lastRosterSeason"]
    receipts = [r for r in market["transactionSeasons"][str(year)] if r.get("playerIDs") == [player]
                and r.get("clubIDs") == [club] and r["phase"] == "Season" and "practice squad" in r["summary"]]
    assert [r["week"] for r in receipts] == [1, 1]
    assert [r["summary"] for r in receipts] == [
        "Julian Garza joined the Channel Bay Otters practice squad.",
        "Channel Bay Otters released Julian Garza from its practice squad."
    ]
    weeks = market["lastTrainingSeason"]["healthyWeeksByClub"]
    assert not weeks.get(str(club), {}).get(str(player), 0)
    assert str(player) not in state["teamStatistics"].get(str(club), {})
    history = next(h for h in state["playerHistory"][str(player)] if h["year"] == year)
    assert history["club"] == 10 and history["line"]["snaps"] == 93
    result = {"careerYear": year, "player": player, "formerPracticeClub": club,
              "formerClubTrainingWeeks": 0, "formerClubActiveSnaps": 0, "otherClubActiveSnaps": 93,
              "receipts": [r["summary"] for r in receipts]}
    for label, binary in [("previous", before), ("candidate", after)]:
        folder = directory / label
        folder.mkdir()
        shutil.copyfile(source, folder / source.name)
        with engine(binary, folder) as send:
            for opening in range(2):
                send("load", key=source.stem)
                card = next(r["card"] for r in send("view", screen="Club/10")["rows"] if r["key"] == str(player))
                if label == "previous":
                    assert card["gradeLabel"] == "Scout range" and card["grade"] == "74–82"
                else:
                    assert card["gradeLabel"] == "Known OVR" and card["grade"] == "77"
                result[label] = card["grade"]
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("previous_engine", type=Path)
    parser.add_argument("candidate_engine", type=Path)
    parser.add_argument("directory", type=Path)
    inputs = parser.add_mutually_exclusive_group(required=True)
    inputs.add_argument("--older-engine", type=Path, help="Integrated active-only release, before signed practice was tracked")
    inputs.add_argument("--old-save", type=Path)
    args = parser.parse_args()
    args.directory.mkdir()
    original = args.old_save or create(args.older_engine, args.directory / "old-career")
    print(json.dumps(inspect(original, args.previous_engine, args.candidate_engine, args.directory), indent=2))
