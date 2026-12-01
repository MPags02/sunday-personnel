"""Pair every recorded fourth-down hold on the same fixture, snap, field position and possession."""

from collections import Counter
import json
from pathlib import Path
import sys


def compare(before, after):
    def rows(calendars):
        return {(c["seed"], f["fixture"], f["play"]): f for c in calendars for f in c["fourth"]}
    original, candidate = rows(before), rows(after)
    assert {c["seed"] for c in before} == {c["seed"] for c in after}
    counts, restored, positions, flips = Counter(), Counter(), Counter(), []
    for key in sorted(original):
        a, b = original[key], candidate[key]
        for field in ("week","quarter","seconds","offense","spot","needed","namedBlocker"):
            assert a[field] == b[field], (key,field,a,b)
        failed = a["originalYards"] < a["needed"]
        assert a["decision"] == "accepted"
        positions[a["listedPosition"]] += 1
        if failed:
            assert b["decision"] == "declined"
            assert a["originalKind"] == b["kind"] and a["originalYards"] == b["originalYards"]
            restored[b["kind"]] += 1
            counts["stopped / now declined"] += 1
        else:
            assert b["decision"] == "accepted" and a["kind"] == b["kind"]
            counts["converted / still accepted"] += 1
        def winner(f):
            return (f["homeScore"]>f["awayScore"])-(f["homeScore"]<f["awayScore"])
        if winner(a) != winner(b):
            flips.append({"seed":key[0],"original":a,"candidate":b})
    assert original.keys() == candidate.keys()
    return {"seeds":[s["seed"] for s in before],"games_per_version":sum(s["games"] for s in before),
            "original_points":sum(s["points"] for s in before),"candidate_points":sum(s["points"] for s in after),
            "paired_fourth_down":counts,"retained_result":restored,"flagged_positions":positions,"changed_winners":flips}


if __name__ == "__main__":
    a,b = [json.loads(Path(f).read_text(encoding="utf8")) for f in sys.argv[1:]]
    print(json.dumps(compare(a,b),indent=2,ensure_ascii=False))
