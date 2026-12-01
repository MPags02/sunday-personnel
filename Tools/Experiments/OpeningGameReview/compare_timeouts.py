"""Compare complete opening-week gamebooks and every snap, allowing only a timeout removed on the final whistle."""
import argparse
from collections import Counter
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from audit_simulation import read_career
from replay_tight_end_careers import session


def read_game(folder):
    save, = folder.glob("*.career")
    game = read_career(save, include_history=False)["latestGame"]
    for player in game["players"].values():
        # These Swift dictionaries use enum keys. Codable stores them as unordered key/value pairs.
        for container, key in [(player.get("rushUsage", {}), "runs"),
                               (player.get("film", {}).get("receivingAlignment", {}), "locations")]:
            values = container.get(key)
            if isinstance(values, list):
                container[key] = dict(zip(values[::2], values[1::2], strict=True))
    return game


def compare(control, trial, engine):
    corrections = Counter()
    count = 0
    for path in sorted(trial.glob("*/*/review.json")):
        job = path.parent.relative_to(trial)
        old_game, fixed_game = read_game(control / job), read_game(path.parent)
        old_plays, fixed_plays = old_game.pop("events"), fixed_game.pop("events")
        assert old_game == fixed_game, f"{job}: statistics or game metadata differ"
        removed = []
        for index, (old, fixed) in enumerate(zip(old_plays, fixed_plays, strict=True)):
            if old == fixed:
                if old.get("timeoutTeam") is not None and old["quarter"] in (2, 4):
                    corrections["other recorded timeouts preserved"] += 1
                continue
            recognized = old.get("timeoutTeam") is not None and fixed.get("timeoutTeam") is None
            assert recognized and old["seconds"] <= 9, (job, index, old, fixed)
            assert index == len(old_plays) - 1 or old_plays[index + 1]["quarter"] != old["quarter"]
            old.pop("timeoutTeam")
            assert old == fixed, f"{job}, snap {index}: something else changed"
            corrections["timeouts removed on a period's last snap"] += 1
            removed.append(str(old["id"]))
            print(f"{job}: Q{old['quarter']} {old['seconds']} seconds, {old['detail']}")
        if engine and removed:
            save, = path.parent.glob("*.career")
            with session(engine.resolve(), path.parent.resolve(), save.stem) as send:
                film = send("view", screen="Film")
                for key in removed:
                    row = next(r for r in film["rows"] if r["key"] == key)
                    assert "Timeout:" not in row["detail"], row
                    print("Reopened film:", row["detail"].replace("\n", " · "))
        count += 1
    assert count and corrections["timeouts removed on a period's last snap"]
    print(f"{count} complete gamebooks and all other snap fields matched.")
    print(dict(corrections))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("control", type=Path)
    parser.add_argument("trial", type=Path)
    parser.add_argument("--engine", type=Path, help="Reopen repaired games and verify their actual Film rows.")
    options = parser.parse_args()
    compare(options.control, options.trial, options.engine)
