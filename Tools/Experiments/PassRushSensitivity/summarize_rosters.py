"""Reconcile the opening-roster replay and report across-team spreads."""

import argparse
import hashlib
import json
from math import isclose, sqrt
from pathlib import Path
from statistics import fmean, quantiles


COHORTS = {"development": (32601, 32602, 32603), "heldOut": (32611, 32612, 32613)}
ATTACKS = ("Quick game", "Spread vertical")
SENSITIVITIES = (1, 1.5, 2)
COUNTS = ("plays", "earlyThreats", "pressures", "sacks", "interiorAssists")
CLUBS = 32


def team_spread(outcomes, key, excluded=None):
    rates = (row[key] / (row["plays"] - row.get(excluded, 0)) for row in outcomes)
    deciles = quantiles(rates, n=10, method="inclusive")
    return deciles[-1] - deciles[0]


def summarize_cell(cell, plays_per_club):
    offense, defense = cell["byOffense"], cell["byDefense"]
    scrambles_tracked = "protectionOffset" in cell
    counts = (*COUNTS, "scrambles") if scrambles_tracked else COUNTS
    for outcomes in (offense, defense):
        if len(outcomes) != CLUBS or any(row["plays"] != plays_per_club for row in outcomes):
            raise ValueError("Every club must play the same number of dropbacks against its 31 opponents.")
        for row in outcomes:
            if not 0 <= row["sacks"] <= row["pressures"] <= row["plays"]:
                raise ValueError("Sacks and pressures must reconcile with dropbacks.")
            if any(not 0 <= row[key] <= row["plays"] for key in ("earlyThreats", "interiorAssists")):
                raise ValueError("Early threats and interior assists must fit within dropbacks.")
            if scrambles_tracked:
                scrambles = row["scrambles"]
                if not (0 <= scrambles < row["plays"] and scrambles + row["sacks"] <= row["plays"]):
                    raise ValueError("Scrambles must leave a valid attempts-and-sacks denominator.")
    totals = {key: sum(row[key] for row in offense) for key in counts}
    if any(sum(row[key] for row in defense) != total for key, total in totals.items()):
        raise ValueError("The offensive and defensive counts must agree.")
    threat_time = sum(row["totalThreatTime"] for row in offense)
    if not isclose(threat_time, sum(row["totalThreatTime"] for row in defense)):
        raise ValueError("The offensive and defensive threat times must agree.")

    rates = {
        "earlyThreatRate": totals["earlyThreats"] / totals["plays"],
        "pressureRate": totals["pressures"] / totals["plays"],
        "sackRate": totals["sacks"] / totals["plays"],
        "meanThreatTime": threat_time / totals["plays"],
        "interiorAssistRate": totals["interiorAssists"] / totals["plays"],
        "offensePressureSpread": team_spread(offense, "pressures"),
        "offenseSackSpread": team_spread(offense, "sacks"),
        "defensePressureSpread": team_spread(defense, "pressures"),
        "defenseSackSpread": team_spread(defense, "sacks"),
    }
    if scrambles_tracked:
        rates.update(
            officialSackRate=totals["sacks"] / (totals["plays"] - totals["scrambles"]),
            offenseOfficialSackSpread=team_spread(offense, "sacks", excluded="scrambles"),
            defenseOfficialSackSpread=team_spread(defense, "sacks", excluded="scrambles"),
        )
    return rates


def summarize(report):
    leagues = {}
    rating_gaps = {}
    expected = {(attack, sensitivity) for attack in ATTACKS for sensitivity in SENSITIVITIES}
    plays_per_club = (CLUBS - 1) * report["drawsPerPair"]
    trial_offset = report.get("trialProtectionOffset", 0)
    for league in report["leagues"]:
        seed = league["seed"]
        for cell in league["cells"]:
            expected_offset = 0 if cell["sensitivity"] == 1 else trial_offset
            if cell.get("protectionOffset", 0) != expected_offset:
                raise ValueError("The offset must apply only to the trials.")
        arms = {(cell["attack"], cell["sensitivity"]): summarize_cell(cell, plays_per_club) for cell in league["cells"]}
        if seed in leagues or set(arms) != expected or len(league["cells"]) != len(expected):
            raise ValueError("Every seed needs a distinct complete set of six trials.")
        leagues[seed] = arms
        rating_gaps[seed] = {}
        for lane in ("edgeGaps", "interiorGaps"):
            counts = league[lane]
            if counts["samples"] != plays_per_club * CLUBS:
                raise ValueError("Every matched play needs one gap per lane.")
            mean = counts["gapSum"] / counts["samples"]
            spread = sqrt(max(0, counts["squaredGapSum"] / counts["samples"] - mean * mean))
            rating_gaps[seed][lane] = {"mean": mean, "standardDeviation": spread}
    if set(leagues) != {seed for cohort in COHORTS.values() for seed in cohort}:
        raise ValueError("The development and independent seeds must both be complete.")

    cohorts = {}
    for cohort, seeds in COHORTS.items():
        cells = {}
        for attack in ATTACKS:
            cells[attack] = {}
            for sensitivity in SENSITIVITIES:
                arm = attack, sensitivity
                rates = [leagues[seed][arm] for seed in seeds]
                baseline = [leagues[seed][attack, 1] for seed in seeds]
                cells[attack][sensitivity] = {
                    "mean": {key: fmean(row[key] for row in rates) for key in rates[0]},
                    "meanPairedChange": {
                        key: fmean(row[key] - reference[key] for row, reference in zip(rates, baseline))
                        for key in rates[0]
                    },
                }
        cohorts[cohort] = cells
    return {"ratingGapsBySeed": rating_gaps, "cohorts": cohorts, "playsPerClubAndTrial": plays_per_club}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("input", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    source = args.input.read_bytes()
    raw = json.loads(source)
    report = {
        "engineRevision": raw["engineRevision"],
        "sourceSHA256": hashlib.sha256(source).hexdigest(),
        **summarize(raw),
    }
    if "trialProtectionOffset" in raw:
        report["trialProtectionOffset"] = raw["trialProtectionOffset"]
    args.output.write_text(json.dumps(report, indent=2, sort_keys=True) + "\n")


if __name__ == "__main__":
    main()
