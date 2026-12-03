#!/usr/bin/env python3
"""Reconcile featured punts with a saved historical season through the normal weekly engine actions."""

import argparse
import json
import shutil
from collections import Counter
from pathlib import Path

from replay_rebuilding_offense import SCRIMMAGE, possessions
from replay_tight_end_careers import read_career, session


def punt_count(line):
    return (line.get("punting") or {}).get("punts", 0)


def weekly_books(engine, opening, output):
    state = read_career(opening, include_history=False)
    if state["week"] != 1:
        raise ValueError("The replay requires a Week 1 save")
    club, year, career_id = state["userClub"], state["year"], state["id"]
    output.mkdir()
    save = output / (career_id + ".career")
    shutil.copyfile(opening, save)
    weeks = {}
    with session(engine, output, career_id) as send:
        for _ in range(18):
            send("week")
            live = read_career(save, include_history=False)
            book = live.get("latestGame") or {}
            fixture = (book.get("playedFixture") or {}).get("scheduled", {})
            if fixture.get("year") != year or fixture.get("week") != live["week"] - 1:
                continue
            own = [event for event in book["events"] if event["offenseID"] == club]
            punts = Counter(str(event["carrierID"]) for event in own if event["kind"] == "punt")
            for punter, count in punts.items():
                if count != punt_count(book["players"].get(punter, {})):
                    raise ValueError(f"Game book and punt play disagree for {punter}, Week {fixture['week']}")
            fourths = [event for event in own if event["down"] == 4 and event["kind"] in SCRIMMAGE]
            drives = [drive for drive in possessions(book) if drive["club"] == club]
            weeks[fixture["week"]] = {
                "fixture": fixture["fixture"],
                "points": book["homePoints"] if book["homeID"] == club else book["awayPoints"],
                "opponent_points": book["awayPoints"] if book["homeID"] == club else book["homePoints"],
                "punts_by_player": punts,
                "possessions_with_scrimmage": len(drives),
                "starting_yards": sum(drive["openingSpot"] for drive in drives),
                "third_downs": sum(drive["thirds"] for drive in drives),
                "third_down_yards_to_go": sum(drive["thirdDistance"] for drive in drives),
                "third_down_conversions": sum(drive["thirdFirsts"] for drive in drives),
                "sacks_taken": sum(event["kind"] == "sack" for event in own),
                "accepted_offensive_penalties": sum(event["kind"] == "offensivePenalty" for event in own),
                "fourth_down_attempts": len(fourths),
                "fourth_down_conversions": sum(
                    event["yards"] >= event["toGo"] and event.get("turnoverLostBy") is None for event in fourths
                ),
            }
    if len(weeks) != 17 or len({game["fixture"] for game in weeks.values()}) != 17:
        raise ValueError(f"Expected 17 independent regular-season books, found {len(weeks)}")
    return career_id, club, year, weeks


def analyze(engine, opening, archived, output):
    career_id, club, year, weeks = weekly_books(engine, opening, output)
    finished = read_career(archived)
    if finished["id"] != career_id or finished["userClub"] != club:
        raise ValueError("The season-end archive belongs to a different career or club")
    final_schedule = {game["id"]: game for game in finished["schedule"] if game["week"] <= 18}
    punts = Counter()
    totals = Counter()
    for week, book in weeks.items():
        game = final_schedule[book["fixture"]]
        own, other = ("homeScore", "awayScore") if game["home"] == club else ("awayScore", "homeScore")
        if (game[own], game[other]) != (book["points"], book["opponent_points"]):
            raise ValueError(f"The two plays of Week {week} produced different scores")
        punts.update(book["punts_by_player"])
        totals.update({key: value for key, value in book.items() if key not in {"fixture", "punts_by_player"}})

    punters = []
    for punter, count in punts.most_common():
        history = finished["playerHistory"][punter]
        season = next(row for row in history if row["year"] == year)
        split = season.get("splits")
        club_line = split[str(club)] if split else season["line"]
        if count != punt_count(club_line):
            raise ValueError(f"Punter {punter} does not reconcile to the archived club line")
        punters.append({
            "id": punter,
            "name": season.get("name"),
            "punts_for_club": count,
            "season_punts": punt_count(season["line"]),
            "career_punts_through_season": sum(punt_count(row["line"]) for row in history if row["year"] <= year),
        })
    return {"club": finished["clubs"][club]["name"], "year": year, "totals": totals, "punters": punters, "weeks": weeks}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for field in ("engine", "opening", "archived", "output"):
        parser.add_argument(field, type=Path)
    args = parser.parse_args()
    result = analyze(args.engine.resolve(strict=True), args.opening, args.archived, args.output)
    print(json.dumps(result, indent=2))
