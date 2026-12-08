"""Require matching drafts before summarizing non-overlapping draft phase timings."""
import argparse
import json
from collections import defaultdict
from pathlib import Path
from statistics import median


def compare(root):
    print("# Prepared draft veteran costs by GM turn\n")
    print("Three pairs at each age used the same checkpoint and produced byte-identical complete drafts.")
    print("Phase times exclude calls attributed to another measured phase. Samples come from one seeded career.\n")
    for age in (1, 30):
        cohorts = defaultdict(list)
        for pair in range(1, 4):
            plain, traced = [json.loads((root / f"{age}-{side}-{pair}.json").read_text())
                             for side in ("plain", "traced")]
            if plain["picks"] != traced["picks"] or not plain["turns"] or not traced["turns"]:
                raise ValueError(f"Draft differs at age {age}, pair {pair}")
            controls, measured = plain["turns"], traced["turns"]
            if len(controls) != len(measured):
                raise ValueError(f"GM turn count differs at age {age}, pair {pair}")
            for baseline, trace in zip(controls, measured):
                if baseline["slot"] != trace["slot"] or baseline["final"] != trace["final"]:
                    raise ValueError(f"GM turn identity differs at age {age}, pair {pair}")
                if baseline["phases"] or "Advance rival selections" not in trace["phases"]:
                    raise ValueError(f"Wrong instrumentation for age {age}, pair {pair}")
                if baseline["elapsed"] <= 0 or trace["elapsed"] <= 0:
                    raise ValueError("Invalid elapsed time")
                phases = trace["phases"]
                used = sum(item["nanoseconds"] for item in phases.values())
                if used > trace["elapsed"] or any(item["calls"] <= 0 for item in phases.values()):
                    raise ValueError("Draft phase accounting is inconsistent")
                cohorts["Final turn" if trace["final"] else "Ordinary turns"].append((baseline, trace, used))
        for group in ("Ordinary turns", "Final turn"):
            if not cohorts[group]:
                raise ValueError(f"Missing {group} at age {age}")
            records = cohorts[group]
            print(f"## Age {age} — {group}\n")
            print(f"{len(records)} matched turns. "
                  f"Plain median {median(old['elapsed'] for old, _, _ in records) / 1e6:.3f} ms. "
                  f"Profiled median {median(new['elapsed'] for _, new, _ in records) / 1e6:.3f} ms.\n")
            phase_times = defaultdict(int)
            phase_calls = defaultdict(int)
            for _, measured, used in records:
                for phase, result in measured["phases"].items():
                    phase_times[phase] += result["nanoseconds"]
                    phase_calls[phase] += result["calls"]
                phase_times["Time outside named phases"] += measured["elapsed"] - used
            if age == 30 and group == "Ordinary turns":
                required = {"Prepare veteran pool", "Prepare club quote roster", "Rank eligible veterans",
                            "Quote as club", "Quote as agent", "Check veteran offer appeal",
                            "Read contract priorities", "Count past titles", "Read public film"}
                if missing := required - phase_calls.keys():
                    raise ValueError(f"Missing mature veteran timings: {sorted(missing)}")
            total = sum(record["elapsed"] for _, record, _ in records)
            print("| Phase | Mean ms per turn | Share of measured turn time | Call count |")
            print("| --- | ---: | ---: | ---: |")
            for phase in sorted(phase_times, key=phase_times.get, reverse=True):
                ns = phase_times[phase]
                calls = phase_calls.get(phase, "—")
                print(f"| {phase} | {ns / len(records) / 1e6:.3f} | {ns / total * 100:.2f}% | {calls} |")
            print()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path)
    compare(parser.parse_args().root)
