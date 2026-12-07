import json
import math
import statistics
import sys
from pathlib import Path

AGES = (1, 10, 20, 30)
PHASES = ("scheduled", "injuryReview", "offseason")
ARMS = ("released", "rosterReuse")
OFFSEASON = ("retention", "openFreeAgency", "sixBiddingRounds", "openDraft", "gmDraft",
             "exhibitions", "cutdown", "openingDay")
WORKLOAD = ("year", "week", "freeAgents", "injuryReviewClubs")
PAIRS = 4


def positive_seconds(value):
    return isinstance(value, (int, float)) and math.isfinite(value) and value > 0


def verify(trial, phase):
    expected = set(OFFSEASON) if phase == "offseason" else {"advanceWeek"}
    assert trial["steps"].keys() == expected, trial
    assert all(positive_seconds(value) for value in trial["steps"].values())
    assert all(positive_seconds(value) for value in trial["gmPicks"])
    if phase != "offseason":
        assert not trial["gmPicks"]
        assert trial["week"] == (5 if phase == "scheduled" else 8)


def paired(values):
    reference, treatment = values
    differences = [after - before for before, after in zip(reference, treatment)]
    return {"releasedMedian": statistics.median(reference),
            "rosterReuseMedian": statistics.median(treatment),
            "pairedMedianChange": statistics.median(differences),
            "pairsFaster": sum(value < 0 for value in differences)}


def summary(directory):
    result = {}
    for age in AGES:
        result[age] = {}
        for phase in PHASES:
            phase_dir = directory / f"age-{age}" / phase
            metadata = json.loads((phase_dir / "checkpoint.json").read_text())
            version = metadata["version"]
            if age == 30:
                assert version == 8, metadata
            arms = []
            jobs = [phase_dir / f"{arm}-{pair}.json" for arm in ARMS for pair in range(1, PAIRS + 1)]
            for arm_index in range(len(ARMS)):
                trials = [json.loads(job.read_text()) for job in jobs[arm_index * PAIRS:(arm_index + 1) * PAIRS]]
                for trial in trials:
                    verify(trial, phase)
                arms.append(trials)
            reference = arms[0][0]
            assert all(all(trial[key] == reference[key] for key in WORKLOAD) and
                       len(trial["gmPicks"]) == len(reference["gmPicks"]) for arm in arms for trial in arm)
            assert len(metadata["settledCareerSHA256"]) == 64
            steps = {}
            for step in reference["steps"]:
                steps[step] = paired([[trial["steps"][step] for trial in arm] for arm in arms])
            steps["workloadTotal"] = paired([[sum(trial["steps"].values()) for trial in arm] for arm in arms])
            if reference["gmPicks"]:
                steps["meanGMAction"] = paired([[statistics.fmean(trial["gmPicks"]) for trial in arm] for arm in arms])
                steps["finalGMAction"] = paired([[trial["gmPicks"][-1] for trial in arm] for arm in arms])
            result[age][phase] = {**metadata, **{key: reference[key] for key in WORKLOAD},
                                  "gmActions": len(reference["gmPicks"]), "pairs": PAIRS, "seconds": steps}
    return result


if __name__ == "__main__":
    root = Path(sys.argv[1])
    report = summary(root)
    (root / "age-curve.json").write_text(json.dumps(report, indent=2, sort_keys=True) + "\n")
    for year, phases in report.items():
        print(f"Season {year}")
        for phase, data in phases.items():
            headline = ("advanceWeek",) if phase != "offseason" else (
                "sixBiddingRounds", "meanGMAction", "finalGMAction", "workloadTotal"
            )
            print(f"  {phase} ({data['pairs']} matched pairs, save v{data['version']}):")
            for name in headline:
                if name in data["seconds"]:
                    values = data["seconds"][name]
                    print(f"    {name}: {values['releasedMedian']:.3f} s released, "
                          f"{values['rosterReuseMedian']:.3f} s roster reuse, "
                          f"{values['pairedMedianChange']:+.3f} s paired")
