"""Analyze speed separately from power on the original called handoffs."""

from collections import defaultdict
from hashlib import sha256
from io import BytesIO
from itertools import permutations
import json
from math import isclose
from pathlib import Path
from random import Random
from runpy import run_path
from statistics import fmean
import sys
from zipfile import ZipFile


PRIOR = run_path(str(Path(__file__).with_name("attribute-transfer-power.py")))
COHORTS = PRIOR["COHORTS"]
SEEDS = PRIOR["SEEDS"]
CASE_KEY = PRIOR["LEGACY"]["case_key"]
BASELINE = {
    "first-four": "87ccbd21773b516f08155bd5d14261323ec4ddbb79d33fe16e856f38ee3a9a19",
    "second-four": "d64dd2c16b8fb355b01e189679e85c07f1c671b3d3ed458a6f4bdc8ac2d0d17e",
}
PROFILES = (
    "outgoing", "outgoingWithIncomingPower", "speed-2", "speed-3",
    "speed-4", "speed-5", "incomingWithOutgoingPower", "incoming",
)
SLOWER = ("outgoingMinusFiveSpeed", "incomingMinusFiveSpeed")
FIELDS = {"yards", "longGains", "firstContacts", "firstEscapes", "markedContacts",
          "beforeContact", "afterContact", "unmarkedYards"}
RATINGS = ("Power", "Speed", "Other ratings")
ORDERS = tuple(permutations(range(len(RATINGS))))
MEASURES = {**PRIOR["METRICS"], "longGains": "20+ yard gains", "firstEscapes": "First-contact escapes"}


def read_rows(directory):
    all_rows = []
    for cohort, seeds in COHORTS.items():
        name = f"{cohort}-transfer-replay.jsonl"
        archived = (directory / f"{cohort}-prior.zip").read_bytes()
        if sha256(archived).hexdigest() != BASELINE[cohort]:
            raise ValueError(f"Unexpected prior power artifact: {cohort}")
        with ZipFile(BytesIO(archived)) as archive:
            if archive.namelist() != [name]:
                raise ValueError(f"Unexpected archive contents: {cohort}")
            previous = [json.loads(line) for line in archive.read(name).splitlines()]
        originals = {CASE_KEY(row["move"]): row for row in previous}
        rows = [json.loads(line) for line in (directory / name).read_text().splitlines()]
        keys = {CASE_KEY(row["move"]) for row in rows}
        if len(originals) != len(previous) or len(rows) != len(keys) or originals.keys() != keys:
            raise ValueError(f"Different or duplicate transfer identities: {cohort}")
        if {row["move"]["seed"] for row in rows} != set(seeds):
            raise ValueError(f"Unexpected career seeds: {cohort}")
        for row in rows:
            prior = originals[CASE_KEY(row["move"])]
            carries = row["carries"]
            if row["move"] != prior["move"] or type(carries) is not int or not 0 < carries == prior["carries"]:
                raise ValueError("The official transfer ledgers differ")
            if set(row["profiles"]) != set(PROFILES + SLOWER):
                raise ValueError("A rating profile is missing or unknown")
            if any(row["profiles"][name] != outcome for name, outcome in prior["profiles"].items()):
                raise ValueError("An original full or mixed power profile diverged")
            for result in row["profiles"].values():
                if set(result) != FIELDS or any(type(count) is not int for count in result.values()):
                    raise ValueError("Invalid result fields or types")
                if not (0 <= result["firstEscapes"] <= result["firstContacts"] <= carries
                        and 0 <= result["markedContacts"] <= result["firstContacts"]
                        and 0 <= result["longGains"] <= carries):
                    raise ValueError("Contact or long-gain counts overflow the handoffs")
                if result["yards"] != sum(result[key] for key in ("beforeContact", "afterContact", "unmarkedYards")):
                    raise ValueError("Yardage does not reconcile by contact stage")
        all_rows.extend(rows)
    PRIOR["LEGACY"]["encode_selected"]([row["move"] for row in all_rows])
    if len(all_rows) != 152 or sum(row["carries"] for row in all_rows) != 32_510:
        raise ValueError("Incomplete official handoff coverage")
    return all_rows


def contrast(row, measure):
    outcomes = row["profiles"]
    scale = (100 if measure in ("longGains", "firstEscapes") else 1) / row["carries"]
    values = [outcomes[name][measure] * scale for name in PROFILES]
    effects = [[] for _ in RATINGS]
    for order in ORDERS:
        before = 0
        for factor in order:
            after = before | (1 << factor)
            effects[factor].append(values[after] - values[before])
            before = after
    attributions = tuple(fmean(samples) for samples in effects)
    total = values[-1] - values[0]
    if not isclose(sum(attributions), total, rel_tol=1e-10, abs_tol=1e-10):
        raise ValueError("The rating effects do not add up to the full profile gap")
    pace = fmean(outcomes[slower][measure] * scale - values[index]
                 for index, slower in zip((0, -1), SLOWER))
    return total, *attributions, pace


def interval(draws):
    values = sorted(draws)
    return [values[int(p * (len(values) - 1))] for p in (.025, .975)]


def report(directory):
    rows = read_rows(directory)
    print("# Running-back speed on the same released handoffs\n")
    print("Reproduced all four earlier full and mixed power profiles on 32,510 official handoffs across 152 moves "
          "and eight careers. Each rating group receives its average effect over every order of swapping the groups. "
          "The additional comparison lowers speed by five in each full profile and averages the two changes. "
          "Moves have equal weight and intervals resample all eight careers. Each modified handoff starts with "
          "the original draw state. Subsequent plays follow the unchanged game.\n")
    print("| Measure | Comparison | Mean change [95% interval] | Transfer-quality slope [95% interval] |")
    print("| --- | --- | ---: | ---: |")
    for measure, title in MEASURES.items():
        groups = defaultdict(list)
        for row in rows:
            key = row["move"]["seed"]
            groups[key].append((row["move"]["priorGap"], *contrast(row, measure)))

        all_moves = [move for group in groups.values() for move in group]
        estimates = PRIOR["estimate"](all_moves)
        rng = Random(314381)
        mean_draws = [[] for _ in estimates]
        slope_draws = [[] for _ in estimates]
        for _ in range(4000):
            sample = [move for seed in rng.choices(SEEDS, k=len(SEEDS)) for move in groups[seed]]
            for index, (mean, slope) in enumerate(PRIOR["estimate"](sample)):
                mean_draws[index].append(mean)
                if slope is not None:
                    slope_draws[index].append(slope)
        unit = "per 100 carries" if measure in ("longGains", "firstEscapes") else "yards per carry"
        for index, label in enumerate(("Full gap", *RATINGS, "Five points slower")):
            mean, slope = estimates[index]
            mean_text = PRIOR["TRANSFERS"].fmt(mean, interval(mean_draws[index]))
            slope_text = PRIOR["TRANSFERS"].fmt(slope, interval(slope_draws[index]))
            if label == "Five points slower":
                slope_text = "—"
            print(f"| {title} ({unit}) | {label} | {mean_text} | {slope_text} |")
    print("\nThe contact split uses each replay's recorded first-contact spot. The five-point contrast estimates a "
          "direct change on this transfer sample. It does not estimate how calls, playing time or whole careers respond.")


if __name__ == "__main__":
    report(Path(sys.argv[1]))
