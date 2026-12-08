"""Reconcile the released engine's lead-back transfer slope by source of yards."""

import importlib.util
import json
from math import isclose
from pathlib import Path
import random
from collections import defaultdict
from statistics import fmean
import sys

study = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("compare_moves", study / "compare-moves.py")
moves = importlib.util.module_from_spec(spec)
spec.loader.exec_module(moves)

PREDICTOR = "adjustedPriorQualityGap"
RESPONSE = "adjustedClubYPCChange"


def add_components(seasons, row):
    before, after = seasons[row["year"] - 1], seasons[row["year"]]
    team, back = row["team"], int(row["back"])
    old_team, new_team = before[1][team], after[1][team]
    old_lead, new_lead = before[2][team, before[3][team]], after[2][team, back]

    def parts(team_line, lead_line):
        teammates = team_line.carries - lead_line.carries
        if teammates <= 0:
            raise ValueError("A lead-back transfer has no other carries to decompose")
        return (lead_line.carries / team_line.carries, lead_line.adjusted_ypc,
                (team_line.adjusted_yards - lead_line.adjusted_yards) / teammates)

    share0, lead0, others0 = parts(old_team, old_lead)
    share1, lead1, others1 = parts(new_team, new_lead)
    mean_share = (share0 + share1) / 2
    lead = mean_share * (lead1 - lead0)
    teammates = (1 - mean_share) * (others1 - others0)
    shares = (share1 - share0) * ((lead1 + lead0) / 2 - (others1 + others0) / 2)
    if not (isclose(lead + teammates + shares, row[RESPONSE], abs_tol=1e-12) and
            isclose(share1, row["incomingRushShare"], abs_tol=1e-12)):
        raise ValueError("Carry-share terms did not reconcile to the published transition")
    return {**row, "lead": lead, "teammates": teammates, "carryShares": shares}


def resample_difference(engine, nfl):
    generator = random.Random(314)
    draws = []
    for _ in range(10_000):
        estimates = []
        for groups in (engine, nfl):
            sample = [row for group in generator.choices(groups, k=len(groups)) for row in group]
            estimates.append(moves.slope(sample, PREDICTOR, RESPONSE))
        if all(estimate is not None for estimate in estimates):
            draws.append(estimates[0] - estimates[1])
    draws.sort()
    if not draws:
        raise ValueError("No comparable transfer slopes")
    return [draws[int(frac * (len(draws) - 1))] for frac in (.025, .975)]


def main(directory):
    seasons = {}
    for cohort in moves.COHORTS:
        seasons.update(moves.validate(directory / f"{cohort}.jsonl", directory / f"{cohort}-lead.jsonl", cohort))
    groups = [[add_components(years, row) for row in moves.transitions(years, 100)[0]] for years in seasons.values()]
    transfers = [row for rows in groups for row in rows]
    reference = json.loads((study / "nfl-results.json").read_text())
    nfl_rows = reference["transitionsByMinimumCarries"]["100"]["movers"]
    nfl_teams = defaultdict(list)
    for row in nfl_rows:
        nfl_teams[row["team"]].append(row)
    total = moves.slope(transfers, PREDICTOR, RESPONSE)
    nfl = moves.slope(nfl_rows, PREDICTOR, RESPONSE)
    rule = ("Lead backs", "Other backs", "Carry share")
    keys = ("lead", "teammates", "carryShares")
    component_slopes = [moves.slope(transfers, PREDICTOR, key) for key in keys]
    if not isclose(total, sum(component_slopes), abs_tol=1e-12):
        raise ValueError("Component slopes did not sum to the total")
    print("## Who accounts for the transfer association")
    print()
    lower, upper = resample_difference(groups, list(nfl_teams.values()))
    print(f"At 100 carries, the engine slope exceeds the NFL estimate by {total - nfl:+.3f} adjusted yards per carry "
          f"per one-yard prior advantage. Independently resampling the eight careers and {len(nfl_teams)} NFL destinations gives "
          f"a 95% interval of [{lower:+.3f}, {upper:+.3f}].")
    print(f"The new lead averaged {fmean(row['incomingRushShare'] for row in transfers):.1%} of destination back carries "
          f"in the engine and {fmean(row['incomingRushShare'] for row in nfl_rows):.1%} in the NFL comparison.")
    print()
    print("| Engine component | Slope and 95% career-resampled interval |")
    print("| --- | ---: |")
    for title, key in zip(rule, keys):
        print(f"| {title} | {moves.fmt(*moves.clustered_interval(groups, PREDICTOR, key))} |")
    print(f"| Total | {moves.fmt(*moves.clustered_interval(groups, PREDICTOR, RESPONSE))} |")
    print()
    print("The end-point average shares weight the two groups' efficiency changes. The remaining term is the change "
          "in lead share times the groups' average efficiency difference. These three terms add to every observed team "
          "change before fitting the slopes. Other backs are the non-lead rushing group in each destination season. "
          "The comparison source has lead share and team change but lacks the player totals needed for the same NFL split.")


if __name__ == "__main__":
    main(Path(sys.argv[1]))
