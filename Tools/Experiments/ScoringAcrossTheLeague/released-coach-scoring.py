"""Report league scoring from the checksum-pinned #323 regular-season replays."""

from hashlib import sha256
from io import BytesIO
import json
from math import isclose
from pathlib import Path
from random import Random
from statistics import fmean
import sys
from zipfile import ZipFile

COHORTS = {
    "first-four": (381021, 381047, 381073, 381091),
    "second-four": (381107, 381131, 381163, 381191),
}
ARTIFACTS = (
    (
        (16131749666, "a5aef075e80d2f6267340198f61de6d61c2ab2dd6f32b2cfcd856b8ecb49c462"),
        (16132391809, "59d74c07dcfb0dc00542de569def8467cf015d7da522edc4b7c966841de66535"),
    ),
    (
        (16189914765, "534e8d8d7d22ce0311eb82aec57114ad44145b089b38ede1ace2352b33074863"),
        (16191544520, "8cff6ca8e16f9a2a17f6345eb4a70fd68ed0b30750ed8c95185ec0dd6c47f998"),
    ),
)
SEEDS = (*COHORTS["first-four"], *COHORTS["second-four"])
AGES = range(1, 7)
CLUB_GAMES = 32 * 17


def load(root, artifacts):
    seasons = {}
    for (cohort, seeds), (artifact, digest) in zip(COHORTS.items(), artifacts, strict=True):
        data = (root / f"{artifact}.zip").read_bytes()
        if sha256(data).hexdigest() != digest:
            raise ValueError(f"Unexpected checksum for artifact {artifact}")
        with ZipFile(BytesIO(data)) as archive:
            member = f"{cohort}.jsonl"
            if archive.namelist() != [member]:
                raise ValueError(f"Unexpected files in artifact {artifact}")
            rows = [json.loads(line) for line in archive.read(member).splitlines()]
        actual = [(row["seed"], row["season"]) for row in rows]
        if actual != [(seed, age) for seed in seeds for age in AGES]:
            raise ValueError(f"Unexpected seasons in artifact {artifact}")
        for key, row in zip(actual, rows, strict=True):
            report = row["report"]
            backfield = report["backfield"]
            if report["games"] * 2 != CLUB_GAMES or backfield["clubGames"] != CLUB_GAMES:
                raise ValueError(f"Incomplete regular season at {key}")
            points = backfield["pointsPerClubGame"] * CLUB_GAMES
            if points <= 0 or not isclose(points, round(points), rel_tol=0, abs_tol=1e-8):
                raise ValueError(f"Could not recover integer points at {key}")
            seasons[key] = (round(points), report["opening"])
    return seasons


def paired_cell(deltas):
    generator = Random(123)
    samples = sorted(fmean(generator.choices(deltas, k=len(deltas))) for _ in range(20_000))
    return f"{fmean(deltas):+.3f} [{samples[500]:+.3f}, {samples[19_499]:+.3f}]"


def report(before, after):
    for seed in SEEDS:
        if before[seed, 1][1] != after[seed, 1][1]:
            raise ValueError(f"Opening roster skill totals differ for seed {seed}")

    print("# League scoring after the head-coach release\n")
    print("Published 26b041c2 and d4bd4074 cover eight matched careers, 48 regular seasons and "
          "13,056 games per release. Each season contributes 544 club-games. The revisions include "
          "other intervening changes as well as the head-coach release. Intervals resample the eight "
          "matched careers 20,000 times.\n")
    print("| Career seasons | Before points per club-game | After points per club-game | Paired change [95% interval] |")
    print("| --- | ---: | ---: | ---: |")
    for label, ages in [(str(age), (age,)) for age in AGES] + [("All six", AGES)]:
        series = [
            [fmean(arm[seed, age][0] for age in ages) / CLUB_GAMES for seed in SEEDS]
            for arm in (before, after)
        ]
        old, new = series
        changes = [b - a for a, b in zip(old, new, strict=True)]
        print(f"| {label} | {fmean(old):.3f} | {fmean(new):.3f} | {paired_cell(changes)} |")

    growth = [[(arm[seed, 6][0] - arm[seed, 1][0]) / CLUB_GAMES for seed in SEEDS]
              for arm in (before, after)]
    old, new = growth
    changes = [b - a for a, b in zip(old, new, strict=True)]
    print(f"\nSeason six minus season one was {fmean(old):+.3f} before and {fmean(new):+.3f} after. "
          f"The paired change in that trend was {paired_cell(changes)} points per club-game.")
    print("\nThe retained data contains league scoring totals. Club-by-club scoring tails and the "
          "possession diagnostics require the separate #123 game records. The issue's reference "
          "range for the 2022–2025 NFL seasons is 21.77 to 23.01 points per club-game.\n")
    print("Reproduced from [the pre-coach cohort](https://github.com/MPags02/sunday-personnel/actions/runs/47979909257) "
          "and [the coach-release cohort](https://github.com/MPags02/sunday-personnel/actions/runs/48110218533). "
          "Download the four artifact ZIPs by their pinned numeric IDs as `<id>.zip` and pass "
          "the containing directory to `released-coach-scoring.py`.")


if __name__ == "__main__":
    report(*(load(Path(sys.argv[1]), artifacts) for artifacts in ARTIFACTS))
