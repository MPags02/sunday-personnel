"""Report paired field effects and resample scheduled fixtures as clusters."""
import argparse
from collections import Counter
import json
from pathlib import Path
import random
import statistics


def summarize(path):
    rows = json.loads(path.read_text())
    draws = rows[0]["draws"]
    assert len(rows) == 17 and all(row["draws"] == draws for row in rows)
    def margin(totals):
        return totals["points"] - totals["allowed"]
    differences = [(margin(row["counterfactual"]) - margin(row["original"])) / draws for row in rows]
    rng = random.Random(8761)
    resampled = sorted(statistics.fmean(rng.choices(differences, k=len(rows))) for _ in range(2000))
    print(path.name, rows[0]["staff"], "vs", rows[0]["alternative"])
    print("Alternative margin per game", round(statistics.fmean(differences), 2),
          "fixture interval", round(resampled[50], 2), round(resampled[1949], 2))
    for variant in ("original", "counterfactual"):
        totals, players = Counter(), {}
        for row in rows:
            totals.update({key: value for key, value in row[variant].items() if key != "returningPlayers"})
            for name, counts in row[variant]["returningPlayers"].items():
                players.setdefault(name, Counter()).update(counts)
        print(variant, "per team game", {k: round(v / (len(rows) * draws), 2) for k, v in totals.items()})
        print("Returning players per complete schedule", {p: {k: round(v / draws, 2) for k, v in line.items()}
                                                          for p, line in players.items()})


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reports", type=Path, nargs="+")
    for report in parser.parse_args().reports:
        summarize(report)
