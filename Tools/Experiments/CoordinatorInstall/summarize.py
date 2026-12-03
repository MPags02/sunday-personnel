#!/usr/bin/env python3
import csv
import json
from collections import defaultdict
from dataclasses import dataclass
from pathlib import Path
from statistics import mean
from sys import argv


@dataclass(frozen=True)
class Result:
    familiarity: float
    points_for: int
    points_against: int

    @property
    def margin(self):
        return self.points_for - self.points_against


COMPARISONS = {
    "teaching_90_vs_50_new": ("new-90", "new-50"),
    "teaching_70_vs_50_new": ("new-70", "new-50"),
    "fully_installed_vs_new_at_70": ("installed-50", "new-70"),
    "teaching_90_vs_50_installed": ("installed-90", "installed-50"),
    "adaptation_90_vs_50_installed": ("adaptation-90", "adaptation-50"),
}


def read_pairs(paths):
    trials = {trial for pair in COMPARISONS.values() for trial in pair}
    games = defaultdict(dict)
    calendars = defaultdict(lambda: defaultdict(lambda: defaultdict(set)))
    for path in paths:
        with path.open(newline="", encoding="utf-8") as report:
            for row in csv.DictReader(report):
                key = (row["calendar"], int(row["club"]), int(row["week"]), int(row["draw"]))
                trial = row["trial"]
                if trial in games[key]:
                    raise ValueError(f"duplicate trial {trial} for {key}")
                games[key][trial] = Result(float(row["familiarity"]), int(row["pointsFor"]), int(row["pointsAgainst"]))
    if not games:
        raise ValueError("no replay data")
    for key, results in games.items():
        calendar, club, week, draw = key
        if results.keys() != trials:
            raise ValueError(f"incomplete or unrecognized trials for {key}")
        if results["installed-50"] != results["installed-90"]:
            raise ValueError(f"teaching changed a fully familiar defense for {key}")
        calendars[calendar][club][week].add(draw)
    for calendar, clubs in calendars.items():
        if len(clubs) != 31:
            raise ValueError(f"incomplete set of rival clubs for {calendar}")
        draw_count = max(len(draws) for weeks in clubs.values() for draws in weeks.values())
        expected_draws = set(range(draw_count))
        for club, weeks in clubs.items():
            if len(weeks) != 17 or any(draws != expected_draws for draws in weeks.values()):
                raise ValueError(f"incomplete schedule or draw count for {calendar}, club {club}")
    return games


def differences(games, target, control):
    return {
        "paired_games": len(games),
        "margin_per_game": mean(game[target].margin - game[control].margin for game in games),
        "points_against_per_game": mean(
            game[target].points_against - game[control].points_against for game in games
        ),
        "mean_familiarity": mean(game[target].familiarity - game[control].familiarity for game in games),
    }


def summarize(games):
    calendars = defaultdict(list)
    for (calendar, _, _, _), results in games.items():
        calendars[calendar].append(results)
    return {
        name: {
            "all": differences(list(games.values()), *trials),
            "calendars": {
                calendar: differences(results, *trials) for calendar, results in sorted(calendars.items())
            },
        }
        for name, trials in COMPARISONS.items()
    }


if __name__ == "__main__":
    if len(argv) < 2:
        raise SystemExit("usage: summarize.py RUN.csv [...] > report.json")
    print(json.dumps(summarize(read_pairs(map(Path, argv[1:]))), indent=2))
