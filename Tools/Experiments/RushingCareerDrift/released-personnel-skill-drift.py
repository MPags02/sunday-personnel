"""Reconcile six seasons of rushing skill samples and roster movement."""
import argparse
from math import isclose
from pathlib import Path
from runpy import run_path
from statistics import fmean

HERE = Path(__file__).resolve().parent
prior = run_path(str(HERE / "released-personnel-comparison.py"))
SEEDS = prior["SEEDS"]
load = prior["prior"]["load"]
estimate = prior["estimate"]
ARMS = ("released-474", "released-420")
ORIGINS = ("opening roster", "later draft", "undrafted rookie pool", "other arrival")
SKILLS = (
    ("carrier RB", ("RB",), "speed"),
    ("carrier RB", ("RB",), "power"),
    ("blocking OL", ("OT", "OG", "C"), "power"),
    ("blocking OL", ("OT", "OG", "C"), "technique"),
    ("run defense DT", ("DT",), "power"),
    ("run defense EDGE", ("EDGE",), "technique"),
    ("run defense LB", ("LB",), "awareness"),
    ("run defense LB", ("LB",), "technique"),
)


def entry(section, group, trait):
    row = section.get(group, {})
    return row.get("count", 0), row.get(trait, 0.0)


def combine(section, groups, trait):
    rows = [entry(section, group, trait) for group in groups]
    return sum(count for count, _ in rows), sum(total for _, total in rows)


def require_equal(observed, expected, description):
    if not isclose(observed, expected, rel_tol=1e-10, abs_tol=1e-8):
        raise ValueError(f"{description}: {observed} does not reconcile to {expected}")


def checked_origins(season, group, trait):
    samples = season["actualSkills"]
    count, total = entry(samples, group, trait)
    if count <= 0:
        raise ValueError(f"No on-field samples for {group} {trait}")
    cohorts = [entry(samples, f"{group} · {origin}", trait) for origin in ORIGINS]
    require_equal(sum(n for n, _ in cohorts), count, f"{group} origin counts")
    require_equal(sum(s for _, s in cohorts), total, f"{group} origin skill total")
    return count, total, cohorts


def snap_split(opening, mature, group, trait):
    n0, s0, before = checked_origins(opening, group, trait)
    n1, s1, after = checked_origins(mature, group, trait)
    mix = within = 0.0
    for (c0, t0), (c1, t1) in zip(before, after):
        if c0 == c1 == 0:
            continue
        # An absent cohort has no observed mean. Attribute its entry or exit to exposure.
        mean0 = t0 / c0 if c0 else t1 / c1
        mean1 = t1 / c1 if c1 else t0 / c0
        mix += (c1 / n1 - c0 / n0) * fmean((mean0, mean1))
        within += (mean1 - mean0) * fmean((c0 / n0, c1 / n1))
    delta = s1 / n1 - s0 / n0
    require_equal(mix + within, delta, f"{group} snap exposure and within-origin change")
    return delta, mix, within


def change_units(old, new, raw_skill_delta, player_count_delta=0):
    n0, s0 = old
    n1, s1 = new
    if min(n0, n1) <= 0:
        raise ValueError("Roster position was empty at an endpoint")
    midpoint_skill = fmean((s0 / n0, s1 / n1))
    return (raw_skill_delta - midpoint_skill * player_count_delta) / fmean((n0, n1))


def roster_split(records, seed, groups, trait):
    parts = [0.0] * 5
    for age in range(1, 6):
        season, following = records[seed, age], records[seed, age + 1]
        start = combine(season["opening"], groups, trait)
        end = combine(season["end"], groups, trait)
        next_start = combine(following["opening"], groups, trait)
        common, growth = combine(season["seasonGrowth"], groups, trait)
        retained, retention_growth = combine(season["offseasonGrowth"], groups, trait)
        if not (0 < common <= min(start[0], end[0]) and 0 < retained <= end[0]):
            raise ValueError(f"Invalid retained roster counts for {seed}, season {age}, {groups}")
        arrivals, new_skill = combine(season["arrivals"], groups, trait)
        departures, lost_skill = combine(season["departed"], groups, trait)
        season_total = change_units(start, end, end[1] - start[1], end[0] - start[0])
        offseason_total = change_units(end, next_start, next_start[1] - end[1], next_start[0] - end[0])
        during = change_units(start, end, growth)
        retention = change_units(end, next_start, retention_growth)
        later_mix = change_units(end, next_start, new_skill - lost_skill, arrivals - departures)
        contributions = (during, season_total - during, retention, later_mix,
                         offseason_total - retention - later_mix)
        parts = [prior_value + contribution for prior_value, contribution in zip(parts, contributions)]
    n0, s0 = combine(records[seed, 1]["opening"], groups, trait)
    n1, s1 = combine(records[seed, 6]["opening"], groups, trait)
    delta = s1 / n1 - s0 / n0
    require_equal(sum(parts), delta, f"Season-one to season-six roster changes for {seed}, {groups}")
    return (delta, *parts)


def render(baseline, released):
    prior["confirm_pairing"](baseline, released)
    print("| On-field skill | Earlier drift | #420 drift | #420 share change | #420 within-origin change | Paired drift change [95% interval] |")
    print("| --- | ---: | ---: | ---: | ---: | ---: |")
    for group, _, trait in SKILLS:
        old, new = ([snap_split(rows[seed, 1], rows[seed, 6], group, trait) for seed in SEEDS]
                    for rows in (baseline, released))
        old_delta = fmean(row[0] for row in old)
        new_delta, mix, within = map(fmean, zip(*new))
        interval = estimate(new_row[0] - old_row[0] for old_row, new_row in zip(old, new))
        print(f"| {group} {trait} | {old_delta:+.3f} | {new_delta:+.3f} | {mix:+.3f} | {within:+.3f} | {interval} |")

    print()
    print("| #420 roster skill | Opening day drift | Same players in-season | In-season turnover | Same players at retention | Post-retention turnover | Other offseason movement |")
    print("| --- | ---: | ---: | ---: | ---: | ---: | ---: |")
    for _, roster, trait in SKILLS:
        # Check both releases even though the component breakdown reports the current one.
        for seed in SEEDS:
            roster_split(baseline, seed, roster, trait)
        values = map(fmean, zip(*(roster_split(released, seed, roster, trait) for seed in SEEDS)))
        label = "OL" if len(roster) == 3 else roster[0]
        print(f"| {label} {trait} | " + " | ".join(f"{value:+.3f}" for value in values) + " |")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifacts", type=Path, help="directory holding the four unpacked career cohorts")
    args = parser.parse_args()
    render(*(load(args.artifacts, arm) for arm in ARMS))


if __name__ == "__main__":
    main()
