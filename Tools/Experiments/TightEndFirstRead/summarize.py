from collections import Counter, defaultdict
import hashlib
import json
import sys


def ratios(counts):
    def pct(numerator, denominator):
        if not counts[denominator]:
            return None
        return round(100 * counts[numerator] / counts[denominator], 3)

    return {"passCalls": counts["called"], "playerFirstTargets": counts["playerFirstTargets"],
            "attachedPerCallPct": pct("attached", "called"),
            "playerFirstReadPct": pct("playerFirstReads", "called"),
            "allTightEndFirstReadPct": pct("teamTightEndFirstReads", "called"),
            "playerOpenWhenReadPct": pct("playerOpenFirstReads", "playerFirstReads"),
            "playerFirstTargetSharePct": pct("playerFirstTargets", "targetedPasses")}


rows = [json.loads(line) for line in sys.stdin]
assert len(rows) == 16 * 4 * 5
fixtures = {}
counts = defaultdict(Counter)
assertions = defaultdict(Counter)
keys = set()
for row in rows:
    key = row["seed"], row["arm"], row["rating"]
    assert key not in keys, key
    keys.add(key)
    fixture = tuple((game["id"], game["player"]) for game in row["fixtures"])
    assert len(fixture) == len({game for game, _ in fixture}) == 17
    assert fixtures.setdefault(row["seed"], fixture) == fixture, row["seed"]
    for band, tally in row["passes"].items():
        counts[row["arm"], row["rating"], band].update(tally)
        counts[row["arm"], row["rating"], "all"].update(tally)
    assertions[row["arm"], row["rating"]].update({k: row[k] for k in ("heldCalls", "heldWindows")})

for arm in ("live", "routeCallHeld", "firstWindowHeld", "bothHeld"):
    for band in ("all", "one", "twoOrMore"):
        assert counts[arm, "baseline", band] == counts["live", "baseline", band], (arm, band)
    for rating in ("technique", "powerAndTechnique", "elite"):
        held = assertions[arm, rating]
        assert (held["heldCalls"] > 0) == (arm in ("routeCallHeld", "bothHeld")), (arm, held)
        assert (held["heldWindows"] > 0) == (arm in ("firstWindowHeld", "bothHeld")), (arm, held)
    for rating in ("baseline", "power"):
        assert not any(assertions[arm, rating].values()), (arm, rating)

print("Matched fixture and starter IDs:", hashlib.sha256(json.dumps(fixtures, sort_keys=True).encode()).hexdigest())
report = defaultdict(lambda: defaultdict(dict))
for (arm, rating, band), tally in sorted(counts.items()):
    report[arm][rating][band] = ratios(tally)
json.dump(report, sys.stdout, indent=2, sort_keys=True)
print()
