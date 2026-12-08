"""Prepare the pinned control transfers and compare identical-snap carrier profiles."""

from collections import Counter
from hashlib import sha256
from io import BytesIO
import json
from pathlib import Path
from random import Random
from runpy import run_path
from statistics import fmean
import sys
from zipfile import ZipFile


ROOT = Path(__file__).resolve().parent
HELD = run_path(str(ROOT / "compare-held-out-wrap.py"))
COHORTS = HELD["COHORTS"]
SEEDS = HELD["SEEDS"]
RELEASED = HELD["RELEASED"]
STUDY = HELD["STUDY"]
TRANSFERS = HELD["TRANSFERS"]
SAMPLE_SHA256 = "2ce6cde665948d25f945a52c19b4f035b69f9febdf297f46c19d93992befc368"
CONTROL_ARCHIVES = {
    "first-four": "0fc2deee2262acdcdcc8e0a0479dc182cde96021cf53585d6243d6f060f244ba",
    "second-four": "a5049611b799cab37058150aac2518acabab3845d383a067aaa88c3c2df69839",
}
RULES = {
    "released": "Released",
    "fullRelief": "Full first-wrap relief",
    "halfRelief": "Half first-wrap relief",
}


def case_key(move):
    return move["seed"], move["age"], move["destination"]


def encode_selected(moves):
    planned = sorted(moves, key=case_key)
    if len(planned) != 152 or len({case_key(move) for move in planned}) != len(planned):
        raise ValueError("The pinned transfer set needs 152 distinct destination-seasons")
    encoded = (json.dumps(planned, separators=(",", ":"), sort_keys=True) + "\n").encode()
    if sha256(encoded).hexdigest() != SAMPLE_SHA256:
        raise ValueError("The selected released moves differ from the pinned transfer set")
    return encoded


def prepare(work):
    moves = []
    for cohort, checksum in CONTROL_ARCHIVES.items():
        payload = (work / f"{cohort}.zip").read_bytes()
        if sha256(payload).hexdigest() != checksum:
            raise ValueError(f"Unexpected released archive {cohort}")
        name = f"lead-back-{RELEASED}-{cohort}.tar.gz"
        reference = work / f"reference-{cohort}"
        with ZipFile(BytesIO(payload)) as archive:
            if archive.namelist() != [name]:
                raise ValueError(f"Unexpected contents in released archive {cohort}")
            STUDY["unpack_bundle"](archive.read(name), reference, cohort)
        seasons = TRANSFERS.validate(reference / f"{cohort}.jsonl", reference / f"{cohort}-lead.jsonl", cohort)
        for seed, years in seasons.items():
            for row in TRANSFERS.transitions(years, 100)[0]:
                age, destination = row["year"], row["team"]
                moves.append({
                    "seed": seed, "age": age, "destination": destination, "origin": row["previousTeam"],
                    "incoming": int(row["back"]), "outgoing": years[age - 1][3][destination],
                    "actualCarries": row["newCarries"], "priorGap": row["adjustedPriorQualityGap"],
                })
    (work / "transfer-moves.json").write_bytes(encode_selected(moves))


def read_same_plays(directory):
    rows = []
    for cohort, seeds in COHORTS.items():
        path = directory / f"{cohort}-transfer-replay.jsonl"
        entries = [json.loads(line) for line in path.read_text().splitlines()]
        if {row["move"]["seed"] for row in entries} != set(seeds):
            raise ValueError(f"Wrong seeds in {path}")
        rows.extend(entries)
    for row in rows:
        row["move"]["priorGap"] = float(row["move"]["priorGap"])
        carries = row["carries"]
        if not isinstance(carries, int) or not 0 <= carries <= row["move"]["actualCarries"]:
            raise ValueError("Replayed carry counts exceed the released ledger")
        for profile in ("incoming", "outgoing"):
            arms = row[profile]
            if set(arms) != (RULES.keys() if carries else set()):
                raise ValueError("Each matched handoff must record all three rules for both profiles")
            for outcome in arms.values():
                if not 0 <= outcome["firstEscapes"] <= outcome["firstContacts"] <= carries:
                    raise ValueError("Invalid first-contact accounting")
                if not 0 <= outcome["longGains"] <= carries:
                    raise ValueError("Invalid long-gain accounting")
    encode_selected([row["move"] for row in rows])
    return rows


def measure(cases, rule):
    means = []
    for row in cases:
        incoming, outgoing = (row[profile][rule] for profile in ("incoming", "outgoing"))
        diff = incoming["yards"] - outgoing["yards"]
        means.append({"priorGap": row["move"]["priorGap"], "profileGap": diff / row["carries"]})
    return fmean(row["profileGap"] for row in means), TRANSFERS.slope(means, "priorGap", "profileGap")


def uncertainty(groups, rule):
    random = Random(314381)
    distributions = [[], []]
    for _ in range(4000):
        rows = [row for seed in random.choices(SEEDS, k=len(SEEDS)) for row in groups[seed]]
        left, right = measure(rows, "released"), measure(rows, rule)
        for values, old, new in zip(distributions, left, right):
            if old is not None and new is not None:
                values.append(new - old)
    for values in distributions:
        values.sort()
    return [[values[int(p * (len(values) - 1))] for p in (.025, .975)] for values in distributions]


def report(directory):
    data = read_same_plays(directory)
    cases = [row for row in data if row["carries"] > 0]
    grouped = {seed: [row for row in cases if row["move"]["seed"] == seed] for seed in SEEDS}
    if not all(grouped.values()):
        raise ValueError("All eight careers need covered plays")
    released_handoffs = sum(row["move"]["actualCarries"] for row in data)
    assert released_handoffs == 32_510
    copies = sum(row["carries"] for row in cases)
    per_year = Counter()
    for row in cases:
        per_year[row["move"]["age"]] += row["carries"]

    print("# Incoming and outgoing lead backs on identical released handoffs\n")
    print(f"The released ledgers supply {len(data)} moves and {released_handoffs:,} incoming handoffs. "
          f"The called-handoff resolver replays {copies:,} snaps across {len(cases)} moves. "
          "Only the released outcomes advance the original careers. Each replay uses the same called "
          "formation, defending roster, incoming player's slot and pre-play draw. The released career must retain "
          "the snap as an official running-back handoff before the replay is counted. The outgoing profile "
          "uses his skills at his final charted handoff for that destination in the preceding season. "
          "Replacement skills take effect after the handoff is chosen. The study measures "
          "raw handoff yards before live-ball enforcement and later game decisions.\n")
    print("Covered handoffs by career season: " + ", ".join(f"{age}: {count:,}" for age, count in sorted(per_year.items())) + ".\n")
    print("| First-wrap rule | Incoming minus outgoing YPC | Change from released | Profile-gap slope per yard of prior advantage | Change from released |")
    print("| --- | ---: | ---: | ---: | ---: |")
    original = measure(cases, "released")
    for rule, label in RULES.items():
        estimates = measure(cases, rule)
        cells = []
        bounds = uncertainty(grouped, rule) if rule != "released" else (None, None)
        for estimate, base, interval in zip(estimates, original, bounds):
            cells.append(TRANSFERS.fmt(estimate))
            cells.append(TRANSFERS.fmt(estimate - base, interval) if estimate is not None and base is not None else "Unavailable")
        print(f"| {label} | {' | '.join(cells)} |")

    print("\nEach move contributes equally to the profile comparison. Intervals resample the eight careers. "
          "The comparison holds play selection, roster decisions and future possessions fixed.")


if __name__ == "__main__":
    command, directory = sys.argv[1:]
    {"prepare": prepare, "report": report}[command](Path(directory))
