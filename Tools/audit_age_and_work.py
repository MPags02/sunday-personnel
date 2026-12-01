"""Follow annual age and playing-time effects in a normal Windows career.

Run with ENGINE.exe and an empty output directory. JSONL includes internal ratings
for research. The normal saved player file exposes the club's observed findings.
"""
import argparse
from collections import defaultdict
import json
from pathlib import Path
import shutil
from statistics import median

from replay_tight_end_careers import choose, pickable, read_career, session


def players(game):
    known = {p["id"]: (c["id"], p) for c in game["clubs"] for p in c["players"]}
    known.update({p["id"]: (None, p) for p in game["market"].get("freeAgents", [])})
    return known


def review_rows(before, after, reviews):
    older, newer = players(before), players(after)
    histories = after.get("playerHistory", {})
    attendance = before["market"].get("trainingThisSeason") or {}
    healthy = attendance.get("healthyWeeksByClub")
    retired = {p["athlete"]["id"] for p in after.get("retirees", [])}
    for key, (club, old) in older.items():
        if old["position"] not in {"QB", "RB", "WR", "TE", "OT", "EDGE", "CB", "K"}:
            continue
        new_club, new = newer.get(key, (None, {}))
        line = before["statistics"].get(str(key), {})
        history = next((s for s in histories.get(str(key), []) if s["year"] == before["year"]), {})
        review = reviews.get(str(key), {})
        weeks = sum(by_player.get(str(key), 0) for by_player in healthy.values()) if healthy is not None else None
        health = [case for case in before.get("injuriesByPlayer", {}).get(str(key), [])
                  if case["year"] == before["year"] and not case.get("preseason")]
        yield {"year": before["year"], "id": key, "name": old["name"], "position": old["position"],
               "age": old["age"], "club": club, "nextClub": new_club, "healthWeeks": old.get("weeksOut", 0),
               "trainingWeeks": attendance.get("observedWeeks"), "healthyWeeks": weeks,
               "unsignedWeeks": attendance.get("unsignedWeeks", {}).get(str(key), 0),
               "injuries": [{"week": row["week"], "expectedWeeks": row["expectedWeeks"]} for row in health],
               "retired": key in retired, "snaps": line.get("snaps", 0), "special": line.get("specialSnaps"),
               "rushes": line.get("rushes", 0), "targets": line.get("targets", 0),
               "attempts": line.get("attempts", 0), "before": old["skills"], "after": new.get("skills"),
               "staff": history.get("development"), "visible": review.get("development")}


def summarize(output):
    groups = defaultdict(list)
    with (output / "cohort.jsonl").open(encoding="utf-8") as stream:
        for row in map(json.loads, stream):
            if row["club"] is None or row["after"] is None:
                continue
            age = row["age"]
            age_band = "Under 25" if age < 25 else "25–29" if age < 30 else "30 or older"
            specialist = row["position"] == "K"
            special = row["special"] or 0
            snaps = special if specialist else row["snaps"] - special
            low, high = (20, 80) if specialist else (100, 500)
            workload = f"Under {low}" if snaps < low else f"{high}+" if snaps >= high else f"{low}–{high - 1}"
            groups[row["position"], age_band, workload].append(row)
    summary = []
    for (position, age, workload), years in sorted(groups.items()):
        deltas = {skill: round(median(r["after"][skill] - r["before"][skill] for r in years), 3)
                  for skill in years[0]["before"]}
        summary.append({"position": position, "starting_age": age, "position_snaps": workload,
                        "returning_player_seasons": len(years), "median_skill_change": deltas})
    (output / "age-and-work.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")


def run(engine, out, seed, seasons):
    folder = out / "active"
    folder.mkdir()
    with session(engine, folder) as send, (out / "cohort.jsonl").open("w", encoding="utf-8") as log:
        jobs = send("new", seed=seed)
        save = folder / (jobs["careerID"] + ".career")
        send("job", key=jobs["rows"][0]["key"])
        for n in range(seasons):
            send("seasonEnd")
            before = read_career(save, include_history=False)
            season = before["year"]
            shutil.copyfile(save, out / f"{season}-end.career")
            office = send("retention")
            if not office.get("phase"):
                send("job", key=office["rows"][0]["key"])
            roster = send("view", screen="Roster")
            reviews = {r["key"]: r["reports"] for r in roster["rows"] if r.get("reports")}
            after = read_career(save)
            shutil.copyfile(save, out / f"{season}-review.career")
            for item in review_rows(before, after, reviews):
                log.write(json.dumps(item, ensure_ascii=False) + "\n")
            log.flush()
            if n + 1 < seasons:
                send("freeAgency")
                for _ in range(6):
                    send("resolve")
                board = send("draft")
                while board.get("phase") == "Draft":
                    pick = choose(pickable(board), ("OT", "EDGE", "WR", "CB"))
                    board = send("pick", screen="Scouting", key=pick["key"])
                send("finishPreseason")
                send("camp")
                send("next")
    summarize(out)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--seed", type=int, default=95173)
    parser.add_argument("--seasons", type=int, default=4, choices=range(1, 8))
    args = parser.parse_args()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        parser.error("Use an empty output folder.")
    run(args.engine.resolve(strict=True), out, args.seed, args.seasons)
