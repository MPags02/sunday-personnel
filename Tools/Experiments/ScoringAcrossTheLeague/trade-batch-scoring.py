"""Compare the two paired deadline-trade scoring cohorts."""
import argparse
from collections import Counter, defaultdict
import hashlib
import json
from pathlib import Path
from random import Random
from statistics import mean

from current import FIRST_SEEDS, summarize_cohort

ARMS = ("before", "after")
SHARDS = ("first", "second")


def read_cohort(directory, arm, cohort):
    return [row for part in SHARDS
            for row in json.loads((directory / f"{arm}-{cohort}-{part}.json").read_text())]


def fixture_scores(season):
    points = Counter()
    games_by_club = Counter()
    cases = {}
    for game in season["schedule"]:
        fixture = (game["fixture"], game["week"], game["home"], game["away"])
        assert fixture not in cases
        assert game["home"] != game["away"] and 1 <= game["week"] <= 18
        assert min(game["homePoints"], game["awayPoints"]) >= 0
        cases[fixture] = (game["homePoints"], game["awayPoints"])
        for side in ("home", "away"):
            points[game[side]] += game[f"{side}Points"]
            games_by_club[game[side]] += 1
    assert len(cases) == len(season["schedule"]) == 272
    assert set(games_by_club) == set(range(32)) and set(games_by_club.values()) == {17}
    assert all(points[club["clubID"]] == club["points"] for club in season["clubs"])
    return cases


def trade_counts(seasons):
    trades, receivers, players = Counter(), Counter(), Counter()
    by_position = Counter()
    for season in seasons:
        for trade in season["trades"]:
            week = trade["week"]
            assert 1 <= week <= 18 and trade["buyer"] != trade["seller"]
            assert season["user"] not in (trade["buyer"], trade["seller"])
            trades[week] += 1
            moved = trade["sent"] + trade["acquired"]
            assert len({row["id"] for row in moved}) == len(moved)
            players[week] += len(moved)
            for player in moved:
                by_position[player["position"]] += 1
                if player["position"] == "WR":
                    receivers[week] += 1
    return {"tradesByWeek": trades, "playersByWeek": players,
            "receiverMovesByWeek": receivers, "playerMovesByPosition": by_position}


def paired_interval(values):
    random = Random(123)
    draws = sorted(mean(random.choices(values, k=len(values))) for _ in range(6000))
    return {"mean": mean(values), "interval95": [draws[150], draws[5849]]}


def compare(directory, cohort, first_seed, *, personnel=False):
    seasons = {arm: read_cohort(directory, arm, cohort) for arm in ARMS}
    complete = {arm: summarize_cohort(rows, first_seed) for arm, rows in seasons.items()}
    quartiles = defaultdict(lambda: Counter())
    changed_weeks = Counter()
    weekly_changes = defaultdict(list)
    scoring_deltas, opening_week_deltas = [], []
    for before, after in zip(seasons["before"], seasons["after"]):
        assert (before["seed"], before["user"]) == (after["seed"], after["user"])
        controls = fixture_scores(before)
        observed = fixture_scores(after)
        assert controls.keys() == observed.keys()
        first_week = [fixture for fixture in controls if fixture[1] == 1]
        assert first_week
        if not personnel:
            assert all(controls[fixture] == observed[fixture] for fixture in first_week), before["seed"]
        opening_week_deltas.append(
            mean(sum(observed[fixture]) - sum(controls[fixture]) for fixture in first_week) / 2
        )
        for fixture, scores in controls.items():
            updated = observed[fixture]
            if scores != updated:
                changed_weeks[fixture[1]] += 1
            weekly_changes[fixture[1]].append(sum(updated) - sum(scores))
        original = sorted(before["clubs"], key=lambda club: (club["openingOffenseGradeSum"], club["clubID"]))
        treatment = {club["clubID"]: club for club in after["clubs"]}
        assert len(treatment) == 32
        for index, prior in enumerate(original):
            later = treatment[prior["clubID"]]
            assert (prior["club"], prior["openingOffenseGradeSum"]) == (later["club"], later["openingOffenseGradeSum"])
            group = quartiles[index // 8 + 1]
            group["teamSeasons"] += 1
            group["beforePoints"] += prior["points"]
            group["afterPoints"] += later["points"]
            for threshold in (200, 236):
                low_before = prior["points"] < threshold
                low_after = later["points"] < threshold
                group[f"beforeBelow{threshold}"] += low_before
                group[f"afterBelow{threshold}"] += low_after
                group[f"enterBelow{threshold}"] += not low_before and low_after
                group[f"leaveBelow{threshold}"] += low_before and not low_after
        scoring_deltas.append(sum(after["clubs"][index]["points"] for index in range(32)) / 544
                              - sum(club["points"] for club in original) / 544)

    report = {
        "completedCalendarsPerArm": len(seasons["before"]),
        "league": complete,
        "fixedOpeningOffenseQuartiles": quartiles,
        "pairedPointsPerClubGameChange": paired_interval(scoring_deltas),
        "changedScorelinesByWeek": changed_weeks,
        "pointsPerClubGameChangeByWeek": {week: mean(changes) / 2 for week, changes in weekly_changes.items()},
        "seasonTrades": {arm: trade_counts(rows) for arm, rows in seasons.items()},
    }

    if personnel:
        report["pairedOpeningWeekPointsPerClubGameChange"] = paired_interval(opening_week_deltas)
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Compare verified scoring calendars")
    parser.add_argument("source", type=Path)
    parser.add_argument("--personnel", nargs=2, metavar=("BASELINE", "PUBLISHED"))
    args = parser.parse_args()
    result = {cohort: compare(args.source, file_label, FIRST_SEEDS[cohort], personnel=args.personnel is not None)
              for cohort, file_label in (("matched", "matched"), ("heldOut", "heldout"))}
    if args.personnel:
        result["engines"] = dict(zip(ARMS, args.personnel))
        result["artifactSHA256"] = {
            path.name: hashlib.sha256(path.read_bytes()).hexdigest()
            for path in sorted(args.source.glob("*.json"))
        }
        assert len(result["artifactSHA256"]) == 8
    print(json.dumps(result, indent=2, sort_keys=True))
