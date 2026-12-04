"""Compare a duel candidate with its control across matched regular seasons."""

import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
from statistics import fmean, quantiles


COHORTS = {"development": (32601, 32602, 32603), "heldOut": (32611, 32612, 32613)}
CLUBS = set(range(32))
GAMES = 272


def spread(rates):
    deciles = quantiles(rates, n=10, method="inclusive")
    return deciles[-1] - deciles[0]


def check_season(season):
    schedule = season["schedule"]
    appearances = Counter(club for fixture in schedule for club in (fixture["home"], fixture["away"]))
    if len(schedule) != GAMES or len({fixture["fixture"] for fixture in schedule}) != GAMES:
        raise ValueError("Each season needs 272 unique played fixtures.")
    if appearances != dict.fromkeys(CLUBS, 17) or any(
        fixture["home"] == fixture["away"] or not 1 <= fixture["week"] <= 18 for fixture in schedule
    ):
        raise ValueError("The fixture list must give every club 17 regular-season games.")

    clubs = season["clubs"]
    if len(clubs) != len(CLUBS) or {club["club"] for club in clubs} != CLUBS:
        raise ValueError("Every season must include all 32 clubs.")
    if any(club["attempts"] <= 0 or club["attemptsFaced"] <= 0 for club in clubs):
        raise ValueError("Every club must have played pass attempts on both sides of the ball.")
    if any(club["sacksMade"] != club["sacksCredited"] or min(club["sacksMade"], club["sacksTaken"]) < 0 for club in clubs):
        raise ValueError("Sacks must reconcile to the individual credits.")
    for offense, defense in (("attempts", "attemptsFaced"), ("sacksTaken", "sacksMade")):
        if sum(club[offense] for club in clubs) != sum(club[defense] for club in clubs):
            raise ValueError(f"League totals do not reconcile for {offense} and {defense}.")


def metrics(season):
    clubs = season["clubs"]
    sacks = sum(club["sacksTaken"] for club in clubs)
    attempts = sum(club["attempts"] for club in clubs)
    allowed = [club["sacksTaken"] / (club["attempts"] + club["sacksTaken"]) for club in clubs]
    made = [club["sacksMade"] / (club["attemptsFaced"] + club["sacksMade"]) for club in clubs]
    return {
        "sackRate": sacks / (attempts + sacks),
        "pointsPerClubGame": sum(club["points"] for club in clubs) / (GAMES * 2),
        "offenseSackSpread": spread(allowed),
        "defenseSackSpread": spread(made),
        "minimumClubSacksAllowed": min(club["sacksTaken"] for club in clubs),
        "maximumClubSacksAllowed": max(club["sacksTaken"] for club in clubs),
    }


def read_seasons(path):
    source = path.read_bytes()
    seasons = {}
    for line in source.splitlines():
        season = json.loads(line)
        seed = season["seed"]
        if seed in seasons or season["index"] != 1 or season["games"] != GAMES:
            raise ValueError(f"{path.name} must contain one complete opening season per seed.")
        check_season(season)
        seasons[seed] = season
    if set(seasons) != {seed for seeds in COHORTS.values() for seed in seeds}:
        raise ValueError(f"{path.name} must include all development and independent seeds.")
    return seasons, hashlib.sha256(source).hexdigest()


def openings(season):
    return {
        club["club"]: (club["openingOffense"], club["openingDefense"], club["openingStarterIDs"], club["openingStarters"])
        for club in season["clubs"]
    }


def compare(control, candidate):
    comparisons = {}
    for seed, original in control.items():
        trial = candidate[seed]
        identity = ("schedule", "year", "gm")
        if any(original[key] != trial[key] for key in identity) or openings(original) != openings(trial):
            raise ValueError(f"Seed {seed} must preserve the opening season, schedule and lineups.")
        before, after = metrics(original), metrics(trial)
        comparisons[seed] = {
            "control": before,
            "candidate": after,
            "change": {metric: after[metric] - original_value for metric, original_value in before.items()},
        }
    cohorts = {
        cohort: {metric: fmean(comparisons[seed]["change"][metric] for seed in seeds)
                 for metric in comparisons[seeds[0]]["change"]}
        for cohort, seeds in COHORTS.items()
    }
    return {"bySeed": comparisons, "meanPairedChange": cohorts}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("control_revision")
    parser.add_argument("candidate_revision")
    parser.add_argument("control", type=Path)
    parser.add_argument("candidate", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    control, control_hash = read_seasons(args.control)
    candidate, candidate_hash = read_seasons(args.candidate)
    result = {
        "controlRevision": args.control_revision,
        "candidateRevision": args.candidate_revision,
        "sourceSHA256": {"control": control_hash, "candidate": candidate_hash},
        **compare(control, candidate),
    }
    args.output.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")


if __name__ == "__main__":
    main()
