"""Summarize the saved equal-seed game pairs, resampling opponents rather than games."""
import argparse
from pathlib import Path
import json
import random
from statistics import mean


def summarize(rows):
    played = [row for row in rows if row["samples"]]
    result = {}
    for name in played[0]["football"]:
        gains = []
        for row in played:
            actual = row["football"]["original"]
            choice = row["football"][name]
            gains.append((choice["points"] - choice["allowed"] - actual["points"] + actual["allowed"]) / row["samples"])
        rng = random.Random(551783)
        distribution = sorted(mean(rng.choices(gains, k=len(gains))) for _ in range(4000))
        result[name] = {"marginChangePerGame": mean(gains), "interval": [distribution[100], distribution[3899]]}
    return {"fixtures": len(played), "replicationsPerAlternative": sum(row["samples"] for row in played), "comparisons": result}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("results", type=Path)
    print(json.dumps(summarize(json.loads(parser.parse_args().results.read_bytes())), indent=2))
