"""Compare a departing player's current market with his old employer's earlier opinion."""

import argparse
import json
from pathlib import Path
import shutil
from tempfile import TemporaryDirectory
from season import engine, read_career

p = argparse.ArgumentParser(description=__doc__)
p.add_argument("engine", type=Path)
p.add_argument("directory", type=Path)
args = p.parse_args()
report = []
for original in sorted(args.directory.glob("career-*.json")):
    if not original.stat().st_size:
        continue
    observed = json.loads(original.read_text(encoding="utf-8-sig"))
    if observed["firstObserver"] != observed["secondObserver"]:
        continue
    folder = original.with_suffix("")
    first = read_career(next((folder / "first-spring").glob("*.career")), include_history=False)
    actual = next((folder / "second-spring").glob("*.career"))
    second = read_career(actual, include_history=False)
    club = first["userClub"]
    earlier = set(first["market"]["lastRosterSeason"]["playersByClub"][str(club)])
    latest = second["market"]["lastRosterSeason"]
    later = set(latest["playersByClub"][str(club)]) | set(latest.get("practiceByClub", {}).get(str(club), []))
    former = []
    with TemporaryDirectory() as temp:
        copy = Path(temp) / actual.name
        shutil.copyfile(actual, copy)
        with engine(args.engine, Path(temp)) as send:
            send("load", key=copy.stem)
            page = send("view", screen="Free agents")
            for row in page["rows"]:
                pid = int(row["key"])
                if pid not in earlier or pid in later:
                    continue
                other_clubs = [int(c) for c, ids in latest["playersByClub"].items() if pid in ids]
                assert not row["card"]["grade"].isdigit()
                former.append(
                    dict(
                        name=row["card"]["name"],
                        id=pid,
                        range=row["card"]["grade"],
                        subsequentClubs=other_clubs,
                    )
                )
    all_returning = observed["first"] + observed["second"]
    movers = sorted(all_returning, key=lambda r: r["live"] - r["review"])
    report.append(
        dict(
            seed=observed["seed"],
            observer=club,
            freeAgentListings=observed["firstFreeAgents"] + observed["secondFreeAgents"],
            returningListings=len(all_returning),
            improved=sum(r["live"] > r["review"] for r in all_returning),
            declined=sum(r["live"] < r["review"] for r in all_returning),
            unchanged=sum(r["live"] == r["review"] for r in all_returning),
            largestDecline=movers[0],
            bid=observed["bid"],
            oldClubNoLongerCurrent=former,
            olderReopenedCardsWithDifferentCurrentAbility=[
                r for r in observed["olderResults"] if r["savedGrade"] != r["live"]
            ],
        )
    )
print(json.dumps(report, indent=2, ensure_ascii=True))
