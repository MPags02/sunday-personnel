"""Compare rushing-role distributions in full schedules and advancing careers."""

import argparse
import json
from collections import Counter
from pathlib import Path
from statistics import median


def outcome(runs):
    count = len(runs)
    return {
        "carries": count,
        "mean": round(sum(runs) / count, 2) if count else None,
        "median": median(runs) if runs else None,
        "losses": sum(g < 0 for g in runs),
        "gains_0_to_2": sum(0 <= g <= 2 for g in runs),
        "gains_3_to_7": sum(3 <= g <= 7 for g in runs),
        "gains_8_to_19": sum(8 <= g <= 19 for g in runs),
        "gains_20_to_39": sum(20 <= g <= 39 for g in runs),
        "gains_40_plus": sum(g >= 40 for g in runs),
    }


def summarize_games(seasons):
    buckets = {}
    for season in seasons.values():
        for name, group in season["pairs"].items():
            total = buckets.setdefault(name, {"gains": [], "td": 0, "fumbles": 0})
            total["gains"].extend(group["distance"])
            total["td"] += group["touchdowns"]
            total["fumbles"] += group["fumbles"]
    clubs = []
    for season in seasons.values():
        clubs.extend(season["teams"].values())
        clubs.extend([0] * (32 - len(season["teams"])))
    clubs.sort()
    return {
        "games": sum(s["games"] for s in seasons.values()),
        "points": sum(s["points"] for s in seasons.values()),
        "per_club_handoffs": {
            "zero": clubs.count(0),
            "median": median(clubs),
            "p90": clubs[int(0.90 * (len(clubs) - 1))],
            "max": max(clubs),
        },
        "calls": {
            name: {**outcome(g["gains"]), "td": g["td"], "fumbles": g["fumbles"]}
            for name, g in sorted(buckets.items())
        },
        "seasons": {
            seed: {
                "carries": s["wrCarries"],
                "qb": s["qbCarries"],
                "rb": s["rbCarries"],
                "fakes": s["fakes"],
                "positive_clubs": len(s["teams"]),
                "carriers": len(s["players"]),
                "top_receivers": dict(Counter(s["players"]).most_common(3)),
                "film": s["samples"],
            }
            for seed, s in seasons.items()
        },
    }


def summarize_career(seasons):
    total = Counter()
    for season in seasons:
        for receiver in season["receivers"]:
            total[(receiver["id"], receiver["name"])] += receiver["carries"]
    leaders = []
    for (id, name), carries in total.most_common(3):
        rows = []
        for season in seasons:
            for receiver in season["receivers"]:
                if receiver["id"] == id:
                    rows.append({"year": season["year"], **receiver})
        leaders.append({"name": name, "career_carries": carries, "seasons": rows})
    return {
        "years": [
            {
                "year": s["year"],
                "carries": s["carries"],
                "yards": s["yards"],
                "touchdowns": s["touchdowns"],
                "other_WR_rushes": s["otherWRRushes"],
                "receivers": len(s["receivers"]),
                "clubs": len(s["clubs"]),
                "top": s["receivers"][0],
            }
            for s in seasons
        ],
        "career_leaders": leaders,
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("kind", choices=["schedules", "career"])
    parser.add_argument("source", type=Path)
    args = parser.parse_args()
    rows = json.loads(args.source.read_text(encoding="utf-8-sig"))
    answer = (
        summarize_games(rows) if args.kind == "schedules" else summarize_career(rows)
    )
    print(json.dumps(answer, indent=2, ensure_ascii=False))
