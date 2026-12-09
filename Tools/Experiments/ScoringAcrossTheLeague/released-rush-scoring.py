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
        (16260995971, "2ebe585f6fb89367ef3ab22bf407a36893782eb4e4f9db38d0111eff34b7431f"),
        (16259687355, "96086591e4c71ec04b7387e4013c20c11ca3b74a113199edc0eb0f153df3937a"),
    ),
    (
        (16261200055, "7381ef3d1e8542a38cbe429b495e79370590dafe1648be2bfca41f8bb21eadb9"),
        (16260920360, "4afc07934e519c349c4f6cba9b7a4e884ff5d4303549cc4a52040e35333ac755"),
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

    print("# League scoring across the published rush update\n")
    print("Published 7b2b0ee4 and 88a531fe cover eight matched careers, 48 regular seasons and "
          "13,056 games per release. Each season contributes 544 club-games. The release includes "
          "pass timing, rush, protection and clock changes. Intervals resample the eight "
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
    print("Reproduced from [the paired rush-release replays](https://github.com/MPags02/sunday-personnel/actions/runs/48251401011). "
          "Download the four archive ZIPs by their pinned artifact IDs as `<id>.zip` and pass the containing directory to "
          "`released-rush-scoring.py`. The separate 48-calendar opening-season study checks individual club scores and possessions.")


if __name__ == "__main__":
    report(*(load(Path(sys.argv[1]), artifacts) for artifacts in ARTIFACTS))
