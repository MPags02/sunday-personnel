"""Compare the game's fourth-year QB career audit with complete NFL draft cohorts."""
import argparse
import csv
import io
from pathlib import Path
import tempfile
import urllib.request

RELEASES = "https://github.com/nflverse/nflverse-data/releases/download"
FIRST_DRAFT = 1999
LAST_DRAFT = 2020


def rows(cache, collection, filename):
    path = cache / filename
    if not path.exists():
        with urllib.request.urlopen(f"{RELEASES}/{collection}/{filename}", timeout=60) as response:
            data = response.read()
        path.write_bytes(data)
    return list(csv.DictReader(io.StringIO(path.read_text(encoding="utf-8-sig"))))


def benchmark(cache):
    cache.mkdir(parents=True, exist_ok=True)
    drafted = rows(cache, "draft_picks", "draft_picks.csv")
    players = rows(cache, "players", "players.csv")
    ids = {p["pfr_id"]: p["gsis_id"] for p in players if p["pfr_id"] and p["gsis_id"]}
    season_stats = {}
    for season in range(FIRST_DRAFT + 3, LAST_DRAFT + 6):
        records = rows(cache, "stats_player", f"stats_player_reg_{season}.csv")
        for row in records:
            if row["season_type"] != "REG" or int(row["season"]) != season:
                raise ValueError(f"Unexpected season in {season} regular-season file")
            key = (row["player_id"], season)
            if key in season_stats:
                raise ValueError(f"Duplicate season total for {key}")
            season_stats[key] = (int(float(row["attempts"] or 0)), int(float(row["passing_yards"] or 0)))

    cohort = {}
    for pick in drafted:
        first = int(pick["season"])
        if pick["position"] != "QB" or not FIRST_DRAFT <= first <= LAST_DRAFT:
            continue
        player = pick["gsis_id"] or ids.get(pick["pfr_player_id"])
        production = [season_stats.get((player, first + offset), (0, 0)) for offset in (3, 4, 5)]
        if production[0][1] >= 4000:
            cohort[player] = (pick["pfr_player_name"], first, production)

    # Cross-check from the other direction so an unlinked draft entry cannot silently omit a qualifier.
    draft_years = {p["gsis_id"]: int(p["draft_year"]) for p in players
                   if p["gsis_id"] and p["draft_round"] and p["draft_year"] and p["position"] == "QB"}
    reverse = {player for (player, season), (_, yards) in season_stats.items()
               if yards >= 4000 and FIRST_DRAFT <= season - 3 <= LAST_DRAFT and draft_years.get(player) == season - 3}
    if reverse != set(cohort):
        raise ValueError("Player and draft identifiers disagree on the qualifying quarterbacks")
    return sorted(cohort.values(), key=lambda item: (item[1], item[0]))


def report(cohort):
    print("Draft, quarterback, fourth-year passing yards, fifth-year attempts, sixth-year attempts")
    for name, first, seasons in cohort:
        print(f"{first}, {name}, {seasons[0][1]}, {seasons[1][0]}, {seasons[2][0]}")
    fifth = sum(seasons[1][0] == 0 for _, _, seasons in cohort)
    both = sum(seasons[1][0] == 0 and seasons[2][0] == 0 for _, _, seasons in cohort)
    print(f"{len(cohort)} qualifying quarterbacks. {fifth} without a fifth-year attempt. "
          f"{both} without an attempt in either following season.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path, help="Keep the NFL data files here for later comparisons")
    args = parser.parse_args()
    if args.cache:
        report(benchmark(args.cache))
    else:
        with tempfile.TemporaryDirectory() as directory:
            report(benchmark(Path(directory)))
