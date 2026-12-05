"""Measure pooled passer spread and persistence across adjacent qualified seasons."""
import argparse
from collections import defaultdict
import json
from pathlib import Path
from statistics import correlation, mean, stdev
from tempfile import TemporaryDirectory

from compare_nfl_quarterback_careers import rows
from compare import any_a, numeric, SEASONS, SEEDS

MIN_ATTEMPTS = 200


def record(attempts, completions, yards, touchdowns, interceptions, sacks, sack_loss, clubs):
    def rating_part(numerator, scale, offset=0):
        return min(2.375, max(0, numerator / attempts * scale + offset))

    rating = sum((rating_part(completions, 5, -1.5), rating_part(yards, 0.25, -0.75),
                  rating_part(touchdowns, 20), rating_part(interceptions, -25, 2.375))) * 100 / 6
    return {"completion_pct": 100 * completions / attempts,
            "any_a": any_a(attempts, yards, touchdowns, interceptions, sacks, sack_loss),
            "sack_pct": 100 * sacks / (attempts + sacks),
            "rating": rating,
            "clubs": clubs}


def summarize(records, dispersion_years):
    season_rows = defaultdict(list)
    pairs = defaultdict(list)
    for (seed, player, year), last in records.items():
        if (seed, year) in dispersion_years:
            season_rows[seed, year].append(last)
        next_year = records.get((seed, player, year + 1))
        if next_year is None:
            continue
        observation = last["any_a"], next_year["any_a"]
        pairs["all"].append(observation)
        if len(last["clubs"]) == len(next_year["clubs"]) == 1:
            status = "same_club" if last["clubs"] == next_year["clubs"] else "new_club"
        else:
            status = "unknown_or_multiple_clubs"
        pairs[status].append(observation)

    qualified = [row for cohort in season_rows.values() for row in cohort]
    metrics = ("completion_pct", "sack_pct", "any_a", "rating")
    return {
        "qualifiers": len(qualified),
        "league_seasons": len(season_rows),
        "pooled_sd": {metric: round(stdev(row[metric] for row in qualified), 4) for metric in metrics},
        "mean_within_season_sd": {
            metric: round(mean(stdev(row[metric] for row in cohort)
                               for cohort in season_rows.values()), 4)
            for metric in metrics
        },
        "rating_100_per_season": round(sum(row["rating"] >= 100 for row in qualified) / len(season_rows), 4),
        "carryover": {group: {"pairs": len(group_pairs),
                              "correlation": round(correlation(*zip(*group_pairs)), 4) if len(group_pairs) >= 3 else None}
                      for group, group_pairs in sorted(pairs.items())},
    }


def engine(paths):
    seasons, eligible, records = set(), set(), {}
    for path in paths:
        for line in path.read_text().splitlines():
            season = json.loads(line)
            seed, year, offset = season["seed"], season["year"], season["offset"]
            if season["games"] != 272 or (seed, offset) in seasons:
                raise ValueError(f"Repeated or incomplete season {seed} {offset}")
            seasons.add((seed, offset))
            if offset:
                eligible.add((seed, year))
            for row in season["passers"]:
                if row["attempts"] < MIN_ATTEMPTS:
                    continue
                key = seed, row["id"], year
                if key in records:
                    raise ValueError(f"Repeated qualifying passer {key}")
                records[key] = record(row["attempts"], row["completions"], row["passingYards"],
                                      row["passingTD"], row["interceptions"], row["sacks"],
                                      row["sackYards"], row["clubs"])
    if seasons != {(seed, offset) for seed in SEEDS for offset in range(SEASONS)}:
        raise ValueError("The replay needs every expected engine seed and season")
    return summarize(records, eligible)


def nfl(cache):
    records = {}
    for year in range(2001, 2025):
        for row in rows(cache, "stats_player", f"stats_player_reg_{year}.csv"):
            if int(row["season"]) != year or row["season_type"] != "REG":
                raise ValueError(f"Wrong season in {year} regular-season stats")
            attempts = numeric(row["attempts"])
            if attempts < MIN_ATTEMPTS:
                continue
            key = 0, row["player_id"], year
            sack_loss = -numeric(row["sack_yards_lost"])
            if key in records or sack_loss < 0:
                raise ValueError(f"Repeated player or unexpected sack yardage {key}")
            clubs = row.get("team") or row.get("recent_team") or ""
            records[key] = record(attempts, numeric(row["completions"]), numeric(row["passing_yards"]),
                                  numeric(row["passing_tds"]), numeric(row["passing_interceptions"]),
                                  numeric(row["sacks_suffered"]), sack_loss, clubs.split(",") if clubs else [])
    return {
        "2001–24": summarize(records, {(0, year) for year in range(2001, 2025)}),
        "2011–19": summarize({key: value for key, value in records.items() if 2011 <= key[2] <= 2019},
                             {(0, year) for year in range(2011, 2020)}),
        "2011–24": summarize({key: value for key, value in records.items() if key[2] >= 2011},
                             {(0, year) for year in range(2011, 2025)}),
        "2021–24": summarize({key: value for key, value in records.items() if key[2] >= 2021},
                             {(0, year) for year in range(2021, 2025)}),
    }


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("engine_files", nargs="*", type=Path)
    args = cli.parse_args()
    if args.engine_files:
        report = engine(args.engine_files)
    else:
        with TemporaryDirectory(prefix="personnel-passer-totals-") as folder:
            report = nfl(Path(folder))
    print(json.dumps(report, indent=2, ensure_ascii=False, sort_keys=True))
