"""Run the Port Union field comparison against an optimized, testable Windows build.

First run replay_competing_starter_jobs.py with --out. In a Swift developer
PowerShell use: python Tools/compare_competing_starter_field.py SAVES PRODUCTS
where PRODUCTS contains PersonnelCore.swiftmodule and PersonnelCore.objlib.
"""
import argparse
from collections import defaultdict
import json
from pathlib import Path
import random
from statistics import mean
import subprocess
from tempfile import TemporaryDirectory


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("saves", type=Path)
    parser.add_argument("products", type=Path)
    parser.add_argument("--seeds", type=int, default=48)
    args = parser.parse_args()
    if args.seeds <= 0:
        parser.error("--seeds must be positive")
    objects = sorted((args.products / "PersonnelCore.objlib").glob("*.o"))
    if not objects or not (args.products / "PersonnelCore.swiftmodule").exists():
        parser.error("Use the Release-windows-x86_64 directory from a testable SwiftPM build")

    source = Path(__file__).with_name("CompetingStarterJobs.swift")
    with TemporaryDirectory() as directory:
        runner = Path(directory) / "compare.exe"
        subprocess.run(["swiftc", "-O", "-I", args.products, source, *objects, "-o", runner], check=True)
        result = subprocess.run([runner, args.saves / "original/after-week-one",
                                 args.saves / "second-offer/after-week-one", str(args.seeds)],
                                stdout=subprocess.PIPE, encoding="utf-8", check=True,
                                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))

    margins = defaultdict(dict)
    excluded = []
    for row in result.stdout.splitlines():
        fields = row.split("\t")
        if fields[0] == "Excluded":
            excluded.append(row)
        elif fields[0] == "Fixture":
            _, week, branch, count, total, _ = fields
            margins[branch][int(week)] = int(total) / int(count)
    if not margins["original"]:
        raise ValueError("No eligible game was played")
    summary = {}
    for branch in ("safety", "linebacker", "both", "whole"):
        weeks = sorted(margins["original"].keys() & margins[branch].keys())
        differences = [margins[branch][w] - margins["original"][w] for w in weeks]
        rng = random.Random(41827)
        draws = sorted(mean(rng.choices(differences, k=len(weeks))) for _ in range(7000))
        summary[branch] = {"fixtures": len(weeks), "difference": round(mean(differences),2),
                           "fixture_interval_95": [round(draws[175],2),round(draws[-176],2)]}
    print(json.dumps({"paired_seeds_per_fixture": args.seeds, "margin_per_game": summary,
                      "excluded": excluded}, indent=2))


if __name__ == "__main__":
    main()
