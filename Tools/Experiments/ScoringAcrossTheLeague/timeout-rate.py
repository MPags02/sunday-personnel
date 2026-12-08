"""Reconcile actual timeout film with the pinned full-season scoring ledgers."""

from collections import Counter
import json
from pathlib import Path
from random import Random
from statistics import mean
import sys


ARMS = ("before", "after")
COHORTS = ("matched", "heldout")
COACH_GROUPS = ("All", "Below 60", "60 to 79", "80 and up")
FIELDS = ("playClock", "other", "otherLate")


def data(directory, arm, shard):
    rows = json.loads((directory / f"{arm}-{shard}.json").read_text())
    if len(rows) != 12 or len({row["seed"] for row in rows}) != 12:
        raise ValueError(f"Expected 12 distinct calendars for {arm}/{shard}")
    return rows


def timeout_totals(season):
    fixtures = {game["fixture"]: (game["home"], game["away"]) for game in season["schedule"]}
    rows = season["timeouts"]
    if len(fixtures) != 272 or len(rows) != 272 or {row["fixture"] for row in rows} != fixtures.keys():
        raise ValueError("The timeout chart and regular-season schedule differ")
    totals = {group: Counter() for group in COACH_GROUPS}
    for row in rows:
        clubs = [row["home"], row["away"]]
        if tuple(club["id"] for club in clubs) != fixtures[row["fixture"]]:
            raise ValueError("The timeout chart lists the wrong clubs")
        for club in clubs:
            grade = club["management"]
            if not (0 <= grade <= 1 and 0 <= club["playClock"] <= 6
                    and 0 <= club["otherLate"] <= club["other"]
                    and all(type(club[field]) is int for field in FIELDS)):
                raise ValueError("Invalid timeout or coach totals")
            group = "Below 60" if grade < 0.6 else "80 and up" if grade >= 0.8 else "60 to 79"
            result = {field: club[field] for field in FIELDS}
            result["games"] = 1
            totals["All"].update(result)
            totals[group].update(result)
    return totals


def collect(directory, cohort):
    totals = {arm: {group: Counter() for group in COACH_GROUPS} for arm in ARMS}
    deltas = []
    for part in ("first", "second"):
        shard = f"{cohort}-{part}"
        baseline = data(directory, "reference", shard)
        before, after = [data(directory, arm, shard) for arm in ARMS]
        for pinned, released, reduced in zip(baseline, before, after):
            if pinned != {key: value for key, value in released.items() if key != "timeouts"}:
                raise ValueError(f"The released engine changed a pinned calendar in {shard}")
            if released["seed"] != reduced["seed"]:
                raise ValueError(f"Unpaired calendars in {shard}")
            paired = []
            for arm, season in zip(ARMS, (released, reduced)):
                chart = timeout_totals(season)
                for group, counted in chart.items():
                    totals[arm][group].update(counted)
                paired.append(chart["All"]["playClock"] / chart["All"]["games"])
            deltas.append(paired[1] - paired[0])
    return totals, deltas


def report(directory):
    print("# A lower play-clock timeout rate on the current engine\n")
    print("The released arm reproduced every original field in 48 pinned calendars. Timeout rates count all "
          "26,112 club-games per arm. Later stoppages are other timeouts charged on plays starting in the last "
          "two minutes of the second or fourth quarter. Coach groups use the plan grade before each game.\n")
    print("| Cohort | Coach grade | Rate | Club-games | Play-clock timeouts per club-game | "
          "Other timeouts per club-game | Other late timeouts per club-game |")
    print("| --- | --- | --- | ---: | ---: | ---: | ---: |")
    changes = {}
    for cohort in COHORTS:
        totals, deltas = collect(directory, cohort)
        changes[cohort] = deltas
        for group in COACH_GROUPS:
            for arm, label in zip(ARMS, ("Released", "Half rate")):
                counts = totals[arm][group]
                games = counts["games"]
                rates = " | ".join(f"{counts[field] / games:.3f}" if games else "—" for field in FIELDS)
                print(f"| {cohort} | {group} | {label} | {games:,} | {rates} |")

    print("\n| Cohort | Paired change in play-clock timeouts per club-game [95% interval] |")
    print("| --- | ---: |")
    for cohort, deltas in changes.items():
        rng = Random(123)
        resampled = sorted(mean(rng.choices(deltas, k=len(deltas))) for _ in range(6000))
        print(f"| {cohort} | {mean(deltas):+.3f} [{resampled[150]:+.3f}, {resampled[5849]:+.3f}] |")


if __name__ == "__main__":
    report(Path(sys.argv[1]))
