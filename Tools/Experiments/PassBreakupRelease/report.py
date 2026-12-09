import json
import sys
from collections import Counter
from pathlib import Path

SEEDS = [30601, 30602, 30603, 30611, 30612, 30613]
SCALARS = (
    "games", "incompletions", "throwaways", "spikes", "drops",
    "creditedIncompletions", "tippedInterceptions", "interceptions", "defendedPlays",
)
GROUPS = ("breakupsByPosition", "breakupsByContact", "incompletionsByDepth", "breakupsByDepth")


def load_calendars(filename):
    calendars = json.loads(Path(filename).read_bytes())
    assert [calendar["seed"] for calendar in calendars] == SEEDS
    for calendar in calendars:
        assert calendar["games"] == len(calendar["fixtures"]) == 272
        assert len(calendar["rosters"]) == 32
        assert sum(calendar["breakupsByPosition"].values()) == (
            calendar["creditedIncompletions"] + calendar["tippedInterceptions"]
        )
        assert sum(calendar["breakupsByContact"].values()) == calendar["creditedIncompletions"]
        assert calendar["defendedPlays"] == calendar["creditedIncompletions"] + calendar["interceptions"]
        for depth, count in calendar["breakupsByDepth"].items():
            assert count <= calendar["incompletionsByDepth"][depth]
    return calendars


def summarize(calendars):
    totals = {key: sum(calendar[key] for calendar in calendars) for key in SCALARS}
    for key in GROUPS:
        counts = Counter()
        for calendar in calendars:
            counts.update(calendar[key])
        totals[key] = counts
    return totals


def metrics(totals):
    team_games = totals["games"] * 2
    breakups = totals["creditedIncompletions"] + totals["tippedInterceptions"]
    return [
        (totals["defendedPlays"] + totals["tippedInterceptions"]) / team_games,
        totals["defendedPlays"] / team_games,
        100 * totals["creditedIncompletions"] / totals["incompletions"],
        breakups / team_games,
        breakups * 17 / team_games,
    ]


def main(before_path, after_path):
    before, after = map(load_calendars, (before_path, after_path))
    for prior, current in zip(before, after):
        assert prior["fixtures"] == current["fixtures"], f"Fixture mismatch in {prior['seed']}"
        assert prior["rosters"] == current["rosters"], f"Opening-roster mismatch in {prior['seed']}"

    prior, current = map(summarize, (before, after))
    print("# Released pass-breakup credits after #572\n")
    print("The published engines at `7b2b0ee4` and `88a531fe` replayed the same six 272-game "
          "opening-roster calendars. Each of the 1,632 fixtures and each opening roster matched. "
          "The observer reconciled the credited defender on every breakup and interception to the player lines, "
          "verified breakup film identity, and reconciled official incompletions.\n")
    print("| Measure | Before #572 | After #572 | #378 NFL benchmark |")
    print("| --- | ---: | ---: | ---: |")
    measures = [
        ("Official breakup and interception credits per team-game", "4.1", ".3f"),
        ("Distinct defended plays per team-game", "", ".3f"),
        ("Incompletions with a credited breakup", "30%", ".2f"),
        ("Official breakups per team-game", "", ".3f"),
        ("Official breakups per 17 team-games", "~70 per team-season", ".1f"),
    ]
    for (label, nfl, precision), old, new in zip(measures, metrics(prior), metrics(current)):
        unit = "%" if precision == ".2f" else ""
        print(f"| {label} | {old:{precision}}{unit} | {new:{precision}}{unit} | {nfl} |")
    print("\nThe player-credit count can include two defenders when a rusher tips a pass to a teammate "
          "for an interception. The Box Score counts that snap once. The 17-game rate is an "
          "opening-roster projection. The original season-line benchmark used settled careers.\n")

    print("| Event total | Before #572 | After #572 |")
    print("| --- | ---: | ---: |")
    for label, key in [
        ("Official incompletions", "incompletions"), ("Clock spikes", "spikes"),
        ("Throwaways", "throwaways"), ("Receiver drops", "drops"),
        ("Credited incompletions", "creditedIncompletions"), ("Interceptions", "interceptions"),
        ("Tips with a separate breakup credit", "tippedInterceptions"),
    ]:
        print(f"| {label} | {prior[key]:,} | {current[key]:,} |")

    print("\n| Defender position | Before breakups | After breakups | After share |")
    print("| --- | ---: | ---: | ---: |")
    old_positions, new_positions = prior["breakupsByPosition"], current["breakupsByPosition"]
    for position in sorted(old_positions.keys() | new_positions.keys()):
        share = new_positions[position] / new_positions.total()
        print(f"| {position} | {old_positions[position]:,} | {new_positions[position]:,} | {share:.1%} |")

    print("\n| Named-target depth | Before credited incompletions | After credited incompletions |")
    print("| --- | ---: | ---: |")
    for depth in ("behind", "short", "intermediate", "deep"):
        rates = []
        for arm in (prior, current):
            credited, attempts = arm["breakupsByDepth"][depth], arm["incompletionsByDepth"][depth]
            rates.append(f"{credited:,} / {attempts:,} ({credited / attempts:.1%})")
        print(f"| {depth} | {' | '.join(rates)} |")

    print("\n| Seed | Before breakups per team-game | After breakups per team-game |")
    print("| --- | ---: | ---: |")
    for old, new in zip(before, after):
        print(f"| {old['seed']} | {metrics(old)[3]:.3f} | {metrics(new)[3]:.3f} |")


if __name__ == "__main__":
    main(*sys.argv[1:])
