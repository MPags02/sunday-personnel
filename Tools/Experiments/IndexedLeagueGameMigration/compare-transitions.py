"""Reconcile one seeded career's four successive archives on the exact V8 and deferred V9 writers."""
import argparse
import json
from math import isfinite
from pathlib import Path


def compare(root):
    previous = {"control": None, "candidate": None}
    rows = []
    for age in range(31, 35):
        pair = []
        for arm in previous:
            sample = json.loads((root / f"{age}-{arm}.json").read_text())
            if (sample["age"], sample["arm"]) != (age, arm):
                raise ValueError(f"Wrong checkpoint for {arm} age {age}")
            earlier = previous[arm]
            if earlier is not None and (sample["sourceBytes"], sample["sourceVersion"], sample["previousIndexedYears"]) != (
                earlier["weekTwoSaveBytes"], earlier["savedVersion"], earlier["indexedYears"]
            ):
                raise ValueError(f"Save chain disagrees for {arm} age {age}")
            if not all(isfinite(sample[key]) and sample[key] > 0 for key in ("rolloverSaveSeconds", "weekTwoSaveSeconds")):
                raise ValueError(f"Invalid save timing for {arm} age {age}")
            expected = set(sample["previousIndexedYears"]) | set(sample["newlyIndexedYears"])
            if set(sample["indexedYears"]) != expected or len(sample["newlyIndexedYears"]) > 2:
                raise ValueError(f"Indexed pages were dropped or exceeded the budget for {arm} age {age}")
            if (arm == "control" and expected) or (arm == "candidate" and not sample["newlyIndexedYears"]):
                raise ValueError(f"Unexpected conversion behavior for {arm} age {age}")
            pair.append(sample)
            previous[arm] = sample
        before, after = pair
        if before["archivedGames"] != after["archivedGames"] or before["calendarYear"] != after["calendarYear"]:
            raise ValueError(f"Calendar or game coverage differs at age {age}")
        if age == 31 and before["sourceBytes"] != after["sourceBytes"]:
            raise ValueError("The initial paired save differs")
        rows.append(pair)

    print("# Deferred V9 on four consecutive season transitions\n")
    print("Both writers started from the same 30-season V8 checkpoint and advanced through ordinary game play.")
    print("All four pairs reopened the same complete careers and archived games. Correlated timing comes from one career per arm.\n")
    print("| Career age | Newly indexed seasons | Total indexed seasons | V8 save bytes | Deferred save bytes | Rollover delta (s) | Following autosave delta (s) |")
    print("| ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
    for before, after in rows:
        print(f"| {before['age']} | {len(after['newlyIndexedYears'])} | {len(after['indexedYears'])} | "
              f"{before['rolloverSaveBytes']:,} | {after['rolloverSaveBytes']:,} | "
              f"{after['rolloverSaveSeconds'] - before['rolloverSaveSeconds']:+.3f} | "
              f"{after['weekTwoSaveSeconds'] - before['weekTwoSaveSeconds']:+.3f} |")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path)
    compare(parser.parse_args().root)
