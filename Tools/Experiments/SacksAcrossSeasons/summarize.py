"""Summarize complete calendar cohorts and match each later season to its opener."""

import argparse
from collections import defaultdict
import json
from pathlib import Path
from statistics import fmean


ROLES = ("passers", "blockers", "rushers")
ATTRIBUTES = ("age", "power", "speed", "technique", "awareness")


def average_talent(rows, exposure, missing=None):
    count = sum(row[exposure] - (row[missing] if missing else 0) for row in rows)
    if count <= 0:
        raise ValueError("Each role needs observed ratings.")
    return {name: sum(row["talent"][name] for row in rows) / count for name in ATTRIBUTES}


def season_totals(clubs):
    attempts = sum(club["attempts"] for club in clubs)
    sacks = sum(club["sacksTaken"] for club in clubs)
    if attempts <= 0:
        raise ValueError("Expected passing attempts.")
    return {
        "attempts": attempts,
        "sacksTaken": sacks,
        "sacksCredited": sum(club["sacksCredited"] for club in clubs),
        "sackRate": sacks / (attempts + sacks),
    }


def summarize_roles(clubs):
    summary = {}
    for role in ROLES:
        opening = [club["openingStarters"][role] for club in clubs]
        usage = [club["usage"][role] for club in clubs]
        snaps = sum(row["snaps"] for row in usage)
        summary[role] = {
            "openingStarterMean": average_talent(opening, "players"),
            "exposureWeightedMean": average_talent(usage, "snaps", "unidentifiedSnaps"),
            "snaps": snaps,
            "unidentifiedSnaps": sum(row["unidentifiedSnaps"] for row in usage),
            "openingStarterShare": sum(row["starterSnaps"] for row in usage) / snaps,
            "meanTopPlayerShare": fmean(row["mostUsedSnaps"] / row["snaps"] for row in usage),
            "meanPlayersPerClub": fmean(row["distinctPlayers"] for row in usage),
        }
    return summary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("revision")
    parser.add_argument("seasons", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    calendars = defaultdict(dict)
    with args.seasons.open() as source:
        for line in source:
            row = json.loads(line)
            seed, index = row["seed"], row["index"]
            ids = sorted(club["club"] for club in row["clubs"])
            if ids != list(range(32)) or row["games"] != 272 or index in calendars[seed]:
                raise ValueError(f"Duplicate or incomplete calendar {seed}, season {index}.")
            calendars[seed][index] = row
    if not calendars:
        raise ValueError("At least one complete calendar is required.")
    seasons = sorted(next(iter(calendars.values())))
    if seasons != list(range(1, len(seasons) + 1)):
        raise ValueError("Seasons must begin at the opening calendar and proceed consecutively.")
    for seed, rows in calendars.items():
        if set(rows) != set(seasons) or any(rows[index]["year"] != rows[1]["year"] + index - 1 for index in seasons):
            raise ValueError(f"Incomplete season alignment for seed {seed}.")

    opening = {seed: season_totals(rows[1]["clubs"])["sackRate"] for seed, rows in calendars.items()}
    report = {"engineRevision": args.revision, "seeds": sorted(calendars), "seasons": {}}
    for index in seasons:
        clubs = [club for rows in calendars.values() for club in rows[index]["clubs"]]
        totals = season_totals(clubs)
        rates = {seed: season_totals(rows[index]["clubs"])["sackRate"] for seed, rows in calendars.items()}
        totals.update({
            "clubSeasons": len(clubs),
            "roles": summarize_roles(clubs),
            "sackRateBySeed": rates,
            "meanPairedChangeFromOpening": fmean(rates[seed] - opening[seed] for seed in rates),
        })
        report["seasons"][index] = totals
    args.output.write_text(json.dumps(report, indent=2, sort_keys=True) + "\n")


if __name__ == "__main__":
    main()
