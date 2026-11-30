"""Check ordinary Windows week-by-week sacks, field position and the reopened game film."""
import argparse
import json
import runpy
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Tools"))
from audit_simulation import read_career

engine = runpy.run_path(str(ROOT / "Windows/test-spring-bid-order.py"))["engine"]


def inspect(directory, executable, player):
    save, = directory.glob("*.career")
    games = json.loads((directory / "books.json").read_text(encoding="utf8"))
    before = read_career(save, include_history=False)
    assert len(games) == 17 and before["week"] == 19
    counts = Counter()
    samples = []
    for game in games:
        book = game["game"]
        local = Counter()
        for snap in book["events"]:
            if snap["kind"] != "sack":
                continue
            local[str(snap["passerID"])] += 1
            counts["sacks"] += 1
            loss = -snap["yards"]
            counts["yards"] += loss
            counts["short"] += int(loss <= 2)
            counts["long"] += int(loss >= 10)
            spot = snap["pass"].get("sackSpot")
            if spot:
                counts["charted"] += 1
                crossed = spot["finishDepth"] >= snap["spot"]
                counts["outside_safeties"] += int(snap["points"] == 2 and not crossed)
                if snap["points"] == 2 or len(samples) < 2 and loss >= 10:
                    samples.append(dict(week=game["week"], down=snap["down"], field=snap["spot"], loss=loss,
                                scored=snap["points"], finish=round(spot["finishDepth"],2), play=snap["detail"]))
            counts["safety"] += int(snap["points"] == 2)
        assert local == Counter({pid:line["sacksTaken"] for pid,line in book["players"].items() if line["sacksTaken"]})
    with engine(executable, directory) as send:
        send("load", key=before["id"])
        film = send("view", screen="Film")
    after = read_career(save, include_history=False)
    for field in ["statistics", "latestGame", "week", "userClub", "year"]:
        assert before[field] == after[field], field
    rows = [r for r in film["rows"] if len(r["cells"]) >= 3 and r["cells"][2].startswith("Sack")]
    assert len(rows) == sum(1 for e in games[-1]["game"]["events"] if e["kind"] == "sack")
    if counts["charted"]:
        assert all(any("Sack spot" in x for x in r["snapChart"]) for r in rows)
    facts = [{k: r.get(k) for k in ["key", "cells", "snapChart"]} for r in rows[:1]]
    line = after["statistics"].get(str(player), {})
    return dict(year=after["year"], week=after["week"], savedPlayer=player,
                line={k:line.get(k) for k in ["attempts","completions","passYards","passTD","interceptions","sacksTaken"]},
                observations=counts, examples=samples, reopenedFilm=facts)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("engine", type=Path)
    parser.add_argument("player", type=int)
    args = parser.parse_args()
    print(json.dumps(inspect(args.directory.resolve(), args.engine, args.player), indent=2))
