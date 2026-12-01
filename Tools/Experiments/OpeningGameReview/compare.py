"""Compare the same real opening-day games on two Windows builds."""
import argparse
import json
from pathlib import Path


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def compare(control, trial):
    cases = sorted(trial.glob("*/*/review.json"))
    assert cases, "No trial games"
    for path in cases:
        key = path.relative_to(trial)
        old, new = read(control / key), read(path)
        for field in ("job", "game", "user", "result", "late"):
            assert old[field] == new[field], (key, field)
        for old_row, new_row in zip(old["scoring"]["rows"], new["scoring"]["rows"], strict=True):
            assert old_row["cells"] == new_row["cells"] and old_row["detail"] == new_row["detail"]
        old_plays = {row["key"] for row in old["archive"]["rows"]}
        new_plays = [row["key"] for row in new["archive"]["rows"]]
        assert old_plays.issubset(new_plays) and len(set(new_plays)) == len(new_plays)
        row = new["archive"]["rows"][0] if new_plays else None
        if row and row["cells"][2].startswith("Final chance"):
            print(key.parent, old["result"]["cells"][1], row["cells"][0], row["cells"][2],
                  row["detail"].replace("\n", " · "), "previously archived" if row["key"] in old_plays else "newly filed")
        else:
            assert old["archive"]["rows"] == new["archive"]["rows"]
    print(f"{len(cases)} unchanged games and scoring summaries; every preexisting highlight retained.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("control", type=Path)
    parser.add_argument("trial", type=Path)
    options = parser.parse_args()
    compare(options.control, options.trial)
