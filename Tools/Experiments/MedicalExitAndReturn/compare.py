"""Compare two ordinary medical playtests of the same league seasons."""

import argparse
from collections import Counter
import json
from pathlib import Path

from career import read_career


def normalized(value):
    # Swift encodes enum-keyed dictionaries as alternating keys and values.
    if isinstance(value, dict):
        return {k: normalized(v) for k, v in value.items()}
    if isinstance(value, list):
        if (
            value
            and len(value) % 2 == 0
            and all(isinstance(k, str) for k in value[::2])
            and all(isinstance(v, dict) for v in value[1::2])
        ):
            return {k: normalized(v) for k, v in zip(value[::2], value[1::2])}
        return [normalized(v) for v in value]
    return value


def compare(old, new, old_state, new_state):
    assert old["seed"] == new["seed"] and old["games"] == new["games"]
    assert len(old["individual"]) == len(new["individual"])
    recorded = Counter()
    improved = Counter()
    for previous, checked in zip(old["individual"], new["individual"]):
        for field in ("name", "year", "week", "club", "weeks", "snap", "description", "returned"):
            assert previous.get(field) == checked.get(field), (field, previous, checked)
        assert checked["onMedicalFile"] and checked["filedExit"]["clock"]
        recorded["exits"] += 1
        if checked["weeks"] == 0:
            recorded["gameOnly"] += 1
        if checked["filedExit"].get("next"):
            recorded["nextConfirmed"] += 1
        if not previous["onMedicalFile"]:
            improved["newlyVisible"] += 1

    assert old_state["schedule"] == new_state["schedule"]
    assert normalized(old_state["statistics"]) == normalized(new_state["statistics"])
    assert old_state["random"] == new_state["random"]
    assert old_state["clubs"] == new_state["clubs"]
    assert old_state.get("staffOffice") == new_state.get("staffOffice")
    current = new_state["injuriesByPlayer"]
    original = old_state["injuriesByPlayer"]
    actual = {}
    for player, reports in current.items():
        positive = [{k: v for k, v in r.items() if k != "exit"} for r in reports if r["expectedWeeks"] > 0]
        if positive:
            actual[player] = positive
    assert actual == original

    def group(report):
        if report["preseason"]:
            return "camp"
        return "playoffs" if report["week"] > 18 else "regularSeason"

    filed = Counter(group(r) for reports in current.values() for r in reports if r["expectedWeeks"] == 0)
    prior = sum(map(len, original.values()))
    return {
        "seed": old["seed"],
        "years": [r["year"] for r in old["years"]],
        "clubGames": len(old["games"]),
        **recorded,
        **improved,
        "leagueWidePositiveForecastsPreserved": prior,
        "leagueWideGameOnlyExits": filed,
    }


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("before", type=Path)
    p.add_argument("after", type=Path)
    p.add_argument("before_save", type=Path)
    p.add_argument("after_save", type=Path)
    args = p.parse_args()
    print(
        json.dumps(
            compare(
                json.loads(args.before.read_text()),
                json.loads(args.after.read_text()),
                read_career(args.before_save, include_history=False),
                read_career(args.after_save, include_history=False),
            ),
            indent=2,
        )
    )
