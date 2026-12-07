"""Report paired contrasts across the full set of runner trait combinations."""
import json
from pathlib import Path
from statistics import fmean
import sys

from simulation import ARMS, STAGES


FACTORS = ("Power", "Speed", "Awareness")
COHORTS = {"Development": [31401, 31402, 31403], "Independent": [31411, 31412, 31413]}


def arm(traits):
    return "half" + "".join(traits) if traits else "opening"


def outcomes(row):
    return {
        "rawSpread": row["rawClubYPCSD"]["remaining"],
        "adjustedSpread": row["adjustedClubYPCSD"]["remaining"],
        "yardsPerCarry": row["backYPC"],
        "bottomQuartile": row["lowestQuartileClubYPC"],
        "points": row["pointsPerClubGame"],
        **row["clubVarianceByContactStage"],
    }


def calculate(data):
    seeds = data["seeds"]
    assert set(seeds) == {str(seed) for group in COHORTS.values() for seed in group}
    for row in seeds.values():
        assert set(row) == ARMS
        assert all(result["clubGames"] == 544 for result in row.values())
    summary = {}
    for name, group in COHORTS.items():
        rows = [seeds[str(seed)] for seed in group]
        result = {"opening": {}}
        fields = outcomes(rows[0]["opening"])
        result["opening"] = {field: fmean(outcomes(row["opening"])[field] for row in rows) for field in fields}
        for factor in FACTORS:
            comparison = []
            for row in rows:
                for mask in range(8):
                    subset = tuple(trait for index, trait in enumerate(FACTORS) if mask & (1 << index))
                    if factor not in subset:
                        added = tuple(trait for trait in FACTORS if trait == factor or trait in subset)
                        comparison.append((outcomes(row[arm(subset)]), outcomes(row[arm(added)])))
            assert len(comparison) == 4 * len(group)
            result[factor] = {field: fmean(after[field] - before[field] for before, after in comparison)
                              for field in fields}
        summary[name] = result
    return summary


def main():
    document = {}
    for filename in sys.argv[1:]:
        path = Path(filename)
        data = json.loads(path.read_text())
        document[path.stem] = {"engineRevision": data["engineRevision"], "cohorts": calculate(data)}
    for arm_name, report in document.items():
        print(f"## {arm_name} {report['engineRevision'][:8]}\n")
        for group, rows in report["cohorts"].items():
            print(f"### {group}\n")
            print("| Contrast | Raw spread | Adjusted spread | YPC | Bottom-quartile YPC | Points | Before contact variance | After contact variance | Other variance |")
            print("| --- |" + " ---: |" * 8)
            for name, result in rows.items():
                ordered = ("rawSpread", "adjustedSpread", "yardsPerCarry", "bottomQuartile", "points", *STAGES)
                metrics = [result[field] for field in ordered]
                sign = "" if name == "opening" else "+"
                print(f"| {name} | " + " | ".join(f"{value:{sign}.3f}" for value in metrics) + " |")
            print()
    output = Path(sys.argv[1]).with_name("trait-contrasts.json")
    output.write_text(json.dumps(document, indent=2, sort_keys=True) + "\n")


if __name__ == "__main__":
    main()
