"""Check equivalent packed-career reads and summarize paired Apple measurements."""
from argparse import ArgumentParser
import json
from math import isfinite
from pathlib import Path
import plistlib
import shutil
from statistics import median


def fixtures(root: Path, career: str) -> None:
    original = root / "30" / f"{career}.career"
    with original.open("rb") as source:
        saved = plistlib.load(source)
    assert saved["version"] == 8
    for field in ("intact", "vault", "retiredHistory"):
        dynasty = dict(saved["dynasty"])
        if field == "vault":
            assert dynasty["vault"]
            dynasty["vault"] = bytes([0])
        if field == "retiredHistory":
            retired = dict(dynasty["retiredHistory"])
            payload = retired["payload"]
            retired["payload"] = bytes([payload[0] ^ 1]) + payload[1:]
            dynasty["retiredHistory"] = retired
        destination = root / f"check-{field}"
        destination.mkdir()
        primary = destination / f"{career}.career"
        if field == "intact":
            shutil.copyfile(original, primary)
        else:
            with primary.open("wb") as output:
                plistlib.dump(dict(saved, dynasty=dynasty), output, fmt=plistlib.FMT_BINARY)
        shutil.copyfile(original, destination / f"{career}.backup")


def compare(root: Path) -> None:
    for age in (2, 30):
        groups = {}
        for arm in ("baseline", "candidate"):
            rows = [json.loads((root / f"{age}-{arm}-{pair}.json").read_text()) for pair in range(1, 7)]
            if any(row["label"] != arm or row["books"] <= 0 for row in rows):
                raise ValueError(f"Unexpected arm or missing archived books at age {age}")
            groups[arm] = rows
        if len({row["books"] for rows in groups.values() for row in rows}) != 1:
            raise ValueError(f"Archived book counts differ at age {age}")
        for metric in ("openSeconds", "retainedAfter", "peakAtOpen", "readSeconds"):
            baseline, candidate = ([row[metric] for row in rows] for rows in groups.values())
            if any(not isfinite(value) or value <= 0 for value in (*baseline, *candidate)):
                raise ValueError(f"Invalid measurement for {age}/{metric}")
            print(json.dumps({"age": age, "metric": metric, "baselineMedian": median(baseline),
                              "candidateMedian": median(candidate),
                              "pairedMedian": median(right - left for left, right in zip(baseline, candidate))}))


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    modes = parser.add_subparsers(dest="mode", required=True)
    fixture_parser = modes.add_parser("fixtures")
    fixture_parser.add_argument("root", type=Path)
    fixture_parser.add_argument("career")
    modes.add_parser("compare").add_argument("root", type=Path)
    args = parser.parse_args()
    if args.mode == "fixtures":
        fixtures(args.root, args.career)
    else:
        compare(args.root)
