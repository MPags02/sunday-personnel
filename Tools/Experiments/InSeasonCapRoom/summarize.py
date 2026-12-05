"""Summarize in-season cap and roster constraints from matched career weeks."""

import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path
from statistics import median


def fits(offer, field, room):
    return field in offer and room in offer and offer[field] <= offer[room]


def upgrade_funding(rivals, path, shortfalls):
    outcomes = Counter()
    for offer in rivals:
        quote = offer.get(path)
        if quote is None:
            continue
        price_fits = fits(quote, "requiredAnnual", "clubAnnualValue")
        cap_fits = fits(quote, "bookedSalary", "signingRoom")
        outcomes[price_fits, cap_fits] += 1
        if price_fits and not cap_fits:
            shortfalls[path].append(quote["bookedSalary"] - quote["signingRoom"])
    return outcomes


def collect(row, counts, annual_asks, positions, shortfalls, isolated_upgrade_cases):
    club_ids = {club["club"] for club in row["clubs"]}
    if club_ids != set(range(32)):
        raise ValueError("A snapshot must contain all 32 clubs.")
    for club in row["clubs"]:
        if club["cap"] - club["committed"] != club["room"]:
            raise ValueError("A club's payroll does not reconcile with cap room.")
    for veteran in row["veterans"]:
        rivals = veteran["rivals"]
        if len(rivals) != 31 or {offer["club"] for offer in rivals} != club_ids - {row["gm"]}:
            raise ValueError("A veteran must have one funding evaluation per rival club.")
        priced = [offer for offer in rivals if "bookedSalary" in offer]
        funded = [offer for offer in priced if fits(offer, "bookedSalary", "signingRoom")]
        direct = [offer for offer in funded if offer["freeRosterSpot"]]
        starter_quotes = [offer for offer in priced if offer["expectedRole"] >= .6]
        starter_funded = [offer for offer in starter_quotes if fits(offer, "bookedSalary", "signingRoom")]
        without_payroll_help = bool(priced) and not funded
        with_release = any(fits(offer, "bookedSalaryAfterReserve", "roomAfterReserve") for offer in rivals)
        floor_fits = any(offer["signingRoom"] >= row["minimumBookedSalary"] for offer in rivals)
        if priced:
            annual_asks.append(min(offer["requestedAnnual"] for offer in priced))

        observations = {
            "veteranWeeks": 1,
            "noOneYearQuote": not priced,
            "capShortEveryRival": without_payroll_help,
            "minimumSalaryTooExpensiveEveryRival": not floor_fits,
            "fitsOneOrMoreRivals": bool(funded),
            "fitsOnlyFullRivals": bool(funded and not direct),
            "fitsDirectly": bool(direct),
            "startingRoleQuoted": bool(starter_quotes),
            "startingRoleCapShort": bool(starter_quotes and not starter_funded),
            "startingRoleCapFits": bool(starter_funded),
            "fitsDirectlyWithStartingRole": any(offer["freeRosterSpot"] for offer in starter_funded),
            "samePositionReleaseMakesAffordable": without_payroll_help and with_release,
            "samePositionReleaseOpensFundedSpot": not direct and with_release,
            "signed": "signedWith" in veteran,
            "signingsWithRelease": "releaseForSigning" in veteran,
        }
        if row.get("starterRoleAfterReserveTracked"):
            after_reserve = [offer for offer in rivals if offer.get("expectedRoleAfterReserve", 0) >= .6]
            observations["starterRoleReserveAlternativesTracked"] = 1
            observations["startingRoleAfterReserveFits"] = any(
                fits(offer, "bookedSalaryAfterReserve", "roomAfterReserve") for offer in after_reserve
            )
            observations["startingRoleUnlockedByReserve"] = (
                not observations["fitsDirectlyWithStartingRole"] and observations["startingRoleAfterReserveFits"]
            )
            observations["startingRoleCapShortAfterReserveCheck"] = (
                observations["startingRoleCapShort"] and not observations["startingRoleAfterReserveFits"]
            )
        if row.get("upgradeFundingTracked"):
            funding = upgrade_funding(rivals, "sameRoomUpgrade", shortfalls)
            observations["upgradeFundingTracked"] = 1
            observations["qualifiesForSameRoomUpgrade"] = bool(funding)
            observations["sameRoomUpgradeOptions"] = sum(funding.values())
            observations["sameRoomUpgradeOptionsFunded"] = funding[True, True]
            observations["sameRoomUpgradeOptionsCapOnly"] = funding[True, False]
            observations["sameRoomUpgradeOptionsPriceOnly"] = funding[False, True]
            observations["sameRoomUpgradeOptionsBothShort"] = funding[False, False]
            observations["sameRoomUpgradeCapOnlyPlayerWeeks"] = funding[True, False] > 0
            observations["sameRoomUpgradeCapOnlyWithoutFundedTeam"] = (
                funding[True, False] > 0 and funding[True, True] == 0
            )
            observations["presentInRivalUpgradeSearch"] = veteran["rivalUpgradeSearches"] > 0
            if "rivalDirectUpgradeSearches" in veteran:
                openings = upgrade_funding(rivals, "openRosterUpgrade", shortfalls)
                direct_searches = veteran["rivalDirectUpgradeSearches"]
                all_searches = veteran["rivalUpgradeSearches"]
                if not 0 <= direct_searches <= all_searches:
                    raise ValueError("Direct upgrade shortlist entries exceed the total.")
                observations["openRosterUpgradeFundingTracked"] = 1
                observations["qualifiesForOpenRosterUpgrade"] = bool(openings)
                observations["openRosterUpgradeOptions"] = sum(openings.values())
                observations["openRosterUpgradeOptionsFunded"] = openings[True, True]
                observations["openRosterUpgradeOptionsCapOnly"] = openings[True, False]
                observations["openRosterUpgradeOptionsPriceOnly"] = openings[False, True]
                observations["openRosterUpgradeOptionsBothShort"] = openings[False, False]
                observations["presentInDirectRivalUpgradeSearch"] = direct_searches > 0
                observations["presentInReleaseRivalUpgradeSearch"] = all_searches > direct_searches
                observations["signingsWithoutRelease"] = observations["signed"] and not observations["signingsWithRelease"]
                all_upgrade_paths = funding + openings
                cap_only_options = all_upgrade_paths[True, False]
                no_funded_path = cap_only_options > 0 and all_upgrade_paths[True, True] == 0
                observations["upgradeCapOnlyPlayerWeeksEitherPath"] = cap_only_options > 0
                observations["upgradeCapOnlyWithoutFundedPath"] = no_funded_path
                observations["upgradeCapOnlyWithoutFundedPathOrPlannerShortlist"] = no_funded_path and all_searches == 0
                if no_funded_path:
                    affected = []
                    for offer in rivals:
                        for path in ("sameRoomUpgrade", "openRosterUpgrade"):
                            quote = offer.get(path)
                            if quote is None or not fits(quote, "requiredAnnual", "clubAnnualValue"):
                                continue
                            if not fits(quote, "bookedSalary", "signingRoom"):
                                affected.append({
                                    "club": offer["club"], "path": path,
                                    "shortfall": quote["bookedSalary"] - quote["signingRoom"],
                                })
                    isolated_upgrade_cases.append({
                        "seed": row["seed"], "week": row["week"], "player": veteran["id"],
                        "position": veteran["position"], "shortlistEntries": all_searches,
                        "signed": observations["signed"], "affectedQuotes": affected,
                    })
        counts.update(observations)
        positions[veteran["position"]].update(observations)
    categories = sum(counts[key] for key in ("noOneYearQuote", "capShortEveryRival", "fitsOneOrMoreRivals"))
    if categories != counts["veteranWeeks"]:
        raise ValueError("Cap outcomes must reconcile to the veteran observations.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("revision")
    parser.add_argument("snapshots", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    seen = defaultdict(set)
    clubs_per_week, annual_asks, room = defaultdict(list), defaultdict(list), []
    shortfalls = defaultdict(list)
    counts, counts_by_week, counts_by_position = Counter(), defaultdict(Counter), defaultdict(Counter)
    players = set()
    isolated_upgrade_cases = []
    with args.snapshots.open(encoding="utf-8") as stream:
        for line in stream:
            row = json.loads(line)
            seed, week = row["seed"], row["week"]
            if week in seen[seed]:
                raise ValueError(f"Duplicate week {week} for seed {seed}.")
            seen[seed].add(week)
            club_room = [club["room"] for club in row["clubs"] if club["club"] != row["gm"]]
            clubs_per_week[week].extend(club_room)
            room.extend(club_room)
            players.update((seed, player["id"]) for player in row["veterans"])
            collect(row, counts_by_week[week], annual_asks[week], counts_by_position, shortfalls, isolated_upgrade_cases)
    if not seen or any(weeks != set(range(1, 19)) for weeks in seen.values()):
        raise ValueError("A complete regular season is required for every seed.")
    by_schedule = defaultdict(Counter)
    for week, week_counts in counts_by_week.items():
        counts.update(week_counts)
        schedule = "opening" if week == 1 else "scheduledReview" if week in (5, 9, 13) else "otherWeeks"
        by_schedule[schedule].update(week_counts)
    report = {
        "engineRevision": args.revision,
        "seeds": sorted(seen),
        "rivalClubWeeks": len(room),
        "distinctVeterans": len(players),
        "medianRoom": median(room),
        "rivalWeeksBelowOneMillion": sum(value < 1000 for value in room),
        "rivalWeeksOverCap": sum(value < 0 for value in room),
        "allVeteranWeeks": counts,
        "isolatedUpgradeCapCases": isolated_upgrade_cases,
        "positions": counts_by_position,
        "byUpgradeSchedule": by_schedule,
        "weeks": {
            week: dict(counts_by_week[week], medianRivalRoom=median(rooms),
                       rivalsBelowOneMillion=sum(value < 1000 for value in rooms),
                       medianLowestAnnualAsk=median(annual_asks[week]) if annual_asks[week] else None)
            for week, rooms in sorted(clubs_per_week.items())
        },
    }
    if shortfalls:
        report["capOnlyShortfallsInThousands"] = {
            path: {
                "options": len(gaps),
                "minimum": min(gaps),
                "median": median(gaps),
                "maximum": max(gaps),
                "atMostOneMillion": sum(gap <= 1000 for gap in gaps),
            }
            for path, gaps in shortfalls.items()
        }
    args.output.write_text(json.dumps(report, indent=2, sort_keys=True) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
