"""Compare spring outcomes from the same complete winter save across two Windows engines."""

import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
from statistics import median

from gm_replay import read_career


def season_lines(state):
    # Swift encodes dictionaries keyed by an enum as alternating key/value arrays.
    # The order of these dictionary entries can change when reopening the same save.
    lines = state["market"]["lastSeason"]
    for line in lines.values():
        alignment = (line.get("film") or {}).get("receivingAlignment") or {}
        for owner, key in [(alignment, "locations"), (line.get("rushUsage") or {}, "runs")]:
            if isinstance(owner.get(key), list):
                encoded = owner[key]
                assert len(encoded) % 2 == 0
                owner[key] = dict(zip(encoded[::2], encoded[1::2]))
                assert 2 * len(owner[key]) == len(encoded)
    return lines


def people(state):
    current = {p["id"]: p for c in state["clubs"] for p in c["players"]}
    market = state.get("market") or {}
    for p in market.get("freeAgents", []):
        current[p["id"]] = p
    for kind in ("injured", "practice"):
        for roster in ((market.get("reserves") or {}).get(kind) or {}).values():
            for p in roster:
                current[p["id"]] = p
    return current


def compare(original, candidate):
    pre = [next((p / "pre-retention").glob("*.career")) for p in (original, candidate)]
    assert pre[0].read_bytes() == pre[1].read_bytes()
    before, after = [
        read_career(next(p.glob("*.career"))) for p in (original, candidate)
    ]
    assert season_lines(before) == season_lines(after)
    old, new = people(before), people(after)
    assert old.keys() == new.keys()
    changes = Counter()
    magnitudes = {"hands": [], "power": []}
    for id in sorted(old):
        was, now = old[id], new[id]
        differences = {
            k: round(v - was["skills"][k], 8)
            for k, v in now["skills"].items()
            if abs(v - was["skills"][k]) > 1e-7
        }
        if differences:
            assert now["position"] == "WR", (id, now["name"], differences)
            assert set(differences) <= {"power", "hands"}
            changes[tuple(sorted(differences))] += 1
            for key, v in differences.items():
                magnitudes[key].append(v)
    replies = [
        json.loads((p / "spring-work.json").read_text(encoding="utf8"))
        for p in (original, candidate)
    ]
    first = {r["player"]: r for r in replies[0]["witnesses"]}
    named = []
    for r in replies[1]["witnesses"]:
        if r["targets"] == 0 and r["reopened"]:
            earlier = first[r["player"]]
            named.append(
                {
                    "player": r["name"],
                    "id": r["player"],
                    "age": r["age"],
                    "club": r["club"],
                    "first_routes": r["first_reads"],
                    "second_routes": r["second_reads"],
                    "targets": r["targets"],
                    "charted_jet_handoffs": r["jet_handoffs"],
                    "recorded_blocks": r["run_blocks"],
                    "previous_review": earlier["reopened"],
                    "new_review": r["reopened"],
                    "previous_skill_changes": earlier.get("skill_change"),
                    "new_skill_changes": r.get("skill_change"),
                }
            )
    return {
        "seed": replies[1]["seed"],
        "common_winter_sha256": hashlib.sha256(pre[0].read_bytes()).hexdigest(),
        "shared_spring_people": len(old),
        "unchanged_previous_season_stat_lines": len(before["market"]["lastSeason"]),
        "affected_receivers": sum(changes.values()),
        "changes": {"/".join(k): v for k, v in sorted(changes.items())},
        "added_practice_by_skill": {
            k: {
                "n": len(v),
                "min": min(v),
                "median": round(median(v), 6),
                "max": max(v),
            }
            for k, v in magnitudes.items()
            if v
        },
        "untargeted_receivers": named,
    }


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("original", type=Path)
    cli.add_argument("candidate", type=Path)
    args = cli.parse_args()
    print(
        json.dumps(compare(args.original, args.candidate), ensure_ascii=False, indent=2)
    )
