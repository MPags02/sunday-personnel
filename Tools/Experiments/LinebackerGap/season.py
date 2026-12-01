"""Play a real signed Atlantic Reach season and reopen the two linebackers' snap and TFL ledgers."""

import argparse
from collections import Counter, defaultdict
import hashlib
import json
from pathlib import Path
import runpy
import shutil
import sys
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Tools"))
from audit_simulation import read_career

engine = runpy.run_path(str(ROOT / "Windows/test-spring-bid-order.py"))["engine"]


def play(binary, opening, folder, joseph):
    folder.mkdir(parents=True)
    if opening:
        original = read_career(opening, include_history=False)
        save = folder / (original["id"] + ".career")
        shutil.copyfile(opening, save)
    else:
        with ZipFile(Path(__file__).with_name("atlantic-reach-week-one.zip")) as saved:
            (member,) = saved.namelist()
            assert Path(member).name == member and Path(member).suffix == ".career"
            save = folder / member
            save.write_bytes(saved.read(member))
    original = read_career(save, include_history=False)
    assert (original["userClub"], original["year"], original["week"]) == (4, 2026, 1)
    opening_hash = hashlib.sha256(save.read_bytes()).hexdigest()
    with engine(binary.resolve(), folder.resolve()) as send:
        send("load", key=save.stem)
        if joseph:
            send("raise", screen="Roster", key="437")
        roster = send("view", screen="Roster")
        ranks = {
            r["cells"][0]: r["cells"][1]
            for r in roster["rows"]
            if r["key"] in ("436", "437")
        }
        assert ranks["Brett Joseph"] == ("LB1" if joseph else "LB2")
        games, examples, known = {}, {}, defaultdict(Counter)
        for _ in range(18):
            send("week")
            state = read_career(save, include_history=False)
            book = state.get("latestGame")
            if not book:
                continue
            date = book["playedFixture"]["scheduled"]
            week = date["week"]
            if week in games:
                continue
            names = {p["id"]: p["name"] for c in state["clubs"] for p in c["players"]}

            def name(id):
                return names.get(id, str(id))

            games[week] = [book["homePoints"], book["awayPoints"]]
            losses = Counter()
            for p in book["events"]:
                tackle = p.get("tackle") or {}
                if p["kind"] in ("run", "scramble") and p["yards"] < 0 and tackle:
                    losses[tackle["playerID"]] += 1
                if p["offenseID"] == 4 or p["kind"] not in ("run", "fumble"):
                    continue
                read = p.get("runRead") or {}
                h = read.get("firstContact") or {}
                if h and h["defenderID"] in (436, 437):
                    known[name(h["defenderID"])][
                        "broken first tackles" if h["escaped"] else "held first tackles"
                    ] += 1
                climb = read.get("climbingBlock")
                if not climb:
                    continue
                lb, blocker = climb["linebackerID"], climb["blockerID"]
                assert lb in p["defensiveUnit"] and blocker in p["offensiveUnit"]
                status = "sealed" if climb["blockerSealed"] else "beat climb"
                known[name(lb)][status] += 1
                if not climb["blockerSealed"]:
                    assert h["defenderID"] == lb
                    if h["escaped"]:
                        status = "broke tackle"
                    elif tackle.get("playerID") == lb and p["yards"] < 0:
                        status = "credited backfield stop"
                    elif p["kind"] == "fumble":
                        status = "contact before fumble"
                    elif p.get("ranOutOfBounds"):
                        status = "contact before exit"
                    elif p.get("points", 0):
                        status = "contact before score"
                    elif p["yards"] >= 0:
                        status = "runner recovered"
                    else:
                        status = "uncredited negative run"
                    known[name(lb)][status] += 1
                if status not in examples:
                    send("load", key=save.stem)
                    page = send("view", screen=f"Box/4/player/{lb}")
                    row = next(r for r in page["rows"] if r["key"] == str(p["id"]))
                    chart = next(f for f in row["snapChart"] if "Climbing block" in f)
                    assert name(lb) in chart and name(blocker) in chart
                    examples[status] = {
                        "week": week,
                        "play": p["id"],
                        "runner": name(p["carrierID"]),
                        "gain": p["yards"],
                        "contact_yards": h.get("yardsFromLine"),
                        "primary": name(tackle["playerID"]) if tackle else None,
                        "film": chart,
                    }
            for id, line in book["players"].items():
                assert (line.get("lossTackles") or {}).get("rushes", 0) == losses[
                    int(id)
                ]
            for id in (436, 437):
                known[name(id)]["rushing TFL"] += losses[id]
        assert len(games) == 17
        send("seasonEnd")
        send("load", key=save.stem)
        restored = read_career(save, include_history=False)
        totals = restored["teamStatistics"]["4"]
        for id, player in [(436, "Diego Carroll"), (437, "Brett Joseph")]:
            line = totals[str(id)]
            assert (line.get("lossTackles") or {}).get("rushes", 0) == known[player][
                "rushing TFL"
            ]
            known[player]["scrimmage snaps"] = line["snaps"] - (
                line.get("specialSnaps") or 0
            )
        report = {
            "opening_sha256": opening_hash,
            "ranks": ranks,
            "club": 4,
            "results": games,
            "players": dict(known),
            "reopened_film": examples,
        }
        print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("binary", type=Path)
    cli.add_argument("fresh", type=Path)
    cli.add_argument(
        "--opening",
        type=Path,
        help="Saved 2026 Week 1 with Joseph and Carroll at Atlantic Reach.",
    )
    cli.add_argument("--raise-joseph", action="store_true")
    options = cli.parse_args()
    play(options.binary, options.opening, options.fresh, options.raise_joseph)
