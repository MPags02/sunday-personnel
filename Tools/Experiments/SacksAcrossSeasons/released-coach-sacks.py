"""Compare official sack rates before and after the published coach release."""

import argparse
from hashlib import sha256
from io import BytesIO
from pathlib import Path
from runpy import run_path
from zipfile import ZipFile


BEFORE = {
    "first-four": "a5aef075e80d2f6267340198f61de6d61c2ab2dd6f32b2cfcd856b8ecb49c462",
    "second-four": "59d74c07dcfb0dc00542de569def8467cf015d7da522edc4b7c966841de66535",
}
comparison = run_path(str(Path(__file__).with_name("released-personnel-sacks.py")))


def open_before(root):
    for cohort, digest in BEFORE.items():
        archived = (root / f"{cohort}-before.zip").read_bytes()
        if sha256(archived).hexdigest() != digest:
            raise ValueError(f"Unexpected pre-coach cohort archive: {cohort}")
        member = f"{cohort}.jsonl"
        directory = root / f"career-trends-released-420-{cohort}"
        directory.mkdir(exist_ok=True)
        with ZipFile(BytesIO(archived)) as archive:
            if archive.namelist() != [member]:
                raise ValueError(f"Unexpected files in the pre-coach archive: {cohort}")
            (directory / member).write_bytes(archive.read(member))
    return comparison["prior"]["load"](root, "released-420")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inputs", type=Path, help="folder with the two pinned archives and new career cohorts")
    root = parser.parse_args().inputs
    before = open_before(root)
    after = comparison["prior"]["load"](root, "released-coach")
    for arm in (before, after):
        if len(arm) != 48 or sum(season["games"] for season in arm.values()) != 13_056:
            raise ValueError("Each release must contain 48 complete regular seasons")
    print("# Sack rates after the coach release\n")
    print("The pre-coach engine matches published 26b041c2. The coach arm uses published d4bd4074. "
          "Both arms have eight matching career seeds and 13,056 games. "
          "Sack rate uses official sacks divided by pass attempts plus sacks. Intervals resample careers.\n")
    comparison["render"](before, after)


if __name__ == "__main__":
    main()
