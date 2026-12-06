from collections import Counter, defaultdict
import json
from pathlib import Path
import sys

STAGES = (
    "week start", "waivers", "practice recruitment", "reserve review", "contract extensions",
    "trade desk", "market", "practice invitations", "before kickoff", "postgame availability", "week end",
)
ROSTER_LISTS = ("active", "injured", "practice", "waivers")
ENGINES = ("earlier", "latest")


def identity(player):
    return player["id"], player["name"], player["age"]


def players(rows):
    indexed = {identity(row): row for row in rows}
    if len(indexed) != len(rows):
        raise ValueError("Duplicate receiver identity within one roster list")
    return indexed


def classify(snapshot):
    groups = defaultdict(list)
    for field in ROSTER_LISTS:
        for person in players(snapshot[field]):
            groups[person].append(field)
    return {person: "+".join(fields) for person, fields in groups.items()}


def load_trace(path, engine, controls):
    seasons = json.loads(Path(path).read_text())
    by_seed = {str(season["selection"]["seed"]): season for season in seasons}
    assert len(seasons) == len(by_seed) == 4 and by_seed.keys() == controls.keys()
    for seed, season in by_seed.items():
        assert season["engine"] == engine
        fixtures = season["kickoff"]
        assert sorted((game["result"] for game in fixtures), key=lambda result: result["fixture"]) == controls[seed]
        assert len(fixtures) == len({game["week"] for game in fixtures}) == 17
        schedule = [(row["week"], row["stage"]) for row in season["snapshots"]]
        assert schedule == [(1, "opening")] + [(week, stage) for week in range(1, 19) for stage in STAGES]
    return by_seed


def roster_before_kickoff(season):
    starts, transitions = {}, defaultdict(list)
    last = {}
    for row in season["snapshots"]:
        current = classify(row)
        for person in sorted(last.keys() | current.keys()):
            previous, state = last.get(person, "elsewhere"), current.get(person, "elsewhere")
            if previous != state:
                transitions[person].append((row["week"], row["stage"], previous, state))
        if row["stage"] == "before kickoff":
            starts[row["week"]] = current
        last = current
    return starts, transitions


def first_three_healthy(game):
    return [row for row in game["receivers"] if row["weeksOut"] == 0][:3]


def paired_detail(earlier, latest):
    selection = earlier["selection"]
    assert selection == latest["selection"] and earlier["year"] == latest["year"]
    assert earlier["managedClub"] == latest["managedClub"]
    arms = {"earlier": earlier, "latest": latest}
    opens = {name: players(season["snapshots"][0]["active"]) for name, season in arms.items()}
    games = {name: {game["week"]: game for game in season["kickoff"]} for name, season in arms.items()}
    assert games["earlier"].keys() == games["latest"].keys()
    stages = {arm: roster_before_kickoff(season) for arm, season in arms.items()}

    totals = {}
    for arm, other in (("earlier", "latest"), ("latest", "earlier")):
        gaps = defaultdict(list)
        states = Counter()
        opening_sources = Counter()
        top_three = 0
        for week, game in sorted(games[arm].items()):
            opposing = games[other][week]
            for field in ("fixture", "opponent"):
                assert game["result"][field] == opposing["result"][field]
            depth = players(game["receivers"])
            missing = depth.keys() - players(opposing["receivers"]).keys()
            kickoff_top = {identity(row) for row in first_three_healthy(game)}
            top_three += len(missing & kickoff_top)
            other_start, other_transitions = stages[other]
            for person in sorted(missing):
                state = other_start[week].get(person, "elsewhere")
                states[state] += 1
                opening = ("both opening rosters" if person in opens[other] else "this opening roster") \
                    if person in opens[arm] else "after opening"
                opening_sources[opening] += 1
                transitions = [event for event in other_transitions.get(person, ())
                               if event[0] < week or (event[0] == week and event[1] in ("opening", *STAGES[:9]))]
                gaps[person].append({
                    "week": week, "grade": depth[person]["grade"], "weeksOut": depth[person]["weeksOut"],
                    "otherState": state, "lastOtherMoveBeforeKickoff": transitions[-1] if transitions else None,
                })

        _, own_transitions = stages[arm]
        _, other_transitions = stages[other]
        people = []
        for person, weeks in sorted(gaps.items(), key=lambda item: (-len(item[1]), item[0])):
            all_moves = own_transitions.get(person, [])
            other_moves = other_transitions.get(person, [])
            relevant = {}
            for engine, moves in ((arm, all_moves), (other, other_moves)):
                relevant[engine] = [move for move in arms[engine]["transactions"]
                                    if moves and person[0] in (move.get("playerIDs") or [])]
            people.append({
                "id": person[0], "name": person[1], "age": person[2], "exclusiveKickoffs": weeks,
                "moves": {arm: all_moves, other: other_moves}, "transactions": relevant,
            })
        totals[arm] = {
            "exclusiveReceiverFixtures": sum(states.values()),
            "exclusiveTopThreeHealthyReceiverFixtures": top_three,
            "otherState": dict(states),
            "openingSource": dict(opening_sources),
            "people": people,
        }
    return {
        "seed": selection["seed"], "club": selection["name"], "managedClub": earlier["managedClub"],
        "year": earlier["year"], "openingReceivers": {arm: len(group) for arm, group in opens.items()},
        "sharedOpeningReceivers": len(opens["earlier"].keys() & opens["latest"].keys()),
        "directions": totals,
    }


if __name__ == "__main__":
    control_file, earlier_file, latest_file = sys.argv[1:]
    controls = json.loads(Path(control_file).read_text())
    earlier = load_trace(earlier_file, "earlier", controls["earlier"])
    latest = load_trace(latest_file, "latest", controls["latest"])
    assert earlier.keys() == latest.keys()
    report = [paired_detail(earlier[seed], latest[seed]) for seed in sorted(earlier.keys())]
    print(json.dumps(report, indent=2, sort_keys=True))
