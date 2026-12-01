"""Reconcile every recorded rookie game, role opportunity, and prospect reading across two versions."""
import argparse
import json
from pathlib import Path


def read(file):
    return json.loads(file.read_text(encoding="utf8"))


def compare(a, b):
    before, after = read(a / "visits.json"), read(b / "visits.json")
    assert before["seed"] == after["seed"] and before["clock"] == after["clock"]
    rows = []
    for key, original in before["pairs"].items():
        candidate = after["pairs"][key]
        assert original["film"]["visits"] == candidate["film"]["visits"]
        assert original["withWorkout"]["visits"] == candidate["withWorkout"]["visits"]
        record = {"player": original["film"]["player"]}
        for label, case in [("original", original), ("candidate", candidate)]:
            record[label] = {study: [case[study]["skills"]["low"], case[study]["skills"]["high"]] for study in ["film","withWorkout"]}
            record[label]["filmTakeaway"] = case["film"]["role"]["takeaway"]
            record[label]["checkedTakeaway"] = case["withWorkout"]["role"]["takeaway"]
        if (a / f"rookie-{key}.json").exists():
            old, new = read(a / f"rookie-{key}.json"), read(b / f"rookie-{key}.json")
            for item in ("pick", "default", "opening", "games", "line"): assert old[item] == new[item]
            record["identicalRegularSeasonGames"] = len(old["games"])
            record["pro"] = new["draft"]
        rows.append(record)
    return {"seed": before["seed"], "club": before["club"], "clock": before["clock"], "reports": rows}


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    for arg in ("original", "candidate", "destination"): cli.add_argument(arg, type=Path)
    a = cli.parse_args()
    a.destination.write_text(json.dumps(compare(a.original, a.candidate), ensure_ascii=False, indent=2) + "\n", encoding="utf8")
