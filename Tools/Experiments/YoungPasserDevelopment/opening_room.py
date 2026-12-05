"""Follow draft choices into their opening quarterback rooms and regular-season work."""
import collections
import json
from pathlib import Path
import statistics
import sys

ROOT = Path(sys.argv[1])
ARMS = "released", "draft-and-camp"
SEEDS = {39011, 39013, 39017, 39019, 39023, 39029}

def summarize(passers):
    playing = [p for p in passers if p["attempts"] >= 200]
    grades = [p["openingOverall"] for p in passers if "openingOverall" in p]
    return {
        "passers": len(passers),
        "mean_opening_overall": round(statistics.mean(grades), 3) if grades else None,
        "week_one_starter": sum(p.get("openingDepth") == 1 for p in passers),
        "week_one_backup": sum(p.get("openingDepth", 0) > 1 for p in passers),
        "week_one_outside_active_depth": sum("openingDepth" not in p for p in passers),
        "any_attempts": sum(p["attempts"] > 0 for p in passers),
        "200_attempts": len(playing),
        "qualifying_week_one_starter": sum(p.get("openingDepth") == 1 for p in playing),
    }

result = {}
for arm in ARMS:
    seasons = {}
    by_round = collections.defaultdict(list)
    starter_age = collections.Counter()
    for shard in ("first", "second", "third"):
        path, = (ROOT / f"draft-rooms-{arm}-{shard}").glob("*.jsonl")
        for line in path.read_text().splitlines():
            season = json.loads(line)
            key = season["seed"], season["offset"]
            if key in seasons or season["games"] != 272:
                raise ValueError(f"Unexpected season {key} in {arm}")
            seasons[key] = season["games"]
            if season["offset"] == 0:
                continue
            starters = [p for p in season["passers"] if p.get("openingDepth") == 1]
            if len({p["openingClub"] for p in starters}) != 32:
                raise ValueError(f"Incomplete opening QB depth {key}")
            starter_age.update(str(p["age"]) for p in starters)
            for passer in season["passers"]:
                if passer["rookie"]:
                    draft_round = passer.get("draftRound")
                    key = "undrafted" if draft_round is None else ("rounds 3–7" if draft_round >= 3 else f"round {draft_round}")
                    by_round[key].append(passer)
    if set(seasons) != {(seed, offset) for seed in SEEDS for offset in range(9)}:
        raise ValueError(f"Incomplete replay on {arm}")
    result[arm] = {
        "games": sum(seasons.values()),
        "rookies": summarize([p for group in by_round.values() for p in group]),
        "rookies_by_round": {key: summarize(group) for key, group in by_round.items()},
        "opening_starters_by_age": dict(starter_age),
    }
print(json.dumps(result, indent=2, sort_keys=True))
