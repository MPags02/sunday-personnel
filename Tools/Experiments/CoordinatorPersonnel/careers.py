"""Compare six real coordinator hires across two packaged game engines from identical Week 1 careers."""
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
            result = json.loads(process.stdout.readline())
            if result.get("error"):
                raise RuntimeError(result["error"])
            return result
        try:
            yield command
        finally:
            process.stdin.close()


def play(engine, folder, name):
    save = next(folder.glob("*.career"))
    totals = Counter()
    games = []
    progress = []
    with career(engine, folder) as command:
        command("load", key=save.stem)
        staff = command("view", screen="Staff")["rows"]
        coach = next(row for row in staff if row["cells"][:3] == [name, "Defensive coordinator", "Available"])
        command("hire", screen="Staff", key=coach["key"], option="Defensive coordinator")
        corners = {r["cells"][0]: r["cells"][2:5] for r in command("view", screen="Free agents")["rows"] if r["cells"][1] == "CB"}
        state = read_career(save, include_history=False)
        club = state["userClub"]
        team = state["clubs"][club]
        corner = [p for p in team["players"] if p["position"] == "CB"][2]
        for week in range(1, 19):
            plan = state["clubs"][club]["plan"]
            progress.append(round(100 * plan.get("defensiveFamiliarity", 1)))
            command("week")
            state = read_career(save, include_history=False)
            fixture = next((r for r in state["schedule"] if r["week"] == week and club in (r["away"], r["home"])), None)
            if fixture is None:
                continue
            book = state["latestGame"]
            assert book["playedFixture"]["scheduled"]["fixture"] == fixture["id"]
            counts = Counter()
            for event in book["events"]:
                if event["offenseID"] == club or event.get("spike") or not event.get("personnel"):
                    continue
                if event["kind"] not in {"run", "scramble", "sack", "fumble", "completion", "incompletion", "interception"}:
                    continue
                counts["defense"] += 1
                nickel = event["personnel"]["nickel"]
                counts["nickel"] += int(nickel)
                if corner["id"] in event["defensiveUnit"]:
                    counts["corner"] += 1
                    counts["cornerInNickel"] += int(nickel)
                counts["sacks"] += int(event["kind"] == "sack")
                if event.get("pass"):
                    counts["dropbacks"] += 1
                    counts["extraRushes"] += int(bool(event["pass"].get("blitz")))
            home = fixture["home"] == club
            scored = fixture["homeScore" if home else "awayScore"]
            allowed = fixture["awayScore" if home else "homeScore"]
            counts.update(scored=scored, allowed=allowed, wins=int(scored > allowed), ties=int(scored == allowed))
            totals.update(counts)
            games.append({"week": week, **counts})
        final = command("view", screen="Staff")["rows"]
    with career(engine, folder) as command:
        command("load", key=save.stem)
        assert final == command("view", screen="Staff")["rows"]
    return {"quote": coach["detail"], "weeklyFamiliarity": progress, "baseNickel": plan["nickelRate"],
            "cornerMarket": corners, "thirdCorner": corner["name"], "cornerInjuries": state.get("injuriesByPlayer", {}).get(str(corner["id"]), []),
            "totals": totals, "games": games}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("public_engine", type=Path)
    parser.add_argument("candidate_engine", type=Path)
    parser.add_argument("--checkpoints", type=Path, help="Optional directory of existing pre-hire saves under SEED/*.career")
    args = parser.parse_args()
    engines = {"public": args.public_engine.resolve(), "candidate": args.candidate_engine.resolve()}
    cases = [(76_122, "North Sound Orcas", ("Damon Mercer", "Kwame Burns")),
             (76_121, "North Sound Orcas", ("Axel Curtis", "Isaiah Akins")),
             (76_214, "Golden Gate Seals", ("Rory Okoro", "Morgan Ramírez"))]
    results = {}
    with TemporaryDirectory() as temporary:
        root = Path(temporary)
        for seed, team, coaches in cases:
            base = root / str(seed)
            if args.checkpoints:
                shutil.copytree(args.checkpoints / str(seed), base)
            else:
                base.mkdir()
                with career(engines["public"], base) as command:
                    openings = command("new", seed=seed)["rows"]
                    command("job", key=next(row["key"] for row in openings if row["cells"][0] == team))
            for mode, engine in engines.items():
                for coach in coaches:
                    copy = root / f"{mode}-{seed}-{coach}"
                    shutil.copytree(base, copy)
                    results[f"{mode}/{seed}/{coach}"] = play(engine, copy, coach)
    print(json.dumps(results, indent=2, ensure_ascii=True))
