"""Compare today's and two-year skill ranges at the same nominal coverage."""

import argparse
from collections import defaultdict
import json
from math import ceil, floor
from pathlib import Path
from statistics import mean, median, quantiles

from compare import HELD_OUT, TRAIN, cohort
from filed_projections import measurements, reference_groups

FRESH = (862071, 862187)


def fit(root, reports):
    residuals = defaultdict(list)
    for seed in TRAIN:
        other_classes = tuple(s for s in TRAIN if s != seed)
        reference = reference_groups(cohort(root, other_classes)[0])
        rows, _, _ = measurements(root, reports, (seed,), reference)
        for row in rows:
            radius = max(1, row["currentWidth"] / 2)
            for period, estimate, observed in [("today", "center", "today"), ("next", "expected", "after")]:
                error = (row[observed] - row[estimate]) / radius
                for key in [(period, row["skill"]), (period, "all")]:
                    residuals[key].append(error)
    estimates = {}
    for key, errors in residuals.items():
        if len(errors) >= 30:
            cuts = quantiles(errors, n=10, method="inclusive")
            estimates[key] = cuts[0], median(errors), cuts[-1]
    return estimates


def interval(estimate, radius, residuals):
    # The game displays whole rating points. Preserve outward rounding at each end.
    low, mid, high = residuals
    clamp = lambda x: min(99, max(0, x))
    return clamp(floor(estimate + low * radius)), clamp(estimate + mid * radius), clamp(ceil(estimate + high * radius))


def evaluate(root, files, seeds, reference, calibrated):
    observations, _, missed = measurements(root, files, seeds, reference)
    rows = []
    individuals = []
    for r in observations:
        item = {}
        bands = {}
        for period, estimate, observed in [("today", "center", "today"), ("next", "expected", "after")]:
            errors = calibrated.get((period, r["skill"]), calibrated[period, "all"])
            low, mid, high = interval(r[estimate], max(1, r["currentWidth"] / 2), errors)
            item[period + "Covered"] = low <= r[observed] <= high
            item[period + "Width"] = high - low
            item[period + "Error"] = abs(mid - r[observed])
            bands[period] = [low, high]
        item["narrowerFuture"] = item["nextWidth"] < item["todayWidth"]
        item["asFiledTodayErrorAgainstFuture"] = r["currentMidpointError"]
        rows.append((r, item))
        individuals.append({"seed": r["seed"], "name": r["name"], "skill": r["skill"], "filed": [r["low"], r["high"]],
                            "commonCoverageBands": bands, "secondSpring": round(r["after"], 2)})

    def summary(items):
        return {"observations": len(items), **{key: round(mean(item[key] for item in items), 3) for key in items[0]}}

    return {
        "prospects": len({(r["seed"], r["name"]) for r, _ in rows}),
        "notDraftedOrUnobserved": missed, "overall": summary([item for _, item in rows]),
        "byClass": {s: summary([item for r, item in rows if r["seed"] == s]) for s in seeds},
        "bySkill": {k: summary([item for r, item in rows if r["skill"] == k]) for k in sorted({r["skill"] for r, _ in rows})},
        "examples": individuals,
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("earlier_classes", type=Path)
    parser.add_argument("new_classes", type=Path)
    parser.add_argument("files", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    references = reference_groups(cohort(args.earlier_classes, TRAIN)[0])
    calibration = fit(args.earlier_classes, args.files)
    report = {"originalHoldout": evaluate(args.earlier_classes, args.files, HELD_OUT, references, calibration),
              "newClasses": evaluate(args.new_classes, args.files, FRESH, references, calibration)}
    args.output.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf8")
