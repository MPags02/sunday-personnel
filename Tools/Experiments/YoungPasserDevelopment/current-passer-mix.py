"""Describe quarterback completion spread and adjacent-season carryover from existing film."""
from collections import Counter, defaultdict
from pathlib import Path
from random import Random
from runpy import run_path
from statistics import correlation, covariance, mean, stdev, variance
import sys

PASSER = run_path(str(Path(__file__).with_name("current-release-passer.py")))
GROUPINGS = (
    ("Pressure", (0,)),
    ("Down and first read", (1, 2)),
    ("Pressure, down and first read", (0, 1, 2)),
)


def season_mix(season, axes):
    qualified = [p for p in season["passers"] if p["attempts"] >= 200]
    groups, attempts, completions = {}, Counter(), Counter()
    for player in qualified:
        identity = str(player["id"])
        player_attempts, player_completions = Counter(), Counter()
        for compound, row in season["dropbackFilm"][identity].items():
            parts = compound.split(" · ")
            cell = tuple(parts[index] for index in axes)
            assert 0 <= row["completions"] <= row["attempts"]
            player_attempts[cell] += row["attempts"]
            player_completions[cell] += row["completions"]
        assert sum(player_attempts.values()) == player["attempts"]
        assert sum(player_completions.values()) == player["completions"]
        attempts.update(player_attempts)
        completions.update(player_completions)
        groups[player["id"]] = player_attempts, player_completions

    observed, mixed, residual = [], [], []
    total_attempts, total_completions = sum(attempts.values()), sum(completions.values())
    fallback = 0
    for player in qualified:
        player_attempts, player_completions = groups[player["id"]]
        actual = player["completions"] / player["attempts"]
        estimate = 0
        for cell, count in player_attempts.items():
            if not count:
                continue
            other_attempts = attempts[cell] - count
            other_completions = completions[cell] - player_completions[cell]
            if other_attempts == 0:
                fallback += count
                other_attempts = total_attempts - player["attempts"]
                other_completions = total_completions - player["completions"]
            estimate += count * other_completions / other_attempts
        expected = estimate / player["attempts"]
        observed.append(100 * actual)
        mixed.append(100 * expected)
        residual.append(100 * (actual - expected))
    parts = variance(mixed), variance(residual), 2 * covariance(mixed, residual)
    assert abs(variance(observed) - sum(parts)) < 1e-9
    return stdev(observed), stdev(residual), parts, fallback, total_attempts


def carryover(ledger):
    cohorts = defaultdict(list)
    for (seed, offset), current in sorted(ledger.items()):
        previous = ledger.get((seed, offset - 1))
        if previous is None:
            continue
        right = {p["id"]: p for p in current["passers"] if p["attempts"] >= 200}
        for before in previous["passers"]:
            after = right.get(before["id"])
            if not after or before["attempts"] < 200:
                continue
            pair = tuple(PASSER["any_a"](p) for p in (before, after))
            cohorts["All adjacent qualifiers"].append(pair)
            if len(before["clubs"]) != 1 or len(after["clubs"]) != 1:
                cohorts["Multiple clubs in either season"].append(pair)
            elif before["clubs"] == after["clubs"]:
                cohorts["Stayed with one club"].append(pair)
            else:
                cohorts["Changed single clubs"].append(pair)
    assert len(cohorts["All adjacent qualifiers"]) == sum(len(pairs) for name, pairs in cohorts.items()
                                                           if name != "All adjacent qualifiers")
    return {name: (len(pairs), correlation(*zip(*pairs))) for name, pairs in cohorts.items()}


def paired_interval(first, second):
    seeds = PASSER["SEEDS"]
    changes = []
    for seed in seeds:
        index = [(seed, season) for season in range(9)]
        # Pair the shrinkage in spread by career, with the same nine seasons per seed.
        changes.append(mean((second[key][0] - second[key][1]) - (first[key][0] - first[key][1]) for key in index))
    rng = Random(389)
    draws = sorted(mean(rng.choices(changes, k=len(changes))) for _ in range(6000))
    return mean(changes), draws[150], draws[5849]


def main(paths):
    earlier, current = (PASSER["validate"](Path(path)) for path in paths)
    observed = []
    print("# Quarterback completion spread by pressure and situation")
    print()
    print("Each release covers 54 complete seasons from the same six career seeds. "
          "The analysis keeps passers with 200 or more official attempts. Within each season it applies the other "
          "qualifiers' completion rate in each film group to a passer's own attempts, excluding that passer from "
          "the reference. The adjusted spread is the standard deviation of actual minus expected completion rates, "
          "averaged across seasons.")
    print()
    print("| Film grouping | Earlier adjusted spread | Current adjusted spread | Earlier attempts using fallback | Current attempts using fallback |")
    print("| --- | ---: | ---: | ---: | ---: |")
    for label, keys in GROUPINGS:
        first, second = ({key: season_mix(season, keys) for key, season in ledger.items()} for ledger in (earlier, current))
        estimates = [mean(row[1] for row in engine.values()) for engine in (first, second)]
        fallback = [(sum(row[3] for row in engine.values()), sum(row[4] for row in engine.values())) for engine in (first, second)]
        print(f"| {label} | {estimates[0]:.3f} pp | {estimates[1]:.3f} pp | "
              f"{fallback[0][0]:,} / {fallback[0][1]:,} | {fallback[1][0]:,} / {fallback[1][1]:,} |")
        observed.append(tuple(mean(row[0] for row in engine.values()) for engine in (first, second)))
    assert len(set(observed)) == 1
    old, new = observed[0]
    assert (round(old, 3), round(new, 3)) == (5.486, 5.556)
    delta, low, high = paired_interval(first, second)
    print()
    print(f"Unadjusted completion spread was {old:.3f} pp on the earlier release and {new:.3f} pp on the current one. "
          f"The change in how much spread the joint adjustment removed was {delta:+.3f} pp "
          f"(95% paired career-bootstrap interval {low:+.3f} to {high:+.3f} pp). "
          "When a player had the only attempts in a group, the reference used all attempts by other qualifiers that season.")
    print()
    print("| Joint variance accounting | Earlier release (pp²) | Current release (pp²) |")
    print("| --- | ---: | ---: |")
    var = [tuple(map(mean, zip(*(row[2] for row in engine.values())))) for engine in (first, second)]
    for label, before, after in zip(("Expected mix variance", "Residual variance", "Twice the covariance"), *var):
        print(f"| {label} | {before:+.3f} | {after:+.3f} |")
    print(f"| Observed variance | {sum(var[0]):.3f} | {sum(var[1]):.3f} |")
    print()
    print("| Adjacent adjusted net yards per attempt | Earlier correlation | Earlier pairs | Current correlation | Current pairs |")
    print("| --- | ---: | ---: | ---: | ---: |")
    old_carry, new_carry = carryover(earlier), carryover(current)
    assert tuple(round(table["All adjacent qualifiers"][1], 3) for table in (old_carry, new_carry)) == (0.606, 0.498)
    for label in ("All adjacent qualifiers", "Stayed with one club", "Changed single clubs", "Multiple clubs in either season"):
        old_n, old_corr = old_carry[label]
        new_n, new_corr = new_carry[label]
        print(f"| {label} | {old_corr:.3f} | {old_n:,} | {new_corr:.3f} | {new_n:,} |")
    print()
    print("The film labels record pressure, down and intended first-read depth. Measuring actual target depth, "
          "player ability and support from the offense would require separate evidence. Correlation by club history is descriptive. "
          "This comparison reuses the six verified inputs in [the released passer report](current-release-passer-results.md).")


if __name__ == "__main__":
    main(sys.argv[1:])
