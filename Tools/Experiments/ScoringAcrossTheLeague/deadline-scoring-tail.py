"""Locate the low-scoring shifts in the already-verified deadline trade replay."""

import argparse
from collections import Counter, defaultdict
import importlib
import json
from pathlib import Path
from random import Random

from current import FIRST_SEEDS

scoring = importlib.import_module("trade-batch-scoring")
COHORTS = {"matched": "matched", "heldOut": "heldout"}
TRADE_GROUPS = ("buyer", "seller", "both", "noAdditionalTrade")
THRESHOLDS = (200, 236)


def player_movements(trades):
    """Compare complete observed player movements, retaining repeated records."""
    return Counter(
        (
            trade["week"], trade["buyer"], trade["seller"],
            tuple(sorted(player["id"] for player in trade["sent"])),
            tuple(sorted(player["id"] for player in trade["acquired"])),
        )
        for trade in trades
    )


def deadline_roles(before, after):
    old, new = (player_movements(season["trades"]) for season in (before, after))
    additional, removed = new - old, old - new
    assert {movement[0] for movement in additional} <= {8, 9}
    assert {movement[0] for movement in removed} <= {8, 9}
    buyers = {movement[1] for movement in additional}
    sellers = {movement[2] for movement in additional}
    removed_clubs = {club for movement in removed for club in movement[1:3]}
    return buyers, sellers, removed_clubs, additional, sum(removed.values())


def group_for(club, buyers, sellers):
    if club in buyers and club in sellers:
        return "both"
    if club in buyers:
        return "buyer"
    if club in sellers:
        return "seller"
    return "noAdditionalTrade"


def paired_club_games(before, after):
    controls, results = map(scoring.fixture_scores, (before, after))
    assert controls.keys() == results.keys()
    by_club = defaultdict(Counter)
    for fixture, original in controls.items():
        _, week, *clubs = fixture
        updated = results[fixture]
        if week < 8:
            assert original == updated
            continue
        for club, prior_points, later_points in zip(clubs, original, updated, strict=True):
            totals = by_club[club]
            totals["gamesFromWeek8"] += 1
            totals["beforePointsFromWeek8"] += prior_points
            totals["afterPointsFromWeek8"] += later_points
            totals["beforeGamesUnder12"] += prior_points < 12
            totals["afterGamesUnder12"] += later_points < 12
    return by_club


def season_rows(before, after):
    assert (before["seed"], before["user"]) == (after["seed"], after["user"])
    buyers, sellers, removed_clubs, additional, removed_count = deadline_roles(before, after)
    games = paired_club_games(before, after)
    previous = sorted(before["clubs"], key=lambda club: (club["openingOffenseGradeSum"], club["clubID"]))
    later = {club["clubID"]: club for club in after["clubs"]}
    rows = []
    for index, prior in enumerate(previous):
        club = prior["clubID"]
        current = later[club]
        assert current["openingOffenseGradeSum"] == prior["openingOffenseGradeSum"]
        totals = games[club].copy()
        totals["teamSeasons"] = 1
        totals["beforeSeasonPoints"] = prior["points"]
        totals["afterSeasonPoints"] = current["points"]
        totals["onRemovedRecord"] = club in removed_clubs
        assert current["points"] - prior["points"] == totals["afterPointsFromWeek8"] - totals["beforePointsFromWeek8"]
        for threshold in THRESHOLDS:
            before_low, after_low = (points < threshold for points in (prior["points"], current["points"]))
            totals[f"beforeBelow{threshold}"] = before_low
            totals[f"afterBelow{threshold}"] = after_low
            totals[f"enterBelow{threshold}"] = not before_low and after_low
            totals[f"leaveBelow{threshold}"] = before_low and not after_low
        rows.append((index // 8 + 1, group_for(club, buyers, sellers), totals))
    return rows, sum(additional.values()), removed_count


def aggregate(samples):
    total = Counter()
    for sample in samples:
        total.update(sample)
    pairs = [(s["afterPointsFromWeek8"] - s["beforePointsFromWeek8"], s["gamesFromWeek8"])
             for s in samples]
    if not total["gamesFromWeek8"]:
        return dict(total)
    random = Random(123)
    resamples = []
    for _ in range(6000):
        draw = random.choices(pairs, k=len(pairs))
        games = sum(games for _, games in draw)
        if games:
            resamples.append(sum(points for points, _ in draw) / games)
    resamples.sort()
    total["calendarsWithGames"] = sum(games > 0 for _, games in pairs)
    total["pointsPerClubGameChangeFromWeek8"] = sum(points for points, _ in pairs) / total["gamesFromWeek8"]
    result = dict(total)
    if total["calendarsWithGames"] >= 2:
        result["pairedInterval95"] = [resamples[int(0.025 * len(resamples))],
                                      resamples[int(0.975 * len(resamples)) - 1]]
    return result


def verify_totals(calendars, published):
    for quartile, verified in published["fixedOpeningOffenseQuartiles"].items():
        actual = Counter()
        for calendar in calendars:
            for index, _, row in calendar:
                if index == int(quartile):
                    actual.update(row)
        for key in ("teamSeasons", "beforePoints", "afterPoints",
                    *(f"{prefix}Below{threshold}" for prefix in ("before", "after", "enter", "leave")
                      for threshold in THRESHOLDS)):
            field = {"beforePoints": "beforeSeasonPoints", "afterPoints": "afterSeasonPoints"}.get(key, key)
            assert actual[field] == verified.get(key, 0), (quartile, key)
    assert (
        sum(row["afterSeasonPoints"] - row["beforeSeasonPoints"] for calendar in calendars for _, _, row in calendar)
        == published["league"]["after"]["regularSeasonTotals"]["points"]
        - published["league"]["before"]["regularSeasonTotals"]["points"]
    )


def compare_cohort(directory, cohort, published):
    regenerated = scoring.compare(directory, COHORTS[cohort], FIRST_SEEDS[cohort])
    assert json.loads(json.dumps(regenerated)) == published, cohort
    calendars = []
    additional_records = 0
    removed_records = 0
    arms = [scoring.read_cohort(directory, arm, COHORTS[cohort]) for arm in scoring.ARMS]
    for before, after in zip(*arms, strict=True):
        rows, additional, removed = season_rows(before, after)
        calendars.append(rows)
        additional_records += additional
        removed_records += removed
    verify_totals(calendars, published)
    result = {}
    for band, included in (("all", (1, 2, 3, 4)), ("lowest", (1,))):
        grouped = {}
        for role in (*TRADE_GROUPS, "total"):
            samples = []
            for season in calendars:
                totals = Counter()
                for quartile, observed, row in season:
                    if quartile in included and (role == "total" or role == observed):
                        totals.update(row)
                samples.append(totals)
            grouped[role] = aggregate(samples)
        overall = grouped["total"]
        for key in ("teamSeasons", "gamesFromWeek8", "beforePointsFromWeek8", "afterPointsFromWeek8",
                    "beforeBelow200", "afterBelow200", "beforeBelow236", "afterBelow236"):
            assert sum(grouped[role].get(key, 0) for role in TRADE_GROUPS) == overall.get(key, 0), key
        result[band] = grouped
    return {"additionalObservedRecords": additional_records, "removedObservedRecords": removed_records, **result}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("raw_report_directory", type=Path)
    parser.add_argument("--reference", type=Path, default=Path(__file__).with_name("trade-batch-scoring.json"))
    args = parser.parse_args()
    baseline = json.loads(args.reference.read_text())
    result = {cohort: compare_cohort(args.raw_report_directory, cohort, baseline[cohort]) for cohort in COHORTS}
    print(json.dumps(result, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
