"""Leave each 2027 selection on his depth chart, then follow his next regular season."""
import argparse
from pathlib import Path
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import advance_market, choose, pickable, read_career, save_json, session
from windows import SUBJECTS


def club_for(state, subject):
    return next((c for c in state["clubs"] if any(s["id"] == int(subject) for s in c["players"])), None)


def reopened_card(engine, folder, save, subject):
    final = read_career(save, include_history=False)
    year_club = club_for(final, subject)
    if year_club is None:
        return None
    room = "Roster" if year_club["id"] == final["userClub"] else f"Club/{year_club['id']}"
    with session(engine, folder, final["id"]) as send:
        page = send("view", screen=room)
        return next(r for r in page["rows"] if r["key"] == subject)


def follow(engine, source, folder, subject):
    original, = source.glob("*.career")
    career = original.stem
    folder.mkdir()
    save = folder / original.name
    shutil.copyfile(original, save)
    with session(engine, folder, career) as send:
        advance_market(send)
        picks = send("draft")
        while picks.get("phase") == "Draft":
            choice = choose(pickable(picks), ("CB", "WR", "LB"))
            picks = send("pick", screen="Scouting", key=choice["key"])
        send("finishPreseason")
        send("camp")
        send("next")
        opening = read_career(save, include_history=False)
        club = club_for(opening, subject)
        tackles = [s for s in club["players"] if s["position"] == "OT"] if club else []
        slot = next((i + 1 for i, tackle in enumerate(tackles) if tackle["id"] == int(subject)), None)
        send("seasonEnd")
    row = reopened_card(engine, folder, save, subject)
    final = read_career(save, include_history=False)
    final_club = club_for(final, subject)
    line = final["statistics"].get(subject, {})
    film = line.get("film", {})
    chart = film.get("sackProtection", {})
    stats = row["reports"].get("seasonStats", []) if row else []
    if stats and chart:
        assert f"{chart['sacksAllowed']} sack" in stats[0]
        assert f"{chart['sets']} charted" in stats[0]
    result = {"year": final["year"], "startClub": club["name"] if club else None, "openingSlot": slot,
              "finishClub": final_club["name"] if final_club else None, "regularSeason": chart,
              "pressures": film.get("pressuresAllowed"), "linePassSnaps": line.get("linePassSnaps"),
              "actualCard": stats, "careerNotes": row.get("careerNotes", []) if row else None}
    save_json(folder / "second-year.json", result)
    print(source.name, result["year"], result["openingSlot"], chart, result["pressures"], flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("rookies", type=Path, help="Four completed first-season folders from windows.py")
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    out = args.output.resolve()
    out.mkdir()
    for club in (2, 31):
        for subject in SUBJECTS:
            tag = f"{club}-{subject}"
            follow(args.engine.resolve(), args.rookies / tag, out / tag, subject)


if __name__ == "__main__":
    main()
