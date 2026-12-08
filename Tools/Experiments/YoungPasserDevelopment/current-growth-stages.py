"""Compare archived quarterback grades and passing outcomes across adjacent seasons."""
from collections import defaultdict
from pathlib import Path
from random import Random
from runpy import run_path
from statistics import correlation, mean
import sys

PASSER = run_path(str(Path(__file__).with_name("current-release-passer.py")))
PRESSURE = PASSER["PRESSURE"]


def young_pairs(ledger):
    pairs = []
    for (seed, offset), entry in sorted(ledger.items()):
        prior = ledger.get((seed, offset - 1))
        if prior is None:
            continue
        previous = {row["id"]: row for row in prior["passers"] if row["attempts"] >= 200}
        for after in entry["passers"]:
            before = previous.get(after["id"])
            if before is None or after["attempts"] < 200 or not 22 <= after["age"] <= 24:
                continue
            identity = str(after["id"])
            assert after["age"] == before["age"] + 1 and entry["year"] == prior["year"] + 1
            state_before = PRESSURE["state"](prior["dropbackFilm"][identity], "all", True)
            state_after = PRESSURE["state"](entry["dropbackFilm"][identity], "all", True)
            assert state_before is not None and state_after is not None
            pressure = PRESSURE["compare"](state_before, state_after)
            before_grade, after_grade = before.get("openingOverall"), after.get("openingOverall")
            retained, closing = before.get("afterAnnualOverall"), before["closingOverall"]
            stages = None
            if before_grade is not None and retained is not None and after_grade is not None:
                assert all(type(grade) is int for grade in (before_grade, closing, retained, after_grade))
                stages = (closing - before_grade, retained - before_grade,
                          after_grade - retained, after_grade - before_grade)
                assert stages[1] + stages[2] == stages[3]
            pairs.append({
                "seed": seed,
                "same_starter": len(before["clubs"]) == 1 and before["clubs"] == after["clubs"]
                                and before.get("openingDepth") == after.get("openingDepth") == 1,
                "rookie": before["rookie"],
                "gain": PASSER["any_a"](after) - PASSER["any_a"](before),
                "stages": stages,
                "exposure": pressure[9],
                "response": pressure[10],
            })
    return pairs


def interval(pairs, field):
    career = defaultdict(list)
    for pair in pairs:
        career[pair["seed"]].append(pair[field])
    rng = Random(390)
    totals = [(len(values), sum(values)) for _, values in sorted(career.items())]
    draws = []
    for _ in range(6000):
        sample = rng.choices(totals, k=len(totals))
        draws.append(sum(total for _, total in sample) / sum(n for n, _ in sample))
    draws.sort()
    return f"{mean(pair[field] for pair in pairs):+.3f} [{draws[150]:+.3f}, {draws[5849]:+.3f}]"


def complete(pairs):
    return [pair for pair in pairs if pair["stages"] is not None]


def main(paths):
    ledgers = [PASSER["validate"](Path(path)) for path in paths]
    earlier, current = map(young_pairs, ledgers)
    assert (len(earlier), len(current)) == (80, 101)
    assert tuple(round(mean(row["gain"] for row in pairs), 3) for pairs in (earlier, current)) == (.553, .533)
    assert sum(pair["same_starter"] for pair in earlier) == 63
    assert sum(pair["same_starter"] for pair in current) == 73
    print("# When young quarterbacks gain ratings")
    print()
    print("Each engine covers 54 complete seasons and 14,688 games. Adjacent seasons require at least "
          "200 official attempts in each year and an age of 22–24 in the second year. Film totals "
          "reconcile to every official passing line. The grades are true engine ratings.")
    print()
    print("| Release / cohort | Complete grades / qualifying pairs | Opening to regular-season close | "
          "Opening to retention | Retention to next opening | Opening to next opening | ANY/A change |")
    print("| --- | ---: | ---: | ---: | ---: | ---: | ---: |")
    for label, pairs in (("Earlier release", earlier), ("Current release", current)):
        for name, subset in (("All young qualifiers", pairs),
                             ("Same club, opening QB1 both years", [p for p in pairs if p["same_starter"]]),
                             ("After a rookie year", [p for p in pairs if p["rookie"]]),
                             ("After a non-rookie year", [p for p in pairs if not p["rookie"]])):
            rows = complete(subset)
            ratings = [mean(values) for values in zip(*(p["stages"] for p in rows))]
            assert abs(sum(ratings[1:3]) - ratings[3]) < 1e-10
            stages = " | ".join(f"{value:+.2f}" for value in ratings)
            print(f"| {label}, {name} | {len(rows)} / {len(subset)} | {stages} | {interval(rows, 'gain')} |")
    print()
    print("The closing grade includes temporary in-season development. At retention the engine restores "
          "the season-start skills before calculating annual development. The opening-to-close figure "
          "shows the preview and is excluded from the sum of the two next-opening changes.")
    print()
    print("| Current-release net grade gain | Pairs | ANY/A change | Pressure exposure contribution | "
          "Sacks per pressure contribution |")
    print("| --- | ---: | ---: | ---: | ---: |")
    rows = complete(current)
    groups = (("At most one point", [row for row in rows if row["stages"][3] <= 1]),
              ("Two or three points", [row for row in rows if 2 <= row["stages"][3] <= 3]),
              ("At least four points", [row for row in rows if row["stages"][3] >= 4]))
    assert sum(len(group) for _, group in groups) == len(rows)
    for label, group in groups:
        print(f"| {label} | {len(group)} | {interval(group, 'gain')} | "
              f"{mean(p['exposure'] for p in group):+.3f} pp | {mean(p['response'] for p in group):+.3f} pp |")
    print()
    for label, cohort in (("All young qualifiers with complete grades", rows),
                          ("Same-club opening starters", [p for p in rows if p["same_starter"]])):
        r = correlation([p["stages"][3] for p in cohort], [p["gain"] for p in cohort])
        print(f"- {label}: correlation of net grade gain and ANY/A change {r:+.3f} across {len(cohort)} pairs.")
    print()
    print("Brackets are 95% career-bootstrap intervals. The pressure columns partition the change in sack "
          "rate on charted dropbacks, including scrambles. The grade bins describe joint changes. "
          "The data follow actual club, opponent, roster and play-call changes through each season.")
    print()
    print("Reproduce from the six checked inputs in [the current release report](current-release-passer-results.md) "
          "with `python3 current-growth-stages.py EARLIER_DIRECTORY CURRENT_DIRECTORY`.")


if __name__ == "__main__":
    main(sys.argv[1:])
