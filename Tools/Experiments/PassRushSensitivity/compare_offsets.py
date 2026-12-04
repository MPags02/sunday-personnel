"""Select a trial timing offset on development pressure rates."""

import argparse
import json
from pathlib import Path


TRIALS = ("1.5", "2")
OUTCOMES = (
    "pressureRate", "sackRate", "offenseSackSpread", "defenseSackSpread",
    "officialSackRate", "offenseOfficialSackSpread", "defenseOfficialSackSpread",
)


def controls(report):
    return {
        (cohort, attack): tuple(rates["1"]["mean"][key] for key in OUTCOMES[:4])
        for cohort, attacks in report["cohorts"].items()
        for attack, rates in attacks.items()
    }


def compare(reports):
    reference = reports[0]
    offsets = {}
    source_hashes = {}
    for report in reports:
        offset = report.get("trialProtectionOffset", 0)
        if offset in offsets or controls(report) != controls(reference):
            raise ValueError("Offsets must be distinct and share the same control rates.")
        if (report["engineRevision"], report["playsPerClubAndTrial"]) != (
            reference["engineRevision"], reference["playsPerClubAndTrial"]
        ):
            raise ValueError("Every trial must use the same engine revision and schedule.")
        source_hashes[offset] = report["sourceSHA256"]
        offsets[offset] = {
            sensitivity: {
                cohort: {
                    attack: {key: value for key, value in rates[sensitivity]["meanPairedChange"].items() if key in OUTCOMES}
                    for attack, rates in attacks.items()
                }
                for cohort, attacks in report["cohorts"].items()
            }
            for sensitivity in TRIALS
        }

    def development_error(offset, sensitivity):
        attacks = offsets[offset][sensitivity]["development"]
        return max(abs(changes["pressureRate"]) for changes in attacks.values())

    selected = {sensitivity: min(offsets, key=lambda offset: (development_error(offset, sensitivity), offset))
                for sensitivity in TRIALS}
    return {
        "engineRevision": reference["engineRevision"],
        "playsPerClubAndTrial": reference["playsPerClubAndTrial"],
        "selectedByDevelopmentPressure": selected,
        "sourceSHA256ByOffset": source_hashes,
        "trialsByOffset": offsets,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("reports", type=Path, nargs="+")
    args = parser.parse_args()
    reports = [json.loads(path.read_text()) for path in args.reports]
    args.output.write_text(json.dumps(compare(reports), indent=2, sort_keys=True) + "\n")


if __name__ == "__main__":
    main()
