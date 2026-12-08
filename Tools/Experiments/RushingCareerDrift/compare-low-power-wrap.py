"""Compare a first-wrap trial with the verified released career replays."""

from hashlib import sha256
import importlib.util
from io import BytesIO
from pathlib import Path
import random
from statistics import fmean
import subprocess
import sys
from tarfile import open as open_tar
from zipfile import ZipFile

folder = Path(__file__).resolve().parent
sys.path.insert(0, str(folder.parent / "RunningBackImpact"))


def study(name, file):
    spec = importlib.util.spec_from_file_location(name, file)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


moves = study("move_model", folder.parent / "RunningBackImpact" / "compare-moves.py")
source = study("career_model", folder / "compare-escape-careers.py")
reference = {
    "first-four": (
        16159445882,
        "a183ff3b44b2d26f1c92852d47d77ee29dae6e1e481012ae27461dfbcf85ddda",
        "866245efa13a76e3036536173818c5bda83e17b38ec3df702ff47834e0d9fbd6",
    ),
    "second-four": (
        16157914437,
        "05c24d8485b32ecefbe64bf89229400d6248a0403fa37216f090750dd410cdfa",
        "949289e160e02c23db1d887c5c216ade807ee2b29f490de41df192d1914c1ad2",
    ),
}


def unpack_bundle(data, destination, cohort):
    names = [f"{cohort}.jsonl", f"{cohort}-lead.jsonl"]
    destination.mkdir(parents=True)
    with open_tar(fileobj=BytesIO(data), mode="r:gz") as packed:
        if packed.getnames() != names:
            raise ValueError(f"Unexpected {cohort} files in the bundle")
        for name in names:
            payload = packed.extractfile(name).read()
            (destination / name).write_bytes(payload)


def load_control(destination):
    for cohort, (artifact, expected, ledger_hash) in reference.items():
        url = f"repos/MPags02/sunday-personnel/actions/artifacts/{artifact}/zip"
        upload = subprocess.check_output(["gh", "api", url])
        if sha256(upload).hexdigest() != expected:
            raise ValueError(f"The released {cohort} artifact checksum changed")
        name = f"lead-back-{cohort}.tar.gz"
        with ZipFile(BytesIO(upload)) as archive:
            if archive.namelist() != [name]:
                raise ValueError(f"Unexpected {cohort} reference content")
            unpack_bundle(archive.read(name), destination / f"career-trends-released-474-{cohort}", cohort)
        raw = (destination / f"career-trends-released-474-{cohort}" / f"{cohort}.jsonl").read_bytes()
        if sha256(raw).hexdigest() != ledger_hash:
            raise ValueError(f"The released {cohort} season ledger changed")


def transfers(root, arm, minimum):
    linked = {}
    for cohort in moves.COHORTS:
        directory = root / f"career-trends-{arm}-{cohort}"
        linked.update(moves.validate(directory / f"{cohort}.jsonl", directory / f"{cohort}-lead.jsonl", cohort))
    return {seed: moves.transitions(seasons, minimum)[0] for seed, seasons in linked.items()}


def slope_by_seed(rows, seeds):
    sample = [row for seed in seeds for row in rows[seed]]
    return moves.slope(sample, "adjustedPriorQualityGap", "adjustedClubYPCChange")


def differences(control, trial):
    seeds = list(control)
    rng = random.Random(314381)
    deltas = []
    for _ in range(10_000):
        draw = rng.choices(seeds, k=len(seeds))
        before, after = (slope_by_seed(rows, draw) for rows in (control, trial))
        if before is not None and after is not None:
            deltas.append(after - before)
    if not deltas:
        raise ValueError("No paired transfer slopes")
    deltas.sort()
    return [deltas[int(q * (len(deltas) - 1))] for q in (.025, .975)]


def show(root, summary):
    print("# Below-neutral power on the first running-back wrap")
    print()
    print("Both layouts use the same eight six-season calendars and verify 13,056 regular-season games each.")
    print("Identical opening roster skill totals are required. The trial only changes the first fitted or climbing wrap.")
    print()
    print("| Age | Metric | Released | Trial | Paired change and 95% interval |")
    print("| ---: | --- | ---: | ---: | ---: |")
    for age in (1, 6):
        for name in ("Club rushing spread", "Bottom-quartile YPC", "Running-back YPC", "20+ gains per 100 carries",
                     "Points per club-game", "Fumbles per 100 carries"):
            m = summary["seasonEffects"][age][name]
            print(f"| {age} | {name} | {m['control']:.3f} | {m['trial']:.3f} | {moves.fmt(m['mean'], m['interval'])} |")
    print()
    print("| Minimum carries | Released transfers and slope | Trial transfers and slope | Paired slope change and 95% interval |")
    print("| ---: | ---: | ---: | ---: |")
    for minimum in (80, 100, 150):
        old = transfers(root, "released-474", minimum)
        new = transfers(root, "escape-trial", minimum)
        left = slope_by_seed(old, list(old))
        right = slope_by_seed(new, list(new))
        assert left is not None and right is not None
        print(f"| {minimum} | {sum(map(len, old.values()))}, {left:+.3f} | {sum(map(len, new.values()))}, {right:+.3f} | "
              f"{moves.fmt(right - left, differences(old, new))} |")
    print()
    print("The slopes describe the same situation-adjusted transfer association as the original audit. Transferring backs "
          "can differ between the two engines. The paired intervals resample the same career seeds, allowing roster and "
          "personnel decisions to evolve normally within each career.")


if __name__ == "__main__":
    downloads, root = map(Path, sys.argv[1:3])
    load_control(root)
    for cohort in reference:
        bundle = (downloads / f"lead-back-{cohort}.tar.gz").read_bytes()
        unpack_bundle(bundle, root / f"career-trends-escape-trial-{cohort}", cohort)
    before = source.load(root, "released-474")
    after = source.load(root, "escape-trial")
    result = source.report(before, after)
    show(root, result)
