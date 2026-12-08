"""Reconcile actual-target film with the established released passer replay."""

from collections import Counter
from hashlib import sha256
from io import BytesIO
import json
from pathlib import Path
from random import Random
from runpy import run_path
from statistics import correlation, mean, stdev
from subprocess import check_output
import sys
from zipfile import ZipFile


SOURCE = Path(__file__).resolve().parent
PRIOR = run_path(str(SOURCE / "current-passer-mix.py"))
SEEDS = (39011, 39013, 39017, 39019, 39023, 39029)
SHARDS = {
    "first": (16142907101, "fdc79d0f0d8f40228e5a7136905fd5dc9fb5541e76b62b908b3ca509b968f3ae"),
    "second": (16141729364, "2dd54eabc6984d6153f00f3249901cf96610493abf8958ce3a2c1e87f4817b1d"),
    "third": (16143828338, "355ffe83c4bdfb47d3eeed8c9acd874413de773fe6fadefa52bbb3f1a07575cf"),
}
DEPTHS = (
    "Behind the line", "0–9 yards", "10–19 yards", "20–29 yards", "30+ yards",
    "Spike", "Throwaway", "No named target", "Unknown depth",
)
PRESSURES = {"spike", "pressure", "charted clean", "uncharted"}
DOWNS = {"early down", "third or fourth and 7+", "other late down"}
PARITIES = ("odd", "even")


def verify(directory):
    seasons = {}
    for shard, (artifact, digest) in SHARDS.items():
        zipped = check_output(["gh", "api", f"repos/MPags02/sunday-personnel/actions/artifacts/{artifact}/zip"])
        if sha256(zipped).hexdigest() != digest:
            raise ValueError(f"The verified archive digest changed for {shard}")
        with ZipFile(BytesIO(zipped)) as old:
            if old.namelist() != [f"{shard}.jsonl"]:
                raise ValueError(f"Unexpected archive members in {shard}")
            prior = [json.loads(line) for line in old.read(f"{shard}.jsonl").splitlines()]
        current = [json.loads(line) for line in (directory / f"{shard}.jsonl").read_text().splitlines()]
        if len(prior) != len(current) or len(current) != 18:
            raise ValueError(f"Wrong season count in {shard}")
        for old, new in zip(prior, current):
            targets = new["targetFilm"]
            unextended = {key: value for key, value in new.items() if key != "targetFilm"}
            if unextended != old:
                raise ValueError(f"Official or film results changed at {(old['seed'], old['offset'])}")
            identities = {str(passer["id"]) for passer in new["passers"] if passer["attempts"]}
            if set(targets) != identities:
                raise ValueError("Target chart lost or added a recorded passer")
            for passer in new["passers"]:
                chart = targets.get(str(passer["id"]), {})
                for compound, row in chart.items():
                    pressure, down, depth, parity = compound.split(" · ")
                    if pressure not in PRESSURES or down not in DOWNS or depth not in DEPTHS or parity not in PARITIES:
                        raise ValueError(f"Unknown target chart cell {compound}")
                    if row.keys() != {"attempts", "completions"} or not 0 <= row["completions"] <= row["attempts"]:
                        raise ValueError("Invalid target chart totals")
                for column in ("attempts", "completions"):
                    if sum(value[column] for value in chart.values()) != passer[column]:
                        raise ValueError(f"Target chart did not reproduce official {column}")
            key = new["seed"], new["offset"]
            if key in seasons:
                raise ValueError(f"Repeated season {key}")
            seasons[key] = new
    assert set(seasons) == {(seed, offset) for seed in SEEDS for offset in range(9)}
    assert sum(season["games"] for season in seasons.values()) == 14688
    return seasons


def rates(players, axes, parity=None):
    attempts, completions = Counter(), Counter()
    individual = {}
    for identity, entries in players.items():
        thrown, caught = Counter(), Counter()
        for compound, row in entries.items():
            parts = compound.split(" · ")
            if parity is not None and parts[3] != parity:
                continue
            cell = tuple(parts[index] for index in axes)
            thrown[cell] += row["attempts"]
            caught[cell] += row["completions"]
        individual[identity] = thrown, caught
        attempts.update(thrown)
        completions.update(caught)

    all_attempts, all_completions = sum(attempts.values()), sum(completions.values())
    observed, residual = {}, {}
    fallback = 0
    for identity, (thrown, caught) in individual.items():
        player_attempts = sum(thrown.values())
        player_completions = sum(caught.values())
        if not player_attempts:
            raise ValueError("Eligible passer must have attempts in the selected weeks")
        expected_completions = 0
        for cell, count in thrown.items():
            comparison_attempts = attempts[cell] - count
            comparison_completions = completions[cell] - caught[cell]
            if not comparison_attempts:
                fallback += count
                comparison_attempts = all_attempts - player_attempts
                comparison_completions = all_completions - player_completions
            expected_completions += count * comparison_completions / comparison_attempts
        observed[identity] = 100 * player_completions / player_attempts
        residual[identity] = 100 * (player_completions - expected_completions) / player_attempts
    return observed, residual, fallback, all_attempts


def paired_interval(by_season):
    by_career = [mean(by_season[seed, offset] for offset in range(9)) for seed in SEEDS]
    rng = Random(38941)
    draws = sorted(mean(rng.choices(by_career, k=len(by_career))) for _ in range(8000))
    return mean(by_career), draws[200], draws[7799]


def report(ledger):
    qualifiers = {
        key: {str(passer["id"]): season["targetFilm"][str(passer["id"])]
              for passer in season["passers"] if passer["attempts"] >= 200}
        for key, season in ledger.items()
    }
    first_reads = {key: PRIOR["season_mix"](season, (0, 1, 2)) for key, season in ledger.items()}
    raw = mean(row[0] for row in first_reads.values())
    first = mean(row[1] for row in first_reads.values())
    assert (round(raw, 3), round(first, 3)) == (5.556, 4.912)
    print("# Actual target depth and completion spread")
    print()
    print("The exact released engine reproduced all 54 previous season rows and 14,688 games. "
          "Players qualify with 200 official attempts. The expected rate for each cell comes from other qualifiers "
          "in that season. If a passer has the only attempts in a cell, the comparison uses all other qualifiers' attempts. "
          "Depth is the game record’s target air yards relative to the line of scrimmage. "
          "Spikes, throwaways and attempts without a named target or depth stay in the official denominator.")
    print()
    print("| Adjustment | Average seasonal completion spread | Attempts using fallback |")
    print("| --- | ---: | ---: |")
    print(f"| None | {raw:.3f} percentage points | n/a |")
    print(f"| Pressure, down and first-read depth | {first:.3f} percentage points | {sum(row[3] for row in first_reads.values()):,} |")
    for label, axes in (
        ("Actual target depth", (2,)),
        ("Pressure and actual target depth", (0, 2)),
        ("Pressure, down and actual target depth", (0, 1, 2)),
    ):
        classified = {key: rates(players, axes) for key, players in qualifiers.items()}
        spread = {key: stdev(row[1].values()) for key, row in classified.items()}
        assert all(abs(stdev(row[0].values()) - first_reads[key][0]) < 1e-9 for key, row in classified.items())
        print(f"| {label} | {mean(spread.values()):.3f} percentage points | "
              f"{sum(row[2] for row in classified.values()):,} |")
    delta, lower, upper = paired_interval({key: spread[key] - first_reads[key][1] for key in ledger})
    print()
    print(f"Replacing first-read depth with target depth moved the adjusted spread by {delta:+.3f} percentage points. "
          f"The 95% paired career-resampling interval was {lower:+.3f} to {upper:+.3f} percentage points.")
    print()
    buckets = {depth: Counter() for depth in DEPTHS}
    for players in qualifiers.values():
        for chart in players.values():
            for compound, row in chart.items():
                buckets[compound.split(" · ")[2]].update(row)
    total_attempts = sum(b["attempts"] for b in buckets.values())
    assert total_attempts == sum(row[4] for row in first_reads.values())
    print("| Actual target bucket | Attempts | Completion rate |")
    print("| --- | ---: | ---: |")
    for depth, count in buckets.items():
        pct = f"{100 * count['completions'] / count['attempts']:.2f}%" if count["attempts"] else "n/a"
        print(f"| {depth} | {count['attempts']:,} | {pct} |")
    print()
    raw_repeat, adjusted_repeat = [], []
    qualifying_pairs = 0
    for players in qualifiers.values():
        eligible = {}
        for identity, chart in players.items():
            counts = Counter()
            for key, row in chart.items():
                counts[key.split(" · ")[3]] += row["attempts"]
            if min(counts[parity] for parity in PARITIES) >= 80:
                eligible[identity] = chart
        first_half, second_half = (rates(eligible, (0, 1, 2), parity) for parity in PARITIES)
        assert set(first_half[0]) == set(second_half[0])
        qualifying_pairs += len(eligible)
        for index, estimates in enumerate((raw_repeat, adjusted_repeat)):
            estimates.append(correlation([first_half[index][key] for key in eligible],
                                         [second_half[index][key] for key in eligible]))
    print(f"Among {qualifying_pairs:,} passer-seasons with at least 80 attempts in odd weeks and 80 in even weeks, "
          f"the average within-season correlation was {mean(raw_repeat):.3f} for raw completion rate "
          f"and {mean(adjusted_repeat):.3f} after adjusting pressure, down and actual depth separately in each split. "
          "The split keeps the passer and much of his supporting offense together. "
          "It measures repeatability within a season.")


if __name__ == "__main__":
    report(verify(Path(sys.argv[1])))
