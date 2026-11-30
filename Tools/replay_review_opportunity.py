"""Create normal High Desert reviews with a young guard starting, a veteran starting, or a late cut."""
from argparse import ArgumentParser
from pathlib import Path
import json
import shutil

from audit_simulation import read_career
from replay_scouting_choices import board_row, session
from replay_spring_ir_depth import archived_lines


GUARD = "1524"  # Theo Owusu
RUSHER = "1529"  # Hassan Mason


def play(engine, output):
    saves = output / "saves"
    saves.mkdir()
    with session(engine, saves) as send:
        jobs = send("new", seed=90652)
        cid = jobs["careerID"]
        send("job", key=jobs["rows"][0]["key"])
    file = saves / (cid + ".career")
    opening = output / "opening.career"
    shutil.copyfile(file, opening)
    for promote in (False, True):
        shutil.copyfile(opening, file)
        with session(engine, saves, cid) as send:
            if promote:
                page = send("view", screen="Roster")
                while board_row(page, GUARD)["cells"][1] != "OG1":
                    page = send("raise", key=GUARD, screen="Roster")
                send("seasonEnd")
            else:
                for _ in range(21):
                    send("week")
                shutil.copyfile(file, output / "championship-week.career")
                send("week")
        shutil.copyfile(file, output / ("starter.career" if promote else "reserve.career"))
    shutil.copyfile(output / "championship-week.career", file)
    with session(engine, saves, cid) as send:
        player = board_row(send("view", screen="Roster"), RUSHER)
        if player["cells"][0] != "Hassan Mason" or not any(a["code"] == "release" for a in player["actions"]):
            raise ValueError("The named regular-season release is unavailable")
        send("release", key=RUSHER)
        send("week")
    shutil.copyfile(file, output / "released.career")


def evaluate(engine, checkpoints, output):
    output.mkdir()
    report = {}
    review_results = {}
    for case in ("reserve", "starter", "released"):
        review = checkpoints / (case + ".career")
        before = read_career(review)
        cid = before["id"]
        saves = output / case
        saves.mkdir()
        save = saves / (cid + ".career")
        shutil.copyfile(review, save)
        with session(engine, saves, cid) as send:
            send("retention")
            rusher_screen = "Free agents" if case == "released" else "Roster"
            rusher_file = next((r.get("careerNotes", []) for r in send("view", screen=rusher_screen)["rows"]
                                if r["key"] == RUSHER), [])
        after = read_career(save)
        players = {str(p["id"]): p for t in after["clubs"] for p in t["players"]}
        free = {str(p["id"]): p for p in after["market"]["freeAgents"]}
        players.update(free)
        if case in ("reserve", "released"):
            retired = {str(r["athlete"]["id"]): r["athlete"] for r in after.get("retirees", [])}
            review_results[case] = (players | retired, set(retired), archived_lines(after["playerHistory"]))
        season = after["playerHistory"][GUARD][-1]
        old = next(p for t in before["clubs"] for p in t["players"] if str(p["id"]) == GUARD)
        rusher_club = next((t["name"] for t in after["clubs"] if any(str(p["id"]) == RUSHER for p in t["players"])), None)
        report[case] = {
            "name": old["name"], "regular_snaps": season["line"]["snaps"],
            "pass_sets": season["line"].get("film", {}).get("passBlocks", 0),
            "sacks_allowed": season["line"].get("film", {}).get("sackProtection", {}).get("sacksAllowed"),
            "week_23_health": old["weeksOut"], "original_skills": old["skills"], "spring_skills": players[GUARD]["skills"],
            "filed_development": season.get("development"), "rusher_club": rusher_club,
            "rusher_unsigned": RUSHER in free, "rusher_history_on_player_card": rusher_file,
            "retired": sorted(r["athlete"]["id"] for r in after.get("retirees", []))
        }
    for case, entry in report.items():
        print(case, entry["name"], entry["regular_snaps"], entry["pass_sets"], entry["spring_skills"],
              entry["rusher_club"], "unsigned", entry["rusher_unsigned"], flush=True)
    (original, original_retired, old_files) = review_results["reserve"]
    (changed, changed_retired, new_files) = review_results["released"]
    report["release_comparison"] = {
        "individuals_compared": len(original.keys() & changed.keys()),
        "changed_individuals": sorted(int(i) for i in original.keys() | changed.keys() if original.get(i) != changed.get(i)),
        "changed_retirements": sorted(int(i) for i in original_retired ^ changed_retired),
        "changed_personal_histories": sorted(int(i) for i in old_files.keys() | new_files.keys() if old_files.get(i) != new_files.get(i))
    }
    (output / "report.json").write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("output", type=Path, help="New folder for normal saves and reports")
    parser.add_argument("--reviews", type=Path, help="Reuse a previous run's checkpoints against another build")
    args = parser.parse_args()
    if not args.engine.is_file() or args.output.exists() or (args.reviews and not args.reviews.is_dir()):
        parser.error("Provide the built game, a new output folder and optional existing reviews")
    output = args.output.resolve()
    output.mkdir()
    engine = args.engine.resolve()
    if not args.reviews:
        play(engine, output)
    evaluate(engine, args.reviews.resolve() if args.reviews else output, output / "retention")


if __name__ == "__main__":
    main()
