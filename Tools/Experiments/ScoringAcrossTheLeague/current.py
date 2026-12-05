"""Compare current complete calendars with the archived scoring study."""

import argparse
from collections import Counter, defaultdict
import hashlib
import json
from pathlib import Path

from compare import read, summarize

FIRST_SEEDS = {"matched": 812471, "heldOut": 912471}
CALENDARS = 24
CLUBS_PER_QUARTILE = 8
FLOW_COUNTS = (
    "games", "earlyDownSnaps", "earlyDownYards", "gainsOfTwenty",
    "possessions", "punts", "touchdowns", "redZonePossessions", "redZoneTouchdowns",
)


def summarize_quartile(clubs, flows):
    counts = Counter()
    starts = Counter()
    downs = {down: defaultdict(Counter) for down in ("third", "fourth")}
    for flow in flows:
        counts.update({key: flow[key] for key in FLOW_COUNTS})
        starts.update(flow["startSpots"])
        for down, bands in downs.items():
            for band, outcome in flow[down].items():
                assert 0 <= outcome["converted"] <= outcome["attempts"]
                bands[band].update(outcome)
    games = len(clubs) * 17
    points = [club["points"] for club in clubs]
    return {
        "clubSeasons": len(clubs),
        "teamGames": games,
        "averageOpeningStarterGrade": round(sum(c["openingOffenseGradeSum"] for c in clubs) / (len(clubs) * 11), 3),
        "pointsPerTeamGame": round(sum(points) / games, 4),
        "lowestSeasonPoints": min(points),
        "seasonsBelow200": sum(points_for < 200 for points_for in points),
        "seasonsBelow236": sum(points_for < 236 for points_for in points),
        "featuredOffense": {**counts, "startSpots": starts, **downs},
    }


def summarize_cohort(leagues, first_seed):
    assert [season["seed"] for season in leagues] == [first_seed + index * 157 for index in range(CALENDARS)]
    grouped_clubs = [list() for _ in range(4)]
    grouped_flows = [list() for _ in range(4)]
    season_scores = []
    for season in leagues:
        clubs = sorted(season["clubs"], key=lambda club: (club["openingOffenseGradeSum"], club["clubID"]))
        assert len({club["clubID"] for club in clubs}) == len(clubs) == 4 * CLUBS_PER_QUARTILE
        flows = season["featuredFlowByClub"]
        assert sum(flow["games"] for flow in flows.values()) == season["featuredGames"] * 2 == 34
        assert sum(flow["possessions"] for flow in flows.values()) == sum(season["featuredDrives"].values())
        assert sum(flow["redZonePossessions"] for flow in flows.values()) <= sum(season["featuredDrivesSnappingInRedZone"].values())
        for index, club in enumerate(clubs):
            quartile = index // CLUBS_PER_QUARTILE
            grouped_clubs[quartile].append(club)
            season_scores.append({
                "seed": season["seed"], "clubID": club["clubID"], "club": club["club"],
                "points": club["points"], "openingOffenseQuartile": quartile + 1,
            })
            if flow := flows.get(str(club["clubID"])):
                assert sum(flow["startSpots"].values()) == flow["possessions"]
                grouped_flows[quartile].append(flow)
    totals = summarize(leagues)
    lowest_first = sorted(season_scores, key=lambda club: (club["points"], club["seed"], club["clubID"]))
    totals["lowestScoringClubs"] = lowest_first[:5]
    totals["openingOffenseQuartiles"] = {
        str(index): summarize_quartile(clubs, flows)
        for index, (clubs, flows) in enumerate(zip(grouped_clubs, grouped_flows), start=1)
    }
    return totals


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine")
    parser.add_argument("observer")
    parser.add_argument("matched", type=Path)
    parser.add_argument("held_out", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()

    archive = read(Path(__file__).with_name("league-and-drive-results.json"))
    paths = {"matched": args.matched, "heldOut": args.held_out}
    result = {
        "engine": args.engine,
        "observer": args.observer,
        "historicalEngine": "d520db8",
        "historical": archive["publicStartingGame"],
        "nfl2024PerTeamGame": archive["nfl2024PerTeamGame"],
        "officialStandings": archive["official"]["standings"],
        "rawSourceSHA256": {label: hashlib.sha256(path.read_bytes()).hexdigest() for label, path in paths.items()},
    }
    for label, path in paths.items():
        result[label] = summarize_cohort(read(path), FIRST_SEEDS[label])
    args.output.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n", encoding="utf8")


if __name__ == "__main__":
    main()
