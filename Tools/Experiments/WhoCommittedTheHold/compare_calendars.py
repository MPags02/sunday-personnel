"""Compare the spot, clock, score, named primary participants and player box for every paired fixture."""
from collections import Counter, defaultdict
import json
from pathlib import Path
import sys


def read(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def summarize(original, candidate):
    counts, positions, duties, by_type = Counter(), Counter(), Counter(), defaultdict(Counter)
    per_season = []
    for a, b in zip(original, candidate, strict=True):
        assert a["seed"] == b["seed"]
        assert a["games"] == b["games"]
        counts["full_games"] += len(a["games"])
        assert len(a["calls"]) == len(b["calls"])
        local = Counter()
        for old, new in zip(a["calls"], b["calls"], strict=True):
            essential = ("fixtureID", "play", "down", "spot", "needed", "quarter", "seconds", "offense", "accepted")
            assert all(old[k] == new[k] for k in essential)
            assert old["position"] == "OT"
            counts["offensive_holding"] += 1
            counts["accepted" if new["accepted"] else "declined"] += 1
            position, duty = new.get("position", "unassigned"), new.get("duty", "unassigned")
            duties[duty] += 1
            positions[position] += 1
            local[position] += 1
            if duty == "unassigned":
                group = "uncharted"
            elif duty in ("Pass protection", "Blitz pickup", "Protection help", "Screen block"):
                group = "dropback"
            else:
                group = "run"
            by_type[group][position] += 1
        per_season.append({"seed":a["seed"],"games":len(a["games"]),"calls":len(a["calls"]),"positions":local})
    return {"matched":counts,"positions":positions,"duty":duties,"by_action":by_type,"seasons":per_season}


if __name__ == "__main__":
    print(json.dumps(summarize(read(sys.argv[1]), read(sys.argv[2])), indent=2))
