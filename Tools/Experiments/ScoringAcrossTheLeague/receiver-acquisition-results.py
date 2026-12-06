import json
from pathlib import Path
from random import Random
from statistics import mean
import sys

RELEASES = ("earlier", "latest")
ACQUISITIONS = {
    814355: {"id": 2013, "name": "Kwame Nelson", "week": 4},
    815140: {"id": 1411, "name": "Edgar Morales", "week": 6},
    913256: {"id": 2411, "name": "Charles Foster", "week": 4},
    914198: None,
}
WHOLE_EARLIER_RECEIVER_ROOM = 16 | 64 | 128 | 256
ARMS = ("laterRoster", "acquisitionOnly", "earlierReceivers")


def read(path):
    return json.loads(Path(path).read_text())


def by_seed(path, engine):
    rows = read(path)
    indexed = {row["selection"]["seed"]: row for row in rows}
    assert len(indexed) == len(rows) == 4 and indexed.keys() == ACQUISITIONS.keys()
    assert all(row["engine"] == engine for row in rows)
    return indexed


def kickoff_rows(seasons, scores):
    result = {}
    for seed, season in seasons.items():
        rows = season["kickoff"]
        assert sorted((row["result"] for row in rows), key=lambda row: row["fixture"]) == scores[str(seed)]
        games = {row["result"]["fixture"]: row for row in rows}
        assert len(games) == len(rows) == 17
        result[seed] = games
    return result


def control_arm(previous, anchor, mask, fixtures):
    arm, = [arm for arm in previous["arms"] if arm["anchor"] == anchor and arm["mask"] == mask]
    games = {game["result"]["id"]: game for game in arm["games"]}
    omitted = set(arm["omittedFixtures"])
    assert len(games) == len(arm["games"]) and len(omitted) == len(arm["omittedFixtures"])
    assert not games.keys() & omitted and games.keys() | omitted == fixtures
    return games


def expected_swap(acquisition, earlier, later):
    if acquisition is None or earlier["week"] < acquisition["week"]:
        return None, False
    donor = [row for row in earlier["receivers"] if row["weeksOut"] == 0]
    healthy = [row for row in later["receivers"] if row["weeksOut"] == 0]
    donors = [rank for rank, row in enumerate(donor)
              if (row["id"], row["name"]) == (acquisition["id"], acquisition["name"])]
    if not donors:
        return None, False
    first, = donors
    if not healthy:
        return None, True
    later_rank = min(first, len(healthy) - 1)
    inserted, replaced = donor[first], healthy[later_rank]
    assert inserted["id"] != replaced["id"]
    return {
        "insertedID": inserted["id"], "replacedID": replaced["id"],
        "insertedGrade": inserted["grade"], "replacedGrade": replaced["grade"],
        "earlierHealthyRank": first + 1, "laterHealthyRank": later_rank + 1,
    }, False


def verified_games(current, previous, kickoff, engine, anchor):
    selection = current["selection"]
    seed = selection["seed"]
    acquisition = ACQUISITIONS[seed]
    assert current.get("acquisition") == acquisition and selection == previous["selection"]
    assert len(current["contexts"]) == 2 and {arm["anchor"] for arm in current["contexts"]} == set(RELEASES)
    earlier, latest = (kickoff[release][seed] for release in RELEASES)
    assert earlier.keys() == latest.keys()
    previous_later = control_arm(previous, anchor, 0, latest.keys())
    previous_earlier = control_arm(previous, anchor, WHOLE_EARLIER_RECEIVER_ROOM, latest.keys())
    arm, = [arm for arm in current["contexts"] if arm["anchor"] == anchor]
    rows = arm["games"]
    assert len(rows) == 17 and {row["fixture"] for row in rows} == latest.keys()
    for row in rows:
        fixture = row["fixture"]
        earlier_game, later_game = earlier[fixture], latest[fixture]
        assert earlier_game["week"] == row["week"] == later_game["week"]
        assert earlier_game["result"]["opponent"] == later_game["result"]["opponent"]
        context = (seed, engine, anchor, row["week"], fixture)
        assert row.get("laterRoster") == previous_later.get(fixture), (context, "later control")
        assert row.get("earlierReceivers") == previous_earlier.get(fixture), (context, "whole WR control")
        swap, had_no_slot = expected_swap(acquisition, earlier_game, later_game)
        assert row.get("swap") == swap, (context, "independent healthy depth")
        omitted = []
        if "laterRoster" not in row:
            omitted.append("later roster roster identity conflict")
        if had_no_slot:
            omitted.append("single acquisition had no healthy slot")
            assert "acquisitionOnly" not in row, context
        elif swap is None:
            assert row.get("acquisitionOnly") == row.get("laterRoster"), context
        elif "acquisitionOnly" not in row:
            omitted.append("single acquisition roster identity conflict")
        if "earlierReceivers" not in row:
            omitted.append("earlier receivers roster identity conflict")
        assert row["omitted"] == omitted, (context, "omission reasons")
        if "acquisitionOnly" in row:
            assert row["acquisitionOnly"]["result"]["id"] == fixture
            assert row["acquisitionOnly"]["result"]["opponent"] == later_game["result"]["opponent"]
            if "laterRoster" in row:
                for count in ("rostered", "healthy"):
                    assert row["acquisitionOnly"]["receivers"][count] == row["laterRoster"]["receivers"][count], context
        if engine == anchor == "latest":
            control = row["laterRoster"]["result"]
            assert (control["team"]["points"], control["pointsAllowed"]) == (
                later_game["result"]["points"], later_game["result"]["pointsAllowed"]
            ), context
    return rows


def measure(row, arm):
    game = row[arm]
    team = game["result"]["team"]
    flow = team["flow"]
    return (team["points"], int(team["points"] < 12), flow["redZonePossessions"],
            flow["touchdowns"], game["receivers"]["yards"])


def effects(rows):
    names = ("pointsPerGame", "gamesBelow12", "redZoneTripsPerGame", "offensiveTDsPerGame", "receiverYardsPerGame")
    values = {arm: list(zip(*(measure(row, arm) for row in rows))) for arm in ARMS}
    return {arm: {key: sum(series) if key == "gamesBelow12" else mean(series)
                  for key, series in zip(names, measurements)} for arm, measurements in values.items()}


def paired_points(groups, arm):
    pairs = [[measure(row, arm)[0] - measure(row, "laterRoster")[0] for row in rows] for rows in groups]
    total = sum(map(len, pairs))
    random = Random(123)
    draws = sorted(sum(sum(random.choices(team, k=len(team))) for team in pairs) / total for _ in range(6000))
    return {"mean": sum(map(sum, pairs)) / total, "interval95": [draws[150], draws[5849]]}


def compare(current_directory, previous_directory, earlier_trace, latest_trace, control_file):
    controls = read(control_file)
    traces = {release: by_seed(path, release) for release, path in zip(RELEASES, (earlier_trace, latest_trace))}
    kickoff = {release: kickoff_rows(traces[release], controls[release]) for release in RELEASES}
    for seed, acquisition in ACQUISITIONS.items():
        assert traces["earlier"][seed]["selection"] == traces["latest"][seed]["selection"]
        if acquisition:
            def contains(row):
                return any((player["id"], player["name"]) == (acquisition["id"], acquisition["name"])
                           for player in row["receivers"])
            assert min(row["week"] for row in kickoff["earlier"][seed].values() if contains(row)) == acquisition["week"]
            assert not any(contains(row) for row in kickoff["latest"][seed].values())
    contexts = {}
    for engine in RELEASES:
        latest = by_seed(Path(current_directory) / f"{engine}.json", engine)
        previous = by_seed(Path(previous_directory) / f"{engine}.json", engine)
        for anchor in RELEASES:
            contexts[engine, anchor] = {
                seed: verified_games(latest[seed], previous[seed], kickoff, engine, anchor)
                for seed in sorted(latest)
            }

    by_context = []
    for (engine, anchor), clubs in contexts.items():
        treated = {seed: [row for row in games if "swap" in row and all(arm in row for arm in ARMS)]
                   for seed, games in clubs.items() if ACQUISITIONS[seed]}
        assert all(treated.values())
        rows = [row for games in treated.values() for row in games]
        by_context.append({
            "engine": engine, "opponentAndDraw": anchor, "eligible": len(rows),
            "outcomes": effects(rows),
            "pairedScoring": {arm: paired_points(treated.values(), arm) for arm in ARMS[1:]},
            "clubs": [{"seed": seed, "games": len(games), "outcomes": effects(games)}
                      for seed, games in treated.items()],
            "omissions": [{"seed": seed, "week": row["week"], "reasons": row["omitted"]}
                          for seed, games in clubs.items() for row in games if row["omitted"]],
        })

    return {"verifiedOriginalScoreControls": sum(len(games) for season in kickoff.values() for games in season.values()),
            "verifiedPriorFixtureArms": len(contexts) * len(ACQUISITIONS) * 17 * 2,
            "contexts": by_context}


if __name__ == "__main__":
    print(json.dumps(compare(*sys.argv[1:]), indent=2, sort_keys=True))
