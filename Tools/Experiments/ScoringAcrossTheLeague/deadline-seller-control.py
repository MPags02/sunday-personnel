"""Compare the released two-week seller desk with the same engine without that call."""

import argparse
from collections import Counter, defaultdict
import importlib
import json
from pathlib import Path

from current import FIRST_SEEDS

scoring = importlib.import_module("trade-batch-scoring")
roles = importlib.import_module("deadline-scoring-tail")
COHORTS = {"matched": "matched", "heldOut": "heldout"}
ARMS = {"before": "before", "released": "after", "deskDisabled": "seller-disabled"}


def opening_clubs(season):
    return {
        club["clubID"]: (club["club"], club["openingOffenseGradeSum"])
        for club in season["clubs"]
    }


def points_by_group(season, scores, groups, totals):
    season_points = {club["clubID"]: club["points"] for club in season["clubs"]}
    for group, clubs in groups.items():
        row = totals[group]
        row["clubSeasons"] += len(clubs)
        row["seasonPoints"] += sum(season_points[club] for club in clubs)
        for threshold in (200, 236):
            row[f"seasonsBelow{threshold}"] += sum(season_points[club] < threshold for club in clubs)
        for (_, week, home, away), points in scores.items():
            if week < 8:
                continue
            for club, scored in zip((home, away), points, strict=True):
                if club in clubs:
                    row["clubGamesFromWeek8"] += 1
                    row["pointsFromWeek8"] += scored
                    row["gamesBelow12FromWeek8"] += scored < 12


def compare_cohort(directory, cohort, published):
    label = COHORTS[cohort]
    first_seed = FIRST_SEEDS[cohort]
    regenerated = scoring.compare(directory, label, first_seed)
    assert json.loads(json.dumps(regenerated)) == published, cohort

    seasons = {key: scoring.read_cohort(directory, stem, label) for key, stem in ARMS.items()}
    assert all(len(rows) == 24 for rows in seasons.values())
    totals = {arm: defaultdict(Counter) for arm in ARMS}
    disabled_vs = {arm: Counter() for arm in ("before", "released")}
    changes = {arm: [] for arm in ("before", "released")}

    for before, released, disabled in zip(*seasons.values(), strict=True):
        calendar = dict(zip(ARMS, (before, released, disabled), strict=True))
        assert all((season["seed"], season["user"]) == (before["seed"], before["user"])
                   for season in calendar.values())
        clubs = opening_clubs(before)
        assert len(clubs) == 32
        assert all(opening_clubs(season) == clubs for season in calendar.values())
        scores = {arm: scoring.fixture_scores(season) for arm, season in calendar.items()}
        assert all(cases.keys() == scores["before"].keys() for cases in scores.values())
        assert all(all(cases[fixture] == score for fixture, score in scores["before"].items()
                       if fixture[1] < 8) for cases in scores.values())

        buyers, sellers, _, _, _ = roles.deadline_roles(before, released)
        lowest = set(sorted(clubs, key=lambda club: (clubs[club][1], club))[:8])
        groups = {"league": set(clubs), "lowestOpeningOffense": lowest, "releasedSellerOnly": sellers - buyers,
                  "lowestReleasedSellerOnly": lowest & (sellers - buyers)}
        for arm, season in calendar.items():
            points_by_group(season, scores[arm], groups, totals[arm])

        observed = scores["deskDisabled"]
        disabled_moves = roles.player_movements(disabled["trades"])
        disabled_points = sum(club["points"] for club in disabled["clubs"])
        for arm in disabled_vs:
            reference = scores[arm]
            changed = sum(observed[key] != reference[key] for key in observed)
            disabled_vs[arm]["differentScorelines"] += changed
            disabled_vs[arm]["calendarsWithDifferentScores"] += changed > 0
            prior_moves = roles.player_movements(calendar[arm]["trades"])
            disabled_vs[arm]["calendarsWithDifferentPlayerMovements"] += disabled_moves != prior_moves
            reference_points = sum(club["points"] for club in calendar[arm]["clubs"])
            changes[arm].append((disabled_points - reference_points) / (32 * 17))

    for arm, archived in (("before", "before"), ("released", "after")):
        verified = published["league"][archived]
        group = totals[arm]["league"]
        for field in ("clubSeasons", "seasonsBelow200", "seasonsBelow236", "seasonPoints"):
            expected = {
                "clubSeasons": verified["clubSeasons"],
                "seasonsBelow200": verified["seasonPoints"]["below200"],
                "seasonsBelow236": verified["seasonPoints"]["below236"],
                "seasonPoints": verified["regularSeasonTotals"]["points"],
            }
            assert group[field] == expected[field], (cohort, arm, field)
    for group in totals["before"]:
        assert len({rows[group]["clubSeasons"] for rows in totals.values()}) == 1
        assert len({rows[group]["clubGamesFromWeek8"] for rows in totals.values()}) == 1

    return {
        "calendarsPerArm": len(seasons["before"]),
        "trades": {arm: scoring.trade_counts(rows) for arm, rows in seasons.items()},
        "groups": totals,
        "deskDisabledComparedWith": {
            arm: {**counts, "pointsPerClubGameChange": scoring.paired_interval(changes[arm])}
            for arm, counts in disabled_vs.items()
        },
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("raw_report_directory", type=Path)
    parser.add_argument("--reference", type=Path, default=Path(__file__).with_name("trade-batch-scoring.json"))
    args = parser.parse_args()
    published = json.loads(args.reference.read_text())
    result = {cohort: compare_cohort(args.raw_report_directory, cohort, published[cohort]) for cohort in COHORTS}
    print(json.dumps(result, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
