"""Interview with each available club on a separate copy of the same played league."""
import argparse
import json
from pathlib import Path
import shutil
from first_week import engine, inspect_week_one, read_career


def inspect(executable, source, destination):
    original, = source.glob("*.career")
    before = read_career(original)
    assert before["year"] == 2026 and before["week"] == 1 and before.get("userClub") is None
    assert not before["staffOffice"]["jobs"] and len(before["history"]) == 1
    assert len(before["openings"]) == len(set(before["openings"]))
    standings = {row["id"]: row for row in before["history"][0]["standings"]}
    appointments = []
    for club in before["openings"]:
        directory = destination / str(club)
        directory.mkdir(parents=True, exist_ok=False)
        save = directory / original.name
        shutil.copyfile(original, save)
        with engine(executable, directory) as send:
            openings = send("load", key=save.stem)
            job = next(row for row in openings["rows"] if row["key"] == str(club))
            interview = send("view", screen="Interview/" + str(club))
            offer = next(row for row in interview["rows"] if row["key"] == "offer")
            send("job", key=str(club))
            send("load", key=save.stem)
            state = read_career(save)
            assert len(state["staffOffice"]["jobs"]) == 1 and state["staffOffice"]["jobs"][0].startswith("2026")
            day = inspect_week_one(send, state)
            assert day["savedCompletedYears"] == [2025] and day["roster"]["withSeasonStats"] > 0
            assert int(job["cells"][1].split()[0]) == standings[club]["wins"]
            free_agents = send("view", screen="Free agents")["rows"]
            known = [r for r in free_agents if r["cells"][2].isdigit()]
            membership = state["market"]["lastRosterSeason"]
            assert membership["year"] == 2025 and membership["complete"]
            former = set(membership["playersByClub"][str(club)])
            former.update(membership.get("practiceByClub", {}).get(str(club), []))
            expected = former.intersection(int(r["key"]) for r in free_agents)
            assert {int(r["key"]) for r in known} == expected
            send("week")
            send("load", key=save.stem)
            later = read_career(save)
            assert later["week"] == 2 and later["history"] == before["history"]
            assert later["staffOffice"]["jobs"] == state["staffOffice"]["jobs"]
            record = {field: standings[club][field] for field in ("wins", "losses", "ties")}
            appointments.append(dict(club=day["club"], record=record, job=job["cells"],
                                     previousRecordOnOffer=offer["detail"].splitlines()[:3],
                                     firstSeasonOnNewGMFile=state["staffOffice"]["jobs"], roster=day["roster"],
                                     freeAgents=day["market"], ownFormerPlayersWithExactGrade=len(known),
                                     sampleFormerPlayer=known[0]["cells"] if known else None,
                                     sampleQB=day["examples"][0], sampleOT=day["examples"][1],
                                     weekAfterReopen=later["week"]))
    return dict(previousSeason=before["history"][0]["year"], seed=source.name,
                hiringSaveBytes=original.stat().st_size, openings=appointments)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("engine", "source", "destination"):
        parser.add_argument(name, type=Path)
    args = parser.parse_args()
    report = inspect(args.engine.resolve(), args.source.resolve(), args.destination.resolve())
    (args.destination / "inherited-jobs.json").write_text(
        json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    for job in report["openings"]:
        print(job["club"], job["roster"]["withSeasonStats"], job["freeAgents"]["withSeasonStats"],
              job["ownFormerPlayersWithExactGrade"], job["weekAfterReopen"])
