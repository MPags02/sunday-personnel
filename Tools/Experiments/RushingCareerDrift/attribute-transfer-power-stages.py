"""Compare where runner power matters on the verified released handoffs."""

from collections import defaultdict
from hashlib import sha256
from io import BytesIO
import json
from math import comb, isclose
from pathlib import Path
from random import Random
from runpy import run_path
from statistics import fmean
import sys
from zipfile import ZipFile


PRIOR = run_path(str(Path(__file__).with_name("attribute-transfer-power.py")))
COHORTS, SEEDS, TRANSFERS, METRICS, PROFILES = [
    PRIOR[key] for key in ("COHORTS", "SEEDS", "TRANSFERS", "METRICS", "PROFILES")
]
CASE_KEY = PRIOR["LEGACY"]["case_key"]
BASELINE = {
    "first-four": "87ccbd21773b516f08155bd5d14261323ec4ddbb79d33fe16e856f38ee3a9a19",
    "second-four": "d64dd2c16b8fb355b01e189679e85c07f1c671b3d3ed458a6f4bdc8ac2d0d17e",
}
STAGES = ("First fitted wrap travel", "First fitted escape", "Later fitted pursuit", "Remaining uses")
COMBINATIONS = 1 << len(STAGES)
ENDPOINTS = {
    "incoming": ("incomingWithOutgoingPower", "incoming"),
    "outgoing": ("outgoing", "outgoingWithIncomingPower"),
}
OUTCOMES = {
    "yards", "longGains", "firstContacts", "firstEscapes", "markedContacts",
    "beforeContact", "afterContact", "unmarkedYards",
}
ALL_PROFILES = set(PROFILES) | {
    f"{context}-stage-{mask}" for context in ENDPOINTS for mask in range(1, COMBINATIONS - 1)
}


def validate_profiles(row, original):
    if row["move"] != original["move"] or row["carries"] != original["carries"]:
        raise ValueError("The stage comparison changed an official handoff ledger")
    if set(row["profiles"]) != ALL_PROFILES:
        raise ValueError("A stage combination or established control is missing")
    if any(row["profiles"][name] != original["profiles"][name] for name in PROFILES):
        raise ValueError("A full or mixed profile differs from the verified power replay")
    carries = row["carries"]
    for value in row["profiles"].values():
        if set(value) != OUTCOMES or any(type(count) is not int for count in value.values()):
            raise ValueError("Invalid stage results")
        if not (0 <= value["firstEscapes"] <= value["firstContacts"] <= carries
                and 0 <= value["markedContacts"] <= value["firstContacts"]
                and 0 <= value["longGains"] <= carries):
            raise ValueError("Stage contact totals exceed the replayed handoffs")
        if value["yards"] != value["beforeContact"] + value["afterContact"] + value["unmarkedYards"]:
            raise ValueError("Stage yardage failed to reconcile")


def read_rows(directory):
    rows = []
    for cohort, seeds in COHORTS.items():
        name = f"{cohort}-transfer-replay.jsonl"
        prior = (directory / f"{cohort}-prior.zip").read_bytes()
        if sha256(prior).hexdigest() != BASELINE[cohort]:
            raise ValueError(f"Unexpected prior power artifact for {cohort}")
        with ZipFile(BytesIO(prior)) as archive:
            if archive.namelist() != [name]:
                raise ValueError(f"Unexpected archive contents for {cohort}")
            originals = [json.loads(line) for line in archive.read(name).splitlines()]
        control = {CASE_KEY(row["move"]): row for row in originals}
        samples = [json.loads(line) for line in (directory / name).read_text().splitlines()]
        identities = {CASE_KEY(row["move"]) for row in samples}
        if len(control) != len(originals) or identities != control.keys() or len(samples) != len(identities):
            raise ValueError(f"Different or duplicate move identities for {cohort}")
        if {row["move"]["seed"] for row in samples} != set(seeds):
            raise ValueError(f"Unexpected career seeds for {cohort}")
        for row in samples:
            validate_profiles(row, control[CASE_KEY(row["move"])])
        rows.extend(samples)
    PRIOR["LEGACY"]["encode_selected"]([row["move"] for row in rows])
    if len(rows) != 152 or sum(row["carries"] for row in rows) != 32_510:
        raise ValueError("Incomplete carry coverage")
    return rows


def split(row, measure):
    def outcome(context, mask):
        first, last = ENDPOINTS[context]
        index = first if mask == 0 else last if mask == COMBINATIONS - 1 else f"{context}-stage-{mask}"
        return row["profiles"][index][measure]

    values = [
        fmean(outcome(context, mask) for context in ENDPOINTS) / row["carries"]
        for mask in range(COMBINATIONS)
    ]
    contributions = []
    for stage in range(len(STAGES)):
        bit = 1 << stage
        contributions.append(sum(
            (values[mask | bit] - values[mask]) / (len(STAGES) * comb(len(STAGES) - 1, mask.bit_count()))
            for mask in range(COMBINATIONS) if not mask & bit
        ))
    difference = values[-1] - values[0]
    if not isclose(sum(contributions), difference, rel_tol=1e-10, abs_tol=1e-10):
        raise ValueError("Stage effects failed to match the original power contrast")
    return difference, *contributions


def report(directory):
    rows = read_rows(directory)
    print("# Where running-back power affects the same handoffs\n")
    print("All 32,510 handoffs across 152 moves and eight careers reproduced the four established profiles. "
          "Each stage is credited with its average effect over all orders in which incoming power can replace outgoing power. "
          "Both skill contexts receive equal weight. Intervals resample whole careers.\n")
    print("| Yardage measure | Use of power | Incoming − outgoing yards per carry | Transfer-quality slope |")
    print("| --- | --- | ---: | ---: |")
    for measure, title in METRICS.items():
        grouped = defaultdict(list)
        for row in rows:
            grouped[row["move"]["seed"]].append((row["move"]["priorGap"], *split(row, measure)))
        rng = Random(314381)
        draws = [[] for _ in range(1 + len(STAGES))]
        for _ in range(4000):
            sampled = [row for seed in rng.choices(SEEDS, k=len(SEEDS)) for row in grouped[seed]]
            for column, (_, slope) in zip(draws, PRIOR["estimate"](sampled)):
                if slope is not None:
                    column.append(slope)
        estimate = PRIOR["estimate"]([sample for group in grouped.values() for sample in group])
        for name, (average, slope), observed in zip(("Total power", *STAGES), estimate, draws):
            observed.sort()
            interval = [observed[int(p * (len(observed) - 1))] for p in (.025, .975)]
            print(f"| {title} | {name} | {TRANSFERS.fmt(average)} | {TRANSFERS.fmt(slope, interval)} |")
    print("\nLater fitted pursuit includes both escapes and wrap travel after the first fitted tackler. "
          "Remaining uses include other contact branches and the carrier's strength in support-contact calculations.")


if __name__ == "__main__":
    report(Path(sys.argv[1]))
