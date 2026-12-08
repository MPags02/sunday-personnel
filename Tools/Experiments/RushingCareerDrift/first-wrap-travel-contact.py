"""Attribute the recorded first-wrap-travel result using the existing paired replays."""

import argparse
from hashlib import sha256
from io import BytesIO
from math import isclose
from pathlib import Path
from runpy import run_path
from statistics import fmean
from zipfile import ZipFile

here = Path(__file__).resolve().parent
contact = run_path(str(here / "contact-depth.py"))
seeds = contact["SEEDS"]
origins = ("opening roster", "later draft", "undrafted rookie pool", "other arrival")
artifacts = {
    "released-coach": (
        (16189914765, "534e8d8d7d22ce0311eb82aec57114ad44145b089b38ede1ace2352b33074863"),
        (16191544520, "8cff6ca8e16f9a2a17f6345eb4a70fd68ed0b30750ed8c95185ec0dd6c47f998"),
    ),
    "first-wrap-travel": (
        (16192917374, "f4d1e46fbc2f264bba71b8cb7dd99dc03295ca64543cfd69ae86ad0680c142e7"),
        (16191274911, "e1b81c908787c48922a26ecb72f3d3d1b843da219dd986b39eba76317c5d7f76"),
    ),
}


def load(root, arm):
    for cohort, (artifact, digest) in zip(("first-four", "second-four"), artifacts[arm], strict=True):
        data = (root / f"{artifact}.zip").read_bytes()
        if sha256(data).hexdigest() != digest:
            raise ValueError(f"Wrong digest for {artifact}")
        member = f"{cohort}.jsonl"
        directory = root / f"career-trends-{arm}-{cohort}"
        directory.mkdir(exist_ok=True)
        with ZipFile(BytesIO(data)) as archive:
            if archive.namelist() != [member]:
                raise ValueError(f"Unexpected archive members in {artifact}")
            (directory / member).write_bytes(archive.read(member))
    return contact["load"](root, arm)


def escaped_yardage(first, sixth):
    samples = []
    for age in (first, sixth):
        groups = [age["rushing"][kind] for kind in contact["HANDOFFS"]]
        escaped = [group["byFirstContact"].get("escaped", {}) for group in groups]
        total_runs = sum(group["runs"] for group in groups)
        runs = sum(group.get("chartedDistance", 0) for group in escaped)
        yards = sum(group.get("yardsAfterContact", 0) for group in escaped)
        if not 0 < runs <= total_runs:
            raise ValueError("Recorded escapes fall outside the corresponding handoff count")
        samples.append((runs / total_runs, yards / runs))
    (before_rate, before_yards), (after_rate, after_yards) = samples
    frequency = (after_rate - before_rate) * fmean((before_yards, after_yards))
    distance = (after_yards - before_yards) * fmean((before_rate, after_rate))
    return frequency, distance


def later_skill_mix(opening, latest, role, trait):
    before = opening["actualSkills"][role]
    actual = latest["actualSkills"]
    after = actual[role]
    groups = [actual[f"{role} · {origin}"] for origin in origins if f"{role} · {origin}" in actual]
    if sum(group["count"] for group in groups) != after["count"] or not isclose(
            sum(group[trait] for group in groups), after[trait], abs_tol=1e-6):
        raise ValueError(f"Origin sample does not reconcile for {role} {trait}")
    original = actual[f"{role} · opening roster"]
    original_mean = original[trait] / original["count"]
    before_mean = before[trait] / before["count"]
    after_mean = after[trait] / after["count"]
    difference_among_original = original_mean - before_mean
    difference_from_replacements = after_mean - original_mean
    original_share = 100 * original["count"] / after["count"]
    return after_mean - before_mean, difference_among_original, difference_from_replacements, original_share


def report(released, trial):
    for seed in seeds:
        if released[seed, 1]["opening"] != trial[seed, 1]["opening"]:
            raise ValueError(f"Opening roster differs in seed {seed}")
    before, after = ({key: contact["handoff"](row) for key, row in arm.items()} for arm in (released, trial))

    print("# Where the first-wrap travel trial lost yards\n")
    print("Eight matched careers cover 48 regular seasons and 13,056 games per arm. The released engine is "
          "d4bd4074. The held a3cc2792 trial reduces the first fitted tackle's travel response to running-back power. "
          "Both arms use their observed handoffs and rosters. Intervals resample the eight paired careers.\n")
    print("| Yardage per handoff | Released season 1 | Released season 6 | Released change | Trial change | Additional trial change [95% interval] |")
    print("| --- | ---: | ---: | ---: | ---: | ---: |")
    for key in ("Yards per handoff", *contact["YARDAGE"]):
        old, new = [[arm[seed, 6][key] - arm[seed, 1][key] for seed in seeds] for arm in (before, after)]
        change = contact["cell"](contact["paired_estimate"]([b - a for a, b in zip(old, new, strict=True)]))
        opening, latest = [fmean(before[seed, age][key] for seed in seeds) for age in (1, 6)]
        print(f"| {key} | {opening:.3f} | {latest:.3f} | {fmean(old):+.3f} | {fmean(new):+.3f} | {change} |")

    print("\n| Component after escaped contact | Released change | Trial change | Additional trial change [95% interval] |")
    print("| --- | ---: | ---: | ---: |")
    split = []
    for original, summarized in ((released, before), (trial, after)):
        contributions = []
        for seed in seeds:
            parts = escaped_yardage(original[seed, 1], original[seed, 6])
            actual = summarized[seed, 6]["After escaped contact"] - summarized[seed, 1]["After escaped contact"]
            if not isclose(sum(parts), actual, abs_tol=1e-12):
                raise ValueError(f"Escaped-contact decomposition differs for {seed}")
            contributions.append(parts)
        split.append(tuple(zip(*contributions, strict=True)))
    for label, old, new in zip(("Frequency of recorded escapes per handoff", "Yards after each recorded escape"),
                               *split, strict=True):
        estimate = contact["paired_estimate"]([b - a for a, b in zip(old, new, strict=True)])
        print(f"| {label} | {fmean(old):+.3f} | {fmean(new):+.3f} | {contact['cell'](estimate)} |")

    print("\n| Contact measure | Released season 1 | Released season 6 | Released change | Trial change | Additional trial change [95% interval] |")
    print("| --- | ---: | ---: | ---: | ---: | ---: |")
    for key in ("Contact depth recorded (%)", "First-contact depth (yards)", "Contact at or behind line (%)",
                "No first-contact record (%)"):
        old, new = [[arm[seed, 6][key] - arm[seed, 1][key] for seed in seeds] for arm in (before, after)]
        change = contact["cell"](contact["paired_estimate"]([b - a for a, b in zip(old, new, strict=True)]))
        opening, latest = [fmean(before[seed, age][key] for seed in seeds) for age in (1, 6)]
        print(f"| {key} | {opening:.3f} | {latest:.3f} | {fmean(old):+.3f} | {fmean(new):+.3f} | {change} |")

    print("\n## Players on the recorded run snaps\n")
    print("The first three numeric columns split the released change into how the remaining original-roster "
          "players compare with the first season and how their replacements change the sixth-season mix. "
          "The original-player contrast includes who remained and how often they played.\n")
    print("| On-snap measure | Released change | Original-roster contrast | Sixth-season replacement mix | Original-roster sixth-season share | Trial change |")
    print("| --- | ---: | ---: | ---: | ---: | ---: |")
    roles = (
        ("Running-back power", "carrier RB", "power"),
        ("Running-back speed", "carrier RB", "speed"),
        ("Offensive line technique", "blocking OL", "technique"),
        ("Defensive tackle technique", "run defense DT", "technique"),
        ("Edge technique", "run defense EDGE", "technique"),
        ("Linebacker awareness", "run defense LB", "awareness"),
    )
    for label, role, trait in roles:
        old, new = [[later_skill_mix(arm[seed, 1], arm[seed, 6], role, trait) for seed in seeds]
                    for arm in (released, trial)]
        total, original, replacement, share = map(fmean, zip(*old, strict=True))
        if not isclose(total, original + replacement, abs_tol=1e-10):
            raise ValueError(f"Skill mix fails to reconcile for {role} {trait}")
        print(f"| {label} | {total:+.3f} | {original:+.3f} | {replacement:+.3f} | "
              f"{share:.1f}% | {fmean(row[0] for row in new):+.3f} |")

    yards = "Handoffs in contact breakdown"
    print(f"\nThe five yardage components reconcile to the observed total on every season in both arms. "
          f"The released arm tabulates {sum(row[yards] for row in before.values()):,.0f} handoffs and "
          f"the trial tabulates {sum(row[yards] for row in after.values()):,.0f}. A contact-depth split "
          "assigns yardage by the recorded marker. It cannot isolate the direct mechanical effect of "
          "the travel change from different rosters, calls or play situations.\n")
    print("Input ZIPs are pinned by ID and SHA-256 in the reducer. "
          "[Released replay](https://github.com/MPags02/sunday-personnel/actions/runs/48110218533) "
          "[Held trial](https://github.com/MPags02/sunday-personnel/actions/runs/48112303004)")


if __name__ == "__main__":
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("artifacts", type=Path, help="directory with the four pinned archives as <artifact ID>.zip")
    root = args.parse_args().artifacts
    report(*(load(root, arm) for arm in artifacts))
