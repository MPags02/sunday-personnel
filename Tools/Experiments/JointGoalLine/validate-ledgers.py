"""Check that the two observations cover the same regulation fixtures and scores."""
from collections import Counter
import json
from pathlib import Path
import sys


def load(path):
    with path.open() as lines:
        return [json.loads(line) for line in lines]


def main():
    root = Path(sys.argv[1])
    seasons = load(root / "seasons.jsonl")
    games = load(root / "games.jsonl")
    seeds = (386021, 386047, 386073, 386091)
    expected = [(seed, season) for seed in seeds for season in range(1, 5)]
    if [(row["seed"], row["season"]) for row in seasons] != expected:
        raise ValueError("The rushing ledger does not cover all 16 ordered seasons")
    fixtures = {(row["seed"], row["season"], row["fixture"]) for row in games}
    if len(fixtures) != len(games):
        raise ValueError("The fourth-down ledger repeats a fixture")
    counts = Counter()
    points = Counter()
    for row in games:
        cohort = row["seed"], row["season"]
        counts[cohort] += 1
        points[cohort] += row["points"]
    if counts != {key: 272 for key in expected}:
        raise ValueError("The fourth-down ledger does not cover every regular-season game")
    for row in seasons:
        key = row["seed"], row["season"]
        if row["report"]["games"] != counts[key] or row["report"]["points"] != points[key]:
            raise ValueError(f"The observers disagree on games and points in {key}")


if __name__ == "__main__":
    main()
