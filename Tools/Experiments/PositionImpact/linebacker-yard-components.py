"""Account for all opposing handoff yards in the matched linebacker swaps."""
from pathlib import Path
from runpy import run_path
import sys

original = run_path(str(Path(__file__).with_name("summarize.py")))
SEEDS = set(range(32701, 32732, 2))
PROFILES = ("baseline", "awareness", "powerAndTechnique", "elite")


def report(records):
    totals = original["read_calendar_totals"](records)
    expected = {("LB", profile, seed) for profile in PROFILES for seed in SEEDS}
    if totals.keys() != expected or any(row["games"] != 17 for row in totals.values()):
        raise ValueError("Expected each linebacker profile in all 16 full calendars")

    def measure(profile):
        pooled = original["combine"](totals["LB", profile, seed] for seed in sorted(SEEDS))
        carries = pooled["rushing_attempts_faced"]
        marks = pooled["contact_marks"]
        total = pooled["rushing_yards_allowed"]
        before, after = pooled["yards_before_contact"], pooled["yards_after_contact"]
        assert 0 < marks <= carries
        return (total / carries, before / carries, after / carries, (total - before - after) / carries,
                100 * marks / carries, 100 * pooled["first_contacts"] / carries,
                100 * pooled["missed_first_contacts"] / pooled["first_contacts"] if pooled["first_contacts"] else 0)

    base = measure("baseline")
    print("# Linebacker position value on current main")
    print()
    print("Each profile covers the same 272 matched fixtures, with the selected starter, venue and opponent fixed within each game.")
    print("The game advances normally in every profile. Yard components are recorded by play outcome.")
    print()
    print("| Upgrade | Opponent YPC change | Before marked contact per carry | After marked contact per carry | Yards on unmarked carries per carry | Marked carries per 100 | Selected LB first contacts per 100 | Selected LB first-contact escapes (pp) |")
    print("| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
    names = {"awareness":"Awareness only", "powerAndTechnique":"Power and technique", "elite":"All elite skills"}
    for profile in PROFILES[1:]:
        changes = [after-before for after,before in zip(measure(profile),base)]
        assert abs(changes[0]-sum(changes[1:4])) < 1e-9
        print("| "+names[profile]+" | "+" | ".join(f"{value:+.3f}" for value in changes)+" |")
    print()
    print("The separate legacy summary includes game-margin results and calendar-cluster intervals.")

if __name__ == "__main__":
    with Path(sys.argv[1]).open() as source:
        report(source)
