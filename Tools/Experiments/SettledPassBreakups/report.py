import json
import statistics
import sys
from collections import Counter
from pathlib import Path

SEEDS = (30601, 30602, 30603, 30611, 30612, 30613)
AGES = (1, 2, 3, 4)
DEPTHS = ("behind", "short", "intermediate", "deep")


def check(condition, context):
    if not condition:
        raise ValueError(context)


def load(root):
    seasons = []
    for seed in SEEDS:
        filename = root / f"settled-breakups-{seed}.jsonl"
        rows = [json.loads(line) for line in filename.read_text().splitlines()]
        check(tuple(row["age"] for row in rows) == AGES, f"Unexpected ages for seed {seed}")
        for row in rows:
            calendar = row["calendar"]
            clubs = row["clubs"]
            context = f"seed {seed}, age {row['age']}"
            check(calendar["seed"] == seed, f"Wrong seed in {context}")
            fixtures = calendar["fixtures"]
            check(len(fixtures) == calendar["games"] == 272, f"Missing game in {context}")
            check(len({fixture[0] for fixture in fixtures}) == 272, f"Repeated fixture in {context}")
            check(all(1 <= fixture[1] <= 18 and fixture[2] != fixture[3] for fixture in fixtures),
                  f"Bad regular-season fixture in {context}")
            games_by_club = Counter(str(club) for fixture in fixtures for club in fixture[2:])
            check(len(clubs) == 32 and clubs.keys() == games_by_club.keys()
                  and set(games_by_club.values()) == {17}, f"Bad club schedule in {context}")
            check(len(calendar["rosters"]) == 32
                  and {str(roster[0]) for roster in calendar["rosters"]} == clubs.keys(),
                  f"Missing opening roster in {context}")

            breakups = calendar["creditedIncompletions"] + calendar["tippedInterceptions"]
            check(sum(credit["breakups"] for credit in clubs.values()) == breakups,
                  f"Club breakup split mismatch in {context}")
            check(sum(credit["interceptions"] for credit in clubs.values()) == calendar["interceptions"],
                  f"Club interception split mismatch in {context}")
            check(sum(calendar["breakupsByPosition"].values()) == breakups,
                  f"Position split mismatch in {context}")
            check(sum(calendar["breakupsByContact"].values()) == calendar["creditedIncompletions"],
                  f"Contact split mismatch in {context}")
            check(calendar["defendedPlays"] == calendar["creditedIncompletions"] + calendar["interceptions"],
                  f"Distinct defended-play mismatch in {context}")
            check(0 <= calendar["creditedIncompletions"] <= calendar["incompletions"],
                  f"Credited incompletion mismatch in {context}")
            for band, count in calendar["breakupsByDepth"].items():
                check(band in DEPTHS and count <= calendar["incompletionsByDepth"].get(band, 0),
                      f"Depth mismatch for {band} in {context}")
        seasons.extend(rows)
    return seasons


def summarize(seasons):
    calendars = [row["calendar"] for row in seasons]
    team_games = 2 * sum(calendar["games"] for calendar in calendars)
    incompletions = sum(calendar["incompletions"] for calendar in calendars)
    credited = sum(calendar["creditedIncompletions"] for calendar in calendars)
    picks = sum(calendar["interceptions"] for calendar in calendars)
    tips = sum(calendar["tippedInterceptions"] for calendar in calendars)
    club_breakups = [credit["breakups"] for row in seasons for credit in row["clubs"].values()]
    ninetieths = statistics.quantiles(club_breakups, n=10, method="inclusive")
    return {
        "seasons": len(calendars), "games": team_games // 2,
        "all_credits_per_team_game": (credited + tips + picks) / team_games,
        "defended_plays_per_team_game": (credited + picks) / team_games,
        "credited_share": credited / incompletions,
        "breakups_per_team_game": (credited + tips) / team_games,
        "club_mean": statistics.mean(club_breakups),
        "club_p10": ninetieths[0], "club_median": statistics.median(club_breakups),
        "club_p90": ninetieths[8],
    }


def grouped(seasons, key):
    combined = Counter()
    for season in seasons:
        combined.update(season["calendar"][key])
    return combined


def main(root):
    seasons = load(root)
    first = [row for row in seasons if row["age"] == 1]
    settled = [row for row in seasons if row["age"] > 1]
    bands = [("Age 1", first)] + [
        (f"Age {age}", [row for row in settled if row["age"] == age]) for age in AGES[1:]
    ] + [("Ages 2–4", settled)]

    print("# Pass-breakup credit across four career seasons\n")
    print("Published Settings `61fd5545` ran six careers through four complete regular seasons "
          "using the normal career simulation and a consistent GM policy. The observer reconciled "
          "credited players across snap evidence, film, gamebooks, official player lines and club splits. "
          "Age 1 provides a comparison under the same career simulation. Ages 2–4 include the resulting "
          "roster changes and are the settled sample.\n")
    print("| Career age | Seasons | Games | All credits/team-game | Defended plays/team-game | "
          "Credited incompletions | Breakups/team-game | Mean breakups/club-season |")
    print("| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
    for label, rows in bands:
        m = summarize(rows)
        print(f"| {label} | {m['seasons']} | {m['games']:,} | {m['all_credits_per_team_game']:.3f} | "
              f"{m['defended_plays_per_team_game']:.3f} | {m['credited_share']:.2%} | "
              f"{m['breakups_per_team_game']:.3f} | {m['club_mean']:.1f} |")
    print("| #378 NFL comparison | | | 4.1 | | 30% | | ~70 |")
    print("\nThe gamebook awards two player credits when one defender tips a pass and another "
          "intercepts it. The Box Score counts that snap once.\n")

    print("| Career age | Club-season P10 | Median | P90 |")
    print("| --- | ---: | ---: | ---: |")
    for label, rows in (bands[0], bands[-1]):
        m = summarize(rows)
        print(f"| {label} | {m['club_p10']:.1f} | {m['club_median']:.1f} | {m['club_p90']:.1f} |")

    first_positions, settled_positions = (grouped(rows, "breakupsByPosition") for rows in (first, settled))
    print("\n| Defender position | Age 1 breakups and share | Ages 2–4 breakups and share |")
    print("| --- | ---: | ---: |")
    for position in sorted(first_positions.keys() | settled_positions.keys()):
        rates = [f"{counts[position]:,} ({counts[position] / counts.total():.1%})"
                 for counts in (first_positions, settled_positions)]
        print(f"| {position} | {' | '.join(rates)} |")

    print("\n| Named-target depth | Age 1 credited incompletions | Ages 2–4 credited incompletions |")
    print("| --- | ---: | ---: |")
    depth_counts = [(grouped(rows, "breakupsByDepth"), grouped(rows, "incompletionsByDepth"))
                    for rows in (first, settled)]
    for depth in DEPTHS:
        rates = [f"{credits[depth]:,} / {misses[depth]:,} ({credits[depth] / misses[depth]:.1%})"
                 if misses[depth] else "—" for credits, misses in depth_counts]
        print(f"| {depth} | {' | '.join(rates)} |")

    print("\n| Seed | Age 1 mean breakups/club-season | Ages 2–4 mean breakups/club-season |")
    print("| --- | ---: | ---: |")
    for seed in SEEDS:
        means = [summarize([row for row in rows if row["calendar"]["seed"] == seed])["club_mean"]
                 for rows in (first, settled)]
        print(f"| {seed} | {means[0]:.1f} | {means[1]:.1f} |")


if __name__ == "__main__":
    main(Path(sys.argv[1]))
