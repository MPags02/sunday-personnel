import json
from pathlib import Path

import goal_line
import reduce

ROOT = Path(__file__).parent

def read_rows(path):
    return [json.loads(line) for line in path.read_text().splitlines()]


def rushing(path):
    all_results = reduce.simulation(path, 1)
    settled = reduce.simulation(path, 2)
    assert all_results["games"] == 4352 and settled["games"] == 3264
    rows = read_rows(path)
    points = sum(row["report"]["points"] for row in rows if row["season"] >= 2)
    return settled, points / (2 * settled["games"])


def fourth(path):
    identities, all_results = goal_line.simulation(path, 1)
    settled_ids, settled = goal_line.simulation(path, 2)
    assert all_results["games"] == 4352 and settled["games"] == 3264
    return identities, settled_ids, settled


before_rush, before_points = rushing(ROOT / "base-rush/seasons.jsonl")
only_rush, only_rush_points = rushing(ROOT / "rush-only/seasons.jsonl")
joint_rush, joint_points = rushing(ROOT / "joint/seasons.jsonl")
before_fixtures, before_settled, before_calls = fourth(ROOT / "base-fourth/games.jsonl")
only_fixtures, only_settled, only_calls = fourth(ROOT / "fourth-only/games.jsonl")
joint_fixtures, joint_settled, joint_calls = fourth(ROOT / "joint/games.jsonl")
assert before_fixtures == only_fixtures == joint_fixtures
assert before_settled == only_settled == joint_settled
assert round(before_points, 4) == before_calls["points_per_team_game"]
assert round(joint_points, 4) == joint_calls["points_per_team_game"]
for path, expected in [("base-rush", before_rush), ("rush-only", only_rush), ("joint", joint_rush)]:
    filename = "rushing.json" if path == "joint" else "settled.json"
    assert (ROOT / path / filename).read_text() == json.dumps(expected, indent=2) + "\n", path

print("## Fourth-and-goal decisions in seasons two through four\n")
print("| Situation | Published | #595 alone | Joint #595 and #594 | NFL 2022–24 |")
print("| --- | ---: | ---: | ---: | ---: |")
comparisons = [
    ("goal, 3–4", "38 / 127 (29.92%)"),
    ("ordinary one-score goal, 3–4", "18 / 76 (23.68%)"),
    ("goal, 5–9", "26 / 224 (11.61%)"),
    ("ordinary one-score goal, 5–9", "5 / 118 (4.24%)"),
]
for name, control in comparisons:
    bins = [arm["calls"][name] for arm in (before_calls, only_calls, joint_calls)]
    rates = [f"{row['tries']} / {row['snaps']} ({row['go_pct']:.2f}%)" for row in bins]
    print(f"| {name.capitalize()} | {' | '.join(rates)} | {control} |")
print()
print("## Designed runs from the 5–9 in seasons two through four\n")
print("| Measure | Published | #594 alone | Joint #595 and #594 | NFL 2022–24 |")
print("| --- | ---: | ---: | ---: | ---: |")
runs = [arm["byBand"]["5–9"] for arm in (before_rush, only_rush, joint_rush)]
metrics = [
    ("Carries", "carries", ",", "1,550"),
    ("Touchdown rate", "touchdownPct", ".2f", "13.23%"),
    ("No gain or a loss", "noGainPct", ".2f", "21.03%"),
    ("Yards per carry", "yardsPerCarry", ".3f", "2.612"),
    ("Gain of at least five yards", "fivePlusPct", ".2f", "24.71%"),
    ("Touchdown among gains of at least five", "fivePlusScoredPct", ".2f", "53.52%"),
    ("Fumbles lost", "fumblesLost", ",", ""),
]
for label, key, precision, nfl in metrics:
    unit = "%" if key.endswith("Pct") else ""
    rates = [f"{row[key]:{precision}}{unit}" for row in runs]
    print(f"| {label} | {' | '.join(rates)} | {nfl} |")
print()
print("| Starting spot | Published TD | #594 alone TD | Joint TD |")
print("| --- | ---: | ---: | ---: |")
for band in ("1", "2–4", "5–9", "10–14", "15–20"):
    rates = [f"{arm['byBand'][band]['touchdownPct']:.2f}%" for arm in (before_rush, only_rush, joint_rush)]
    print(f"| {band} | {' | '.join(rates)} |")
print()
print(f"Points per club-game were {before_points:.3f} on published main, "
      f"{only_calls['points_per_team_game']:.3f} with #595, {only_rush_points:.3f} with #594, "
      f"and {joint_points:.3f} with both queued reviews.")
