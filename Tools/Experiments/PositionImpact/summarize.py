from collections import Counter, defaultdict
import json
from random import Random
import sys


def totals(row):
    receiving, offense, defense = row["receiving"], row["offense"], row["defense"]
    scored, allowed = row["pointsFor"], row["pointsAgainst"]
    return Counter(
        games=1,
        wins=1 if scored > allowed else 0.5 if scored == allowed else 0,
        points_for=scored,
        points_against=allowed,
        throws=receiving["throwsWithTarget"],
        called_passes=receiving["calledPasses"],
        first_reads=receiving["playerFirstReads"],
        player_targets=receiving["playerTargets"],
        player_catches=receiving["playerCatches"],
        player_receiving_yards=receiving["playerYards"],
        player_air_yards=receiving["playerAirYards"],
        charted_player_targets=receiving["chartedPlayerTargets"],
        first_targets=receiving["playerFirstTargets"],
        second_targets=receiving["playerSecondTargets"],
        outlet_targets=receiving["playerOutletTargets"],
        pass_yards=receiving["totalPassYards"],
        rushing_yards=offense["yards"],
        rushing_attempts=offense["carries"],
        player_carries=offense["selectedPlayerCarries"],
        player_rushing_yards=offense["selectedPlayerYards"],
        player_contact_marks=offense["selectedContactMarks"],
        player_yards_after_contact=offense["selectedYardsAfterContact"],
        rushing_yards_allowed=defense["yards"],
        rushing_attempts_faced=defense["carries"],
        contact_marks=defense["firstContactMarks"],
        yards_before_contact=defense["yardsToFirstContact"],
        yards_after_contact=defense["yardsAfterFirstContact"],
        first_contacts=defense["selectedFirstContacts"],
        missed_first_contacts=defense["selectedMissedFirstContacts"],
        climbs=defense["selectedClimbs"],
        climbs_sealed=defense["selectedClimbsSealed"],
    )


def read_calendar_totals(lines):
    fixtures = defaultdict(dict)
    for line in lines:
        if not line.strip():
            continue
        row = json.loads(line)
        key = tuple(row[field] for field in ("seed", "fixture", "club", "position"))
        arm = row["ratings"]
        if arm in fixtures[key]:
            raise ValueError(f"Duplicate arm {arm} for {key}")
        fixtures[key][arm] = row
    if not fixtures:
        raise ValueError("No matched games in input")

    expected = set(next(iter(fixtures.values())))
    if not {"baseline", "elite"}.issubset(expected):
        raise ValueError("Each fixture requires baseline and elite rows")
    calendars = defaultdict(Counter)
    for key, arms in sorted(fixtures.items()):
        if set(arms) != expected:
            raise ValueError(f"Different rating arms for {key}")
        identities = {(row["opponent"], row["home"], row["player"]) for row in arms.values()}
        if len(identities) != 1:
            raise ValueError(f"Unmatched opponent, venue, or starter for {key}")
        seed, _, _, position = key
        for arm, row in arms.items():
            calendars[position, arm, seed].update(totals(row))
    return calendars


def combine(tallies):
    total = Counter()
    for tally in tallies:
        total.update(tally)
    return total


def metrics(total):
    def ratio(numerator, denominator, scale=1):
        return total[numerator] * scale / total[denominator] if total[denominator] else None

    return {
        "wins_per_17_games": ratio("wins", "games", 17),
        "point_margin_per_game": (total["points_for"] - total["points_against"]) / total["games"],
        "first_read_share_pct": ratio("first_reads", "called_passes", 100),
        "target_share_pct": ratio("player_targets", "throws", 100),
        "first_target_share_pct": ratio("first_targets", "throws", 100),
        "second_target_share_pct": ratio("second_targets", "throws", 100),
        "outlet_target_share_pct": ratio("outlet_targets", "throws", 100),
        "team_yards_per_throw": ratio("pass_yards", "throws"),
        "player_receiving_yards_per_target": ratio("player_receiving_yards", "player_targets"),
        "player_catch_pct": ratio("player_catches", "player_targets", 100),
        "player_air_yards_per_target": ratio("player_air_yards", "charted_player_targets"),
        "player_carries_per_game": ratio("player_carries", "games"),
        "player_yards_per_carry": ratio("player_rushing_yards", "player_carries"),
        "player_yards_after_contact_per_marked_carry": ratio("player_yards_after_contact", "player_contact_marks"),
        "team_yards_per_carry": ratio("rushing_yards", "rushing_attempts"),
        "opponent_yards_per_carry": ratio("rushing_yards_allowed", "rushing_attempts_faced"),
        "opponent_yards_before_first_contact": ratio("yards_before_contact", "contact_marks"),
        "opponent_yards_after_first_contact": ratio("yards_after_contact", "contact_marks"),
        "player_first_contacts_per_100_carries": ratio("first_contacts", "rushing_attempts_faced", 100),
        "player_first_contact_escape_pct": ratio("missed_first_contacts", "first_contacts", 100),
        "player_climbs_sealed_pct": ratio("climbs_sealed", "climbs", 100),
    }


def difference(treatment, baseline):
    after, before = metrics(treatment), metrics(baseline)
    return {
        metric: after[metric] - value if value is not None and after[metric] is not None else None
        for metric, value in before.items()
    }


def intervals(treatment, baseline, mechanism):
    if len(baseline) < 2:
        return {}
    seeds = sorted(baseline)
    selected = ("wins_per_17_games", "point_margin_per_game", mechanism)
    samples = {metric: [] for metric in selected}
    random = Random(327)
    for _ in range(2000):
        drawn = random.choices(seeds, k=len(seeds))
        delta = difference(combine(treatment[seed] for seed in drawn), combine(baseline[seed] for seed in drawn))
        for metric in selected:
            if delta[metric] is not None:
                samples[metric].append(delta[metric])
    bounds = {}
    for metric, observations in samples.items():
        if len(observations) != 2000:
            continue
        observations.sort()
        bounds[metric] = [observations[49], observations[1949]]
    return bounds


def summarize(lines):
    calendars = read_calendar_totals(lines)
    grouped = defaultdict(dict)
    for (position, arm, seed), tally in calendars.items():
        grouped[position, arm][seed] = tally

    report = {}
    for position, arm in sorted(grouped):
        if arm == "baseline":
            continue
        baseline, treatment = grouped[position, "baseline"], grouped[position, arm]
        mechanism = "opponent_yards_per_carry" if position == "LB" else "target_share_pct"
        before, after = combine(baseline.values()), combine(treatment.values())
        report.setdefault(position, {})[arm] = {
            "calendars": len(baseline),
            "paired_games": before["games"],
            "baseline": metrics(before),
            "delta": difference(after, before),
            "calendar_bootstrap_95_pct": intervals(treatment, baseline, mechanism),
        }
    return report


if __name__ == "__main__":
    try:
        json.dump(summarize(sys.stdin), sys.stdout, indent=2, sort_keys=True)
        print()
    except ValueError as error:
        sys.exit(str(error))
