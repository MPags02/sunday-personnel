"""Play each offered opening-week job using the normal Windows engine and inspect its result links."""
import argparse
import json
from pathlib import Path
import shutil

from audit_simulation import read_career
from replay_tight_end_careers import session


def run(engine, out, seed, appointments, advance):
    first = out / str(seed) / "appointment"
    first.mkdir(parents=True)
    if appointments:
        original = next((appointments / str(seed) / "appointment").glob("*.career"))
        shutil.copyfile(original, first / original.name)
        with session(engine, first) as send:
            jobs = send("load", key=original.stem)
    else:
        with session(engine, first) as send:
            jobs = send("new", seed=seed)
    career = jobs["careerID"]
    filename = career + ".career"
    for index, job in enumerate(jobs["rows"]):
        if not any(action["code"] == "job" for action in job.get("actions", [])):
            continue
        folder = first.parent / str(index)
        folder.mkdir(exist_ok=True)
        shutil.copyfile(first / filename, folder / filename)
        with session(engine, folder, career) as send:
            send("job", key=job["key"])
            office = send("week")
            result = next(r for r in office["rows"] if r["key"] == "last-game")
            film = send("view", screen=result["actions"][0]["option"])
            scoring = send("view", screen=next(a["option"] for a in film["actions"] if a["title"] == "Scoring plays"))
        live = read_career(folder / filename, include_history=False)
        entry = live["filmArchive"][-1]
        game = live["latestGame"]
        events = game["events"]
        details = {"job": job["cells"], "result": result, "archive": film, "scoring": scoring,
                   "stored": [p["id"] for p in entry["plays"]], "user": live["userClub"],
                   "game": {k: game[k] for k in ("homeID", "awayID", "homePoints", "awayPoints")},
                   "late": [p for p in events if p["quarter"] > 4 or p["quarter"] == 4 and p["seconds"] <= 180]}
        (folder / "review.json").write_text(json.dumps(details, ensure_ascii=False, indent=2), encoding="utf-8")
        if advance:
            later = folder / "next-week"
            later.mkdir()
            shutil.copyfile(folder / filename, later / filename)
            with session(engine, later, career) as send:
                send("week")
            with session(engine, later, career) as send:
                archived = send("view", screen=film["screen"])
                assert archived["rows"] == film["rows"], "A filed snap changed on advancing and reopening."
        recent = [(p["id"], p["offenseID"], p["seconds"], p["down"], p["toGo"], p["kind"], p["points"])
                  for p in details["late"][-7:]]
        print(seed, index, result["cells"][1], "film", details["stored"], "ending", recent, flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("seeds", type=int, nargs="+")
    parser.add_argument("--appointments", type=Path, help="Replay saved, as-yet-unaccepted job offers from this output.")
    parser.add_argument("--advance", action="store_true", help="Advance a copy to Week 3, reopen, and compare the Week 1 archive.")
    args = parser.parse_args()
    for seed in args.seeds:
        run(args.engine.resolve(), args.output.resolve(), seed, args.appointments, args.advance)
