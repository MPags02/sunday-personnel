import collections
import json
import pathlib
import sys

folder = pathlib.Path(sys.argv[1])
def load(variant):
    return [json.loads(line) for line in (folder / f"{variant}.jsonl").read_text().splitlines()]

counts = collections.Counter()
baseline = load("baseline")
review = load("review")
assert len(baseline) == len(review) == 12_000
for first, second in zip(baseline, review):
    key = (first["distance"], first["index"])
    assert key == (second["distance"], second["index"])
    old, new = first.get("pass"), second.get("pass")
    if old and old["result"] == "intercepted":
        counts["identical interceptions"] += 1
        assert first == second, (key, first, second)
    if first == second:
        continue
    assert key[0] <= 10 and old and new, (key, first, second)
    assert old["result"] == "caught" and new["result"] == "incomplete", (key, first, second)
    assert old["targetAirYards"] == new["targetAirYards"] >= key[0], (key, first, second)
    assert new["breakupByID"] == new["catchPointDefenderID"] == first["marker"] == second["marker"], (key, first, second)
    assert not new.get("drop") and new["breakupContact"] == "At the ball", (key, first, second)
    counts["touchdowns broken up"] += 1
    counts[f"{key[0]} yards"] += 1
    counts[f"recorded as {second['finalKind']}"] += 1
assert counts["identical interceptions"] > 0
assert counts["touchdowns broken up"] > 0
print(json.dumps(counts, sort_keys=True))
