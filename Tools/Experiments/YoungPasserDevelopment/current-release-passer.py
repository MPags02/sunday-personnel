"""Compare young passer development and season stability across the same career seeds."""
from pathlib import Path
from runpy import run_path
from statistics import correlation, mean, stdev
import sys

PRESSURE = run_path(str(Path(__file__).with_name("pressure-continuity-results.py")))
SEEDS = (39011, 39013, 39017, 39019, 39023, 39029)
EXPECTED = {(seed, offset) for seed in SEEDS for offset in range(9)}


def validate(directory):
    ledger = PRESSURE["rows"](directory)
    if ledger.keys() != EXPECTED:
        raise ValueError("Wrong season ledger or missing career")
    for key, entry in ledger.items():
        passers = entry["passers"]
        if len({player["id"] for player in passers}) != len(passers):
            raise ValueError(f"Player repeats in season {key}")
        for player in passers:
            chart = entry["dropbackFilm"].get(str(player["id"]), {})
            if any(sum(values[column] for values in chart.values()) != player[column]
                   for column in PRESSURE["REGULAR_PASS_KEYS"]):
                raise ValueError(f"Film and official season totals differ in {key} for {player['id']}")
    return ledger


def any_a(player):
    return (player["passingYards"] + 20 * player["passingTD"] - 45 * player["interceptions"] -
            player["sackYards"]) / (player["attempts"] + player["sacks"])


def compare(ledger):
    spread, complete_pairs, young, same_club, pressure_parts = [], [], [], [], []
    missing_opening_slot = 0
    young_by_seed = {seed: [] for seed in SEEDS}
    for (seed, offset), current in sorted(ledger.items()):
        players = {player["id"]: player for player in current["passers"] if player["attempts"] >= 200}
        spread.append(stdev(player["completions"] / player["attempts"] * 100 for player in players.values()))
        previous = ledger.get((seed, offset - 1))
        if previous is None:
            continue
        for old in previous["passers"]:
            new = players.get(old["id"])
            if new is None or old["attempts"] < 200:
                continue
            if new["age"] != old["age"] + 1:
                raise ValueError(f"Age disagrees for {(seed, offset, old['id'])}")
            before, after = any_a(old), any_a(new)
            complete_pairs.append((before, after))
            if not 22 <= new["age"] <= 24:
                continue
            young.append(after - before)
            young_by_seed[seed].append(after - before)
            old_depth, new_depth = old.get("openingDepth"), new.get("openingDepth")
            if old_depth is None or new_depth is None:
                missing_opening_slot += 1
            if old["clubs"] == new["clubs"] and len(old["clubs"]) == 1 and old_depth == new_depth == 1:
                same_club.append(after - before)
            states = [PRESSURE["state"](season["dropbackFilm"][str(player["id"])], "all", True)
                      for season, player in ((previous, old), (current, new))]
            if all(state is not None for state in states):
                pressure_parts.append(PRESSURE["compare"](*states)[8:12])
    return {
        "young": (len(young), mean(young)),
        "same": (len(same_club), mean(same_club)),
        "spread": (len(spread), mean(spread)),
        "carryover": (len(complete_pairs), correlation(*zip(*complete_pairs))),
        "pressure": (len(pressure_parts), tuple(map(mean, zip(*pressure_parts)))),
        "by_seed": young_by_seed,
        "missing_opening_slot": missing_opening_slot,
    }


def main():
    prior, current = [compare(validate(Path(path))) for path in sys.argv[1:]]
    if prior["young"][0] != 80 or prior["same"][0] != 63:
        raise ValueError("The earlier released report did not reproduce")
    print("# Quarterback development and consistency after the personnel release")
    print()
    print("Each engine covers six seeded careers and 14,688 games. Pairing matches the career seeds and uses the same eligibility rules. Individual fixtures and qualifying players can change between engine revisions.")
    print()
    print("| Measure | Earlier release | Current release | Earlier count | Current count |")
    print("| --- | ---: | ---: | ---: | ---: |")
    for label, key in (
        ("ANY/A gain at ages 22–24", "young"),
        ("ANY/A gain at ages 22–24, same club and opening QB1", "same"),
        ("Mean yearly completion-rate standard deviation (points)", "spread"),
        ("Adjacent ANY/A correlation", "carryover"),
    ):
        previous_count, previous = prior[key]
        latest_count, latest = current[key]
        print(f"| {label} | {previous:+.3f} | {latest:+.3f} | {previous_count} | {latest_count} |")
    print()
    print("| Young passer charted sack-rate change | Earlier release (points) | Current release (points) |")
    print("| --- | ---: | ---: |")
    for label, previous, latest in zip(
        ("Whole change", "Change in pressure exposure", "Sacks per pressure", "Outcomes on clean dropbacks"),
        prior["pressure"][1], current["pressure"][1],
    ):
        print(f"| {label} | {previous:+.3f} | {latest:+.3f} |")
    print()
    print(f"Complete pressure partitions cover {prior['pressure'][0]} earlier pairs and {current['pressure'][0]} current pairs.")
    print(f"Opening depth is unavailable in {prior['missing_opening_slot']} earlier pairs and "
          f"{current['missing_opening_slot']} current pairs. These pairs remain in the full sample.")
    print()
    print("| Career seed | Earlier young pairs | Earlier ANY/A gain | Current young pairs | Current ANY/A gain |")
    print("| --- | ---: | ---: | ---: | ---: |")
    for seed in SEEDS:
        before, after = [item["by_seed"][seed] for item in (prior, current)]
        old = f"{mean(before):+.3f}" if before else "—"
        new = f"{mean(after):+.3f}" if after else "—"
        print(f"| {seed} | {len(before)} | {old} | {len(after)} | {new} |")


if __name__ == "__main__":
    main()
