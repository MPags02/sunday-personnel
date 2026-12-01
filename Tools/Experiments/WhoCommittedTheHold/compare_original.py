"""Compare pre-flag engagements in three original careers with the published gamebooks."""
from collections import Counter
import json
from pathlib import Path
import sys

def read(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))

def compare(original, traced):
    by_seed = {r["seed"]: r for r in original}
    matches, duties, examples = Counter(), Counter(), []
    for season in traced:
        ordinary = by_seed[season["seed"]]
        assert ordinary["flags"] == [{k: v for k, v in p.items() if k != "before"} for p in season["flags"]]
        for flag in season["flags"]:
            play = flag["before"]
            group = "run" if play["kind"] == "run" else "dropback"
            blockers = play["assignments"]
            seen = any(a["blocker_id"] == flag["id"] for a in blockers)
            evidence = "charged tackle among assignments" if seen else (
                "other blockers charted" if blockers else "no recorded block")
            matches[f"{group} / {evidence}"] += 1
            for a in blockers:
                duties[f"{a['duty']} / {a['position']}"] += 1
            if blockers and not seen:
                examples.append(dict(seed=season["seed"], **flag))
    return {"confirmed_unchanged_calls":sum(matches.values()),"known_engagements":matches,
            "assignments":duties,"runs_with_other_named_blockers":examples}

if __name__ == "__main__":
    print(json.dumps(compare(read(sys.argv[1]),[read(f) for f in sys.argv[2:]]),indent=2))
