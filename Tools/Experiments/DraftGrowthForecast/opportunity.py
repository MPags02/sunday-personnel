"""Test whether the veterans in a position room on draft night help predict growth."""

import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path
from statistics import mean, median

from compare import FAMILIES, HELD_OUT, SKILLS, TRAIN, change
from record import engine, read_career, select_job


STARTERS = {
    "QB": 1, "RB": 1, "WR": 2, "TE": 1, "OT": 2, "OG": 2, "C": 1,
    "DT": 2, "EDGE": 2, "LB": 2, "CB": 2, "S": 2,
}


def record_room(executable, results, seed):
    cohort_dir = results / str(seed)
    cohort = json.loads((cohort_dir / "cohort.json").read_bytes())
    directory = cohort_dir / "predraft"
    directory.mkdir()
    with engine(executable.resolve(), directory.resolve()) as send:
        jobs = send("new", seed=seed)
        key = jobs["careerID"]
        send("job", key=jobs["rows"][cohort["offer"]]["key"])
        send("seasonEnd")
        select_job(send, send("retention"))
        send("freeAgency")
        for _ in range(6):
            send("resolve")
        send("load", key=key)
        before = read_career(directory / (key + ".career"), include_history=False)
    assert before["draft"]["cursor"] == 0
    assert not any(
        p.get("collegeClassYear") == cohort["draftYear"] and p.get("draftSlot")
        for p in before.get("draftArchive", {}).values()
    )

    # Only the current roster and the previous completed season supply the forecast.
    previous = before["market"]["lastSeason"]
    injured = before["market"].get("reserves", {}).get("injured", {})
    charts = {}
    for club in before["clubs"]:
        established = Counter()
        for player in club["players"] + injured.get(str(club["id"]), []):
            line = previous.get(str(player["id"]), {})
            snaps = sum(count for assignment, count in line.get("schemeSnaps", {}).items()
                        if assignment.startswith(("offense/", "defense/")))
            if snaps >= 500:
                established[player["position"]] += 1
        charts[club["id"]] = established

    preboard = {
        p["athlete"]["id"]: (p["athlete"]["name"], p["publicRank"])
        for p in before["draft"]["board"]
    }
    # The receiving club and pick identify which already-recorded room to evaluate.
    finished = read_career(next(cohort_dir.glob("*.career")), include_history=False)
    rooms = {}
    for selection in finished["draftArchive"].values():
        if selection.get("collegeClassYear") != cohort["draftYear"] or not selection.get("draftSlot"):
            continue
        player = selection["athlete"]
        assert preboard[player["id"]] == (player["name"], selection["publicRank"])
        club = selection["teamID"]
        rooms[selection["draftSlot"]] = {
            "club": club, "player": player["name"], "position": player["position"],
            "established": charts[club][player["position"]],
        }
    assert len(rooms) == 224
    (directory / "rooms.json").write_text(json.dumps(rooms, ensure_ascii=False) + "\n", encoding="utf8")
    print(seed, len(rooms), "draft slots matched to pre-draft rosters", flush=True)


def read_rows(root, seeds):
    rows = []
    for seed in seeds:
        folder = root / str(seed)
        rooms = json.loads((folder / "predraft/rooms.json").read_bytes())
        cohort = json.loads((folder / "cohort.json").read_bytes())
        for player in cohort["players"]:
            if player["position"] not in STARTERS:
                continue
            if any(s["status"] != "activeOrAvailable" for s in player["springs"]):
                continue
            room = rooms[str(player["draftSlot"])]
            assert (room["player"], room["position"]) == (player["name"], player["position"])
            rows.append(dict(player, seed=seed, openRoom=room["established"] < STARTERS[player["position"]]))
    return rows


def strata(player, with_room):
    family = FAMILIES[player["position"]]
    early = player["publicRank"] <= 64
    young = player["age"] <= 22
    for group in [(family, early, young), (family, early), (family,), ()]:
        if with_room:
            yield ("room", *group, player["openRoom"])
        yield ("baseline", *group)


def score(training, test, with_room):
    buckets = defaultdict(list)
    for player in training:
        for group in strata(player, with_room):
            buckets[group].append(player)
    predictions = {
        group: {skill: median(change(p, skill) for p in members) for skill in SKILLS}
        for group, members in buckets.items() if len(members) >= 20
    }
    errors = defaultdict(list)
    for player in test:
        forecast = next(predictions[group] for group in strata(player, with_room) if group in predictions)
        for skill in SKILLS:
            errors[player["seed"], skill].append(abs(change(player, skill) - forecast[skill]))

    def average(groups):
        return round(mean(value for group in groups for value in group), 4)

    return {
        "overall": average(errors.values()),
        "byClass": {seed: average(rows for (s, _), rows in errors.items() if s == seed) for seed in HELD_OUT},
        "bySkill": {skill: average(rows for (_, k), rows in errors.items() if k == skill) for skill in SKILLS},
    }


def compare(root, output):
    training, test = read_rows(root, TRAIN), read_rows(root, HELD_OUT)
    summary = {}
    for label, group in [("all", test), ("OL", [p for p in test if FAMILIES[p["position"]] == "OL"])]:
        summary[label] = {}
        for open_room, description in [(True, "fewerEstablishedThanStartingSpots"), (False, "startingSpotsCovered")]:
            players = [p for p in group if p["openRoom"] == open_room]
            summary[label][description] = {
                "players": len(players),
                "medianTwoYearPositionSnaps": median(sum(s["positionSnaps"] for s in p["springs"]) for p in players),
                "technique": median(change(p, "technique") for p in players),
                "awareness": median(change(p, "awareness") for p in players),
            }
    report = {
        "training": len(training), "heldOut": len(test), "groups": summary,
        "publicInformation": score(training, test, False),
        "addingPreDraftCompetition": score(training, test, True),
    }
    output.write_text(json.dumps(report, indent=2) + "\n", encoding="utf8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path)
    parser.add_argument("--engine", type=Path)
    parser.add_argument("--seed", type=int, help="Seed of a completed cohort in the given directory")
    parser.add_argument("--compare", type=Path)
    args = parser.parse_args()
    if args.compare:
        compare(args.root, args.compare)
    elif args.engine and args.seed is not None:
        record_room(args.engine, args.root, args.seed)
    else:
        parser.error("Provide --engine and --seed to capture a roster, or --compare to score the classes.")
