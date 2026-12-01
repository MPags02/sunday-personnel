"""Summarize changes in adjusted net punting and team score margin with fixture-level intervals."""
from argparse import ArgumentParser
import json
from pathlib import Path
import random
import statistics


def bootstrap(differences):
    rng = random.Random(441)
    samples = sorted(statistics.fmean(rng.choices(differences, k=len(differences))) for _ in range(2000))
    return tuple(round(value, 2) for value in (statistics.fmean(differences), samples[50], samples[1949]))


def summarize(path):
    weeks = json.loads(path.read_text())
    assert len(weeks) == 17
    def punt(line):
        return (line["net"] - line["expectedNet"]) / line["punts"]
    def score(line, draws):
        return (line["points"] - line["allowed"]) / draws
    field, margin = [], []
    for week in weeks:
        a, b = week["original"], week["counterfactual"]
        field.append(punt(b) - punt(a))
        margin.append(score(b, week["draws"]) - score(a, week["draws"]))
    print(path.name, weeks[0]["staff"], weeks[0]["alternative"], "punt yards", bootstrap(field), "margin", bootstrap(margin))


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("reports", type=Path, nargs="+")
    for path in parser.parse_args().reports:
        summarize(path)
