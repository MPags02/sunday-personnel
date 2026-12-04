"""Reconcile first funded spring bids, signing order, and unsigned backs."""

import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path
from statistics import median


def describe(offers):
    if not offers:
        return {}
    keys = ("annual", "depth", "grade", "role", "score")
    result = {key: median(offer[key] for offer in offers) for key in keys}
    result["appealToAsk"] = median(offer["appeal"] / offer["agentAsk"] for offer in offers)
    return result


def opening_punter_demand(targets, opening_signings, first_purchase):
    winners = {signing["player"]: signing["club"] for signing in opening_signings}
    demand = []
    for player, bidders in sorted(targets.items()):
        winner = winners.get(player)
        demand.append({
            "player": player,
            "clubFirstBids": len(bidders),
            "vacantStartingJobs": sum(job["punterOpen"] for job in bidders),
            "medianProjectedGrade": median(job["first"]["grade"] for job in bidders),
            "medianAnnualOffer": median(job["first"]["annual"] for job in bidders),
            "openingRoundSigningClub": winner,
            "openingRoundWinnerAmongFirstBidders": any(job["club"] == winner for job in bidders),
            "openingRoundWasWinnersFirstSigning": winner is not None and first_purchase[winner]["player"] == player,
        })
    return demand


def summarize(calendars):
    first_signings, players_left = Counter(), Counter()
    opening_searches = Counter()
    punter_bids, paired_punters, paired_backs = [], [], []
    free_punter_jobs = 0
    round_bids = defaultdict(Counter)
    punter_demand_by_seed = {}
    for seed, rounds in sorted(calendars.items()):
        if set(rounds) != set(range(1, 7)):
            raise ValueError(f"Seed {seed} requires all six spring rounds.")
        first_purchase = {}
        opening_punter_targets = defaultdict(list)
        first_round = rounds[1]
        gm = first_round.get("gm")
        free_punter_jobs += sum(job["punterOpen"] for job in first_round["bids"] if job["club"] != gm)
        for row in (rounds[index] for index in range(1, 7)):
            for job in row["bids"]:
                if job["club"] == row.get("gm"):
                    continue
                if row["round"] == 1 and "plannedPosition" in job:
                    opening_searches[job["plannedPosition"]] += 1
                first = job.get("first")
                if first is None:
                    round_bids[row["round"]]["noBid"] += 1
                    continue
                round_bids[row["round"]][first["position"]] += 1
                if row["round"] != 1 or first["position"] != "P":
                    continue
                punter_bids.append(first)
                opening_punter_targets[first["player"]].append(job)
                players_left["punterFirstWithStarterInPlace"] += not job["punterOpen"]
                if "back" in job:
                    paired_punters.append(first)
                    paired_backs.append(job["back"])
            for signing in row["signings"]:
                first_purchase.setdefault(signing["club"], signing)
            unsigned = set(row["productiveBacksStillUnsigned"])
            started = set(row["productiveBacksAtStart"])
            signed = {signing["player"] for signing in row["signings"]}
            if started - signed != unsigned:
                raise ValueError(f"Unreconciled productive backs for seed {seed}, round {row['round']}.")
            if row["round"] < 6 and unsigned != set(rounds[row["round"] + 1]["productiveBacksAtStart"]):
                raise ValueError(f"Round {row['round']} does not carry unsigned backs forward for seed {seed}.")
        players_left["productiveBacksAtFirstBid"] += len(first_round["productiveBacksAtStart"])
        players_left["productiveBacksAtEnd"] += len(rounds[6]["productiveBacksStillUnsigned"])
        players_left["productiveBacksFirstBid"] += sum(
            job.get("first", {}).get("position") == "RB" and job["first"]["rushYards"] >= 1000
            for job in first_round["bids"]
        )
        players_left["productiveBacksFirstSigning"] += sum(
            signing["position"] == "RB" and signing["rushYards"] >= 1000 for signing in first_purchase.values()
        )
        first_signings.update(signing["position"] for signing in first_purchase.values())
        first_signings["noSigning"] += 32 - (gm is not None) - len(first_purchase)
        punter_demand_by_seed[seed] = opening_punter_demand(
            opening_punter_targets, first_round["signings"], first_purchase
        )
    report = {
        "seeds": sorted(calendars),
        "firstRoundClubJobs": dict(round_bids[1]),
        "firstSpringSignings": first_signings,
        "firstBidsByRound": round_bids,
        "punterStartingVacanciesAtOpening": free_punter_jobs,
        "openingPunterBidMedian": describe(punter_bids),
        "openingPunterDemandBySeed": punter_demand_by_seed,
        "openingPairCount": len(paired_backs),
        "pairedPunterBidMedian": describe(paired_punters),
        "pairedRunningBackBidMedian": describe(paired_backs),
        "observations": players_left,
    }
    if opening_searches:
        if sum(opening_searches.values()) != sum(round_bids[1].values()):
            raise ValueError("Planned searches were recorded for only part of the opening round sample.")
        report["openingPlannedSearches"] = dict(opening_searches)
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("revision")
    parser.add_argument("rounds", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    calendars = defaultdict(dict)
    with args.rounds.open() as stream:
        for line in stream:
            row = json.loads(line)
            seed, round_number = row["seed"], row["round"]
            clubs = [job["club"] for job in row["bids"]]
            if sorted(clubs) != list(range(32)) or round_number in calendars[seed]:
                raise ValueError(f"Duplicate round or incomplete clubs for seed {seed}, round {round_number}.")
            calendars[seed][round_number] = row
    if not calendars:
        raise ValueError("At least one spring is required.")
    report = dict(summarize(calendars), engineRevision=args.revision)
    args.output.write_text(json.dumps(report, indent=2, sort_keys=True) + "\n")


if __name__ == "__main__":
    main()
