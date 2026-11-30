"""Compare ordinary retirement by age across the same saved, completed seasons in two Windows builds."""
from argparse import ArgumentParser
from collections import Counter
import json
from pathlib import Path
import shutil
from tempfile import TemporaryDirectory

from audit_simulation import read_career
from replay_scouting_choices import session


def band(age):
    if age < 28:
        return "under 28"
    if age < 32:
        return "28–31"
    if age < 36:
        return "32–35"
    return "36+"


def personnel(state):
    people = {p["id"]: p for team in state["clubs"] for p in team["players"]}
    reserves = state["market"].get("reserves", {})
    for kind in ("practice", "injured"):
        people.update((p["id"], p) for group in reserves.get(kind, {}).values() for p in group)
    people.update((row["athlete"]["id"], row["athlete"]) for row in reserves.get("waivers", []))
    people.update((p["id"], p) for p in state["market"]["freeAgents"])
    return people


def compare(checkpoint, engines):
    before = read_career(checkpoint, include_history=False)
    if before["market"]["phase"] != "Season review":
        raise ValueError(f"{checkpoint} is not a season-review file")
    cid = before["id"]
    year = before["year"]
    people = personnel(before)
    row = {"career": cid, "year": year, "entering_spring": dict(Counter(band(p["age"] + 1) for p in people.values()))}
    for tag, engine in engines.items():
        with TemporaryDirectory() as directory:
            folder = Path(directory)
            file = folder / (cid + ".career")
            shutil.copyfile(checkpoint, file)
            with session(engine, folder, cid) as send:
                send("retention")
            after = read_career(file, include_history=False)
        current = [r["athlete"] for r in after.get("retirees", []) if r["year"] == year]
        departed = people.keys() - personnel(after).keys()
        row[tag] = {"directory": dict(Counter(band(p["age"]) for p in current)),
                    "left_player_pool": dict(Counter(band(people[i]["age"] + 1) for i in departed))}
    return row


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("original", type=Path)
    parser.add_argument("candidate", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("reviews", type=Path, nargs="+")
    args = parser.parse_args()
    if args.output.exists() or not all(p.is_file() for p in [args.original, args.candidate, *args.reviews]):
        parser.error("Provide built engines, a new report path and existing review files")
    engines = {"original": args.original.resolve(), "candidate": args.candidate.resolve()}
    rows = []
    for path in args.reviews:
        row = compare(path, engines)
        rows.append(row)
        print(row, flush=True)
    args.output.write_text(json.dumps(rows, ensure_ascii=False, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
