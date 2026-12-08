"""Attribute the runner-profile gap on identical handoffs."""

from collections import defaultdict
from hashlib import sha256
from io import BytesIO
import json
from pathlib import Path
from random import Random
from runpy import run_path
from statistics import fmean
import sys
from zipfile import ZipFile


LEGACY = run_path(str(Path(__file__).with_name("fixed-transfer-report.py")))
COHORTS, SEEDS, TRANSFERS = (LEGACY[key] for key in ("COHORTS", "SEEDS", "TRANSFERS"))
BASELINE = {
    "first-four": "5844992075061410fb721a9022c5bb37b0a30a44a896b93af36ff653b63618da",
    "second-four": "78f9ba7ad8838ea70d6b4b3c14e18a2950a51154ddc4dd8bea4f1eeef53bde36",
}
PROFILES = ("incoming", "outgoing", "incomingWithOutgoingPower", "outgoingWithIncomingPower")
METRICS = {
    "yards": "Total yardage",
    "beforeContact": "Before marked contact",
    "afterContact": "After marked contact",
    "unmarkedYards": "No recorded contact spot",
}
BASE_FIELDS = ("yards", "longGains", "firstContacts", "firstEscapes")


def read_ledgers(directory):
    result = []
    key = LEGACY["case_key"]
    for cohort, seeds in COHORTS.items():
        file = f"{cohort}-transfer-replay.jsonl"
        prior_zip = (directory / f"{cohort}-prior.zip").read_bytes()
        if sha256(prior_zip).hexdigest() != BASELINE[cohort]:
            raise ValueError(f"Unexpected previous replay artifact: {cohort}")
        with ZipFile(BytesIO(prior_zip)) as archive:
            if archive.namelist() != [file]:
                raise ValueError(f"Unexpected archive members: {cohort}")
            previous = [json.loads(line) for line in archive.read(file).splitlines()]
        legacy_rows = {key(row["move"]): row for row in previous}
        rows = [json.loads(line) for line in (directory / file).read_text().splitlines()]
        expected_keys = {key(row["move"]) for row in rows}
        if len(expected_keys) != len(rows) or expected_keys != legacy_rows.keys() or len(legacy_rows) != len(previous):
            raise ValueError(f"Different or duplicate move identities: {cohort}")
        if {row["move"]["seed"] for row in rows} != set(seeds):
            raise ValueError(f"Wrong seeds: {cohort}")
        for row in rows:
            original = legacy_rows[key(row["move"])]
            carries = row["carries"]
            if row["move"] != original["move"] or type(carries) is not int or not 0 < carries == original["carries"]:
                raise ValueError("The new replay did not retain the exact official handoffs")
            if set(row["profiles"]) != set(PROFILES):
                raise ValueError("Each handoff needs both full profiles and both power substitutions")
            for name, outcome in row["profiles"].items():
                if name in ("incoming", "outgoing") and any(outcome[field] != original[name]["released"][field]
                                                                for field in BASE_FIELDS):
                    raise ValueError("A full-profile control diverged from the previous replay")
                if any(type(count) is not int for count in outcome.values()):
                    raise ValueError("Expected integer carry totals")
                contacts = outcome["firstContacts"]
                if not (0 <= outcome["markedContacts"] <= contacts <= carries
                        and 0 <= outcome["firstEscapes"] <= contacts and 0 <= outcome["longGains"] <= carries):
                    raise ValueError("Invalid retained-contact totals")
                if outcome["yards"] != sum(outcome[field] for field in METRICS if field != "yards"):
                    raise ValueError("Marked contact and unmarked yardage do not reconcile")
        result.extend(rows)
    LEGACY["encode_selected"]([row["move"] for row in result])
    if sum(row["carries"] for row in result) != 32_510:
        raise ValueError("All pinned official handoffs must be present")
    return result


def contributions(row, measure):
    incoming, outgoing, incoming_mixed, outgoing_mixed = (row["profiles"][name][measure] / row["carries"]
                                                           for name in PROFILES)
    total = incoming - outgoing
    power = ((incoming - incoming_mixed) + (outgoing_mixed - outgoing)) / 2
    return total, power, total - power


def estimate(samples):
    prior, *columns = zip(*samples)
    return [(fmean(col), TRANSFERS.slope([{"prior": x, "gap": y} for x, y in zip(prior, col)], "prior", "gap"))
            for col in columns]


def report(directory):
    rows = read_ledgers(directory)
    print("# Running-back power on the same released handoffs\n")
    print(f"Reproduced both original profiles on {sum(row['carries'] for row in rows):,} credited handoffs across "
          f"{len(rows)} moves and eight careers. Power averages the effect of swapping power in each of the two skill "
          "contexts. The remaining skills receive the rest of the same-play gap. Each move has equal weight. "
          "Intervals resample full careers.\n")
    print("| Yardage measure | Ratings contribution | Incoming − outgoing YPC | Transfer-quality slope |")
    print("| --- | --- | ---: | ---: |")
    for measure, description in METRICS.items():
        groups = defaultdict(list)
        for row in rows:
            groups[row["move"]["seed"]].append((row["move"]["priorGap"], *contributions(row, measure)))
        rng = Random(314381)
        draws = [[], [], []]
        for _ in range(4000):
            sample = [row for seed in rng.choices(SEEDS, k=len(SEEDS)) for row in groups[seed]]
            for observed, pair in zip(draws, estimate(sample)):
                if pair[1] is not None:
                    observed.append(pair[1])
        full = [row for group in groups.values() for row in group]
        for label, (average, slope), observed in zip(("Full gap", "Power", "Other ratings"), estimate(full), draws):
            observed.sort()
            interval = [observed[int(p * (len(observed) - 1))] for p in (.025, .975)]
            print(f"| {description} | {label} | {TRANSFERS.fmt(average)} | {TRANSFERS.fmt(slope, interval)} |")
    print("\nThe contact split uses each replay's own marked spot. Carries without a charted spot contribute to "
          "unmarked yards. Call selection, opponent and future possessions follow the released game.")


if __name__ == "__main__":
    report(Path(sys.argv[1]))
