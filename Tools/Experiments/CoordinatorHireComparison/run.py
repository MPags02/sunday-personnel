"""Replay both coordinator hires from one Week 1 checkpoint. Pass a packaged PersonnelEngine.exe."""
import argparse
from collections import Counter
from contextlib import contextmanager
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from audit_simulation import read_career


@contextmanager
def career(engine, folder):
    with subprocess.Popen(
        [str(engine)], env={**os.environ, "SUNDAY_PERSONNEL_SAVES": str(folder)},
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, encoding="utf-8",
        creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
    ) as process:
        def command(action, **fields):
            process.stdin.write(json.dumps({"action": action, **fields}) + "\n")
            process.stdin.flush()
            reply = json.loads(process.stdout.readline())
            if reply.get("error"):
                raise ValueError(reply["error"])
            return reply

        try:
            yield command
        finally:
            process.stdin.close()


def season(engine, folder, coach, replace_on_bye=None):
    save = next(folder.glob("*.career"))
    totals = Counter()
    calls = Counter()
    extra_rushers = Counter()
    tenures = {}
    weeks = []
    install = {}
    with career(engine, folder) as command:
        command("load", key=save.stem)
        staff = command("view", screen="Staff")["rows"]
        hire = next(row for row in staff if row["cells"][:3] == [coach, "Defensive coordinator", "Available"])
        quotes = {coach: hire["detail"]}
        command("hire", screen="Staff", key=hire["key"], option="Defensive coordinator")
        free_agents = command("view", screen="Free agents")["rows"]
        corners = {row["cells"][0]: {"grade": row["cells"][2], "role": row["cells"][3], "estimate": row["cells"][4]}
                   for row in free_agents if row["cells"][1] == "CB"}
        opening = read_career(save, include_history=False)
        club = opening["userClub"]
        state = opening
        names = {p["id"]: p["name"] for team in opening["clubs"] for p in team["players"]}
        for week in range(1, 19):
            if replace_on_bye and week == 8:
                coach = replace_on_bye
                staff = command("view", screen="Staff")["rows"]
                hire = next(row for row in staff if row["cells"][:3] == [coach, "Defensive coordinator", "Available"])
                quotes[coach] = hire["detail"]
                command("hire", screen="Staff", key=hire["key"], option="Defensive coordinator")
                state = read_career(save, include_history=False)
            familiarity = state["clubs"][club]["plan"].get("defensiveFamiliarity", 1)
            install[week] = round(familiarity * 100)
            command("week")
            state = read_career(save, include_history=False)
            fixture = next((f for f in state["schedule"] if f["week"] == week and club in (f["home"], f["away"])), None)
            if fixture is None:
                continue
            book = state["latestGame"]
            assert book["playedFixture"]["scheduled"]["fixture"] == fixture["id"]
            counts = Counter()
            for play in book["events"]:
                if play["offenseID"] == club or not play.get("personnel") or play.get("spike"):
                    continue
                if play["kind"] not in {"run", "scramble", "sack", "completion", "incompletion", "interception", "fumble"}:
                    continue
                counts["defensive_snaps"] += 1
                counts["nickel"] += int(play["personnel"]["nickel"])
                passing = play.get("pass")
                if passing is None:
                    continue
                blitz = passing.get("blitz")
                rush = "extra rush" if blitz else "no extra rush"
                calls[(play["coverage"], rush)] += 1
                if blitz:
                    extra_rushers[names[blitz["rusherID"]]] += 1
                counts["dropbacks"] += 1
                counts["extra_rushes"] += int(blitz is not None)
                counts["pressures"] += int(passing["pressured"])
                counts["sacks"] += int(play["kind"] == "sack")
            totals.update(counts)
            tenures.setdefault(coach, Counter()).update(counts)
            weeks.append({"week": week, "coach": coach, **counts})
        end = command("view", screen="Staff")["rows"]
    with career(engine, folder) as command:
        command("load", key=save.stem)
        assert end == command("view", screen="Staff")["rows"]
    return {"coach": coach, "hiring_quotes": quotes, "opening_corner_market": corners,
            "weekly_familiarity": install, "defensive_totals": totals,
            "by_coordinator": tenures,
            "coverage_with_rush": {" / ".join(k): v for k, v in calls.items()},
            "named_extra_rushers": extra_rushers, "weeks": weeks}


if __name__ == "__main__":
    arguments = argparse.ArgumentParser(description=__doc__)
    arguments.add_argument("engine", type=Path)
    mode = arguments.add_mutually_exclusive_group()
    mode.add_argument("--teaching", action="store_true", help="Compare two teachers installing the same new scheme")
    mode.add_argument("--midseason", action="store_true", help="Replace the original coordinator on North Sound's Week 8 bye")
    args = arguments.parse_args()
    engine = args.engine.resolve()
    seed, coaches = (76122, ("Damon Mercer", "Kwame Burns")) if args.teaching else (76121, ("Axel Curtis", "Isaiah Akins"))
    with TemporaryDirectory() as scratch:
        root = Path(scratch)
        before = root / "before"
        before.mkdir()
        with career(engine, before) as command:
            jobs = command("new", seed=seed)
            job = next(row for row in jobs["rows"] if row["cells"][0] == "North Sound Orcas")
            command("job", key=job["key"])
        results = []
        for coach in (coaches[:1] if args.midseason else coaches):
            saves = root / coach
            shutil.copytree(before, saves)
            results.append(season(engine, saves, coach, coaches[1] if args.midseason else None))
        print(json.dumps(results, indent=2))
