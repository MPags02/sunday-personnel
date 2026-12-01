"""Observe the next offensive unit after a return from one season of play-by-play and participation.

python measure_nfl_reentry.py play_by_play_2024.csv.gz pbp_participation_2024.csv
Files: github.com/nflverse/nflverse-data/releases/tag/pbp and /pbp_participation.
Each comparison uses the returner's own full-game offensive snap share. Carries and coverage
work also affect a substitution; this observational comparison cannot establish causality.
"""
import argparse
from collections import Counter, defaultdict
import csv
import gzip
import json
from pathlib import Path


def rows(path):
    reader = gzip.open if path.suffix == ".gz" else open
    with reader(path, "rt", newline="", encoding="utf-8-sig") as f:
        yield from csv.DictReader(f)


def truth(record, name):
    return record.get(name, "") in ("1", "1.0", "TRUE")


def measure(pbp, participation):
    units = {}
    for play in rows(participation):
        on = set((play.get("offense_players") or "").split(";"))
        if len(on) == 11 and "" not in on:
            units[(play["nflverse_game_id"], int(float(play["play_id"])))] = on
    games = defaultdict(list)
    for play in rows(pbp):
        if play["season_type"] != "REG" or int(play.get("qtr") or 0) > 4:
            continue
        games[play["game_id"]].append(play)
    counts = defaultdict(Counter)
    named = defaultdict(Counter)
    for game, plays in games.items():
        plays.sort(key=lambda p: int(p["play_id"]))
        player_snaps, team_snaps = Counter(), Counter()
        for play in plays:
            on = units.get((game, int(play["play_id"])))
            if play["play_type"] in ("run","pass") and on is not None:
                team_snaps[play["posteam"]] += 1
                player_snaps.update((play["posteam"], player) for player in on)
        for index, play in enumerate(plays):
            job = {"kickoff":"KR", "punt":"PR"}.get(play["play_type"])
            if not job or any(truth(play, x) for x in ("return_touchdown", "fumble_lost", "punt_fair_catch",
                                                      "kickoff_fair_catch", "touchback", "lateral_return")):
                continue
            field = "kickoff" if job == "KR" else "punt"
            player, team = play.get(field+"_returner_player_id"), play.get("return_team")
            if not player or not team or not play["return_yards"]:
                continue
            next_snap = next((p for p in plays[index+1:] if p["play_type"] in ("run","pass","field_goal","punt","kickoff")), None)
            if not next_snap or next_snap["play_type"] not in ("run","pass") or next_snap["posteam"] != team:
                continue
            if (int(play["qtr"])-1)//2 != (int(next_snap["qtr"])-1)//2:
                continue
            next_unit = units.get((game, int(next_snap["play_id"])))
            if next_unit is None or team_snaps[team] < 15:
                continue
            share = player_snaps[team, player] / team_snaps[team]
            if share < 0.20:
                tier = "under20"
            elif share < 0.65:
                tier = "20to64"
            else:
                tier = "65plus"
            yards = int(float(play["return_yards"]))
            band = "40+" if yards >= 40 else "20-39" if yards >= 20 else "under20"
            key = f"{job} {tier} {band}"
            counts[key]["returns"] += 1
            counts[key]["on_next"] += int(player in next_unit)
            counts[key]["expected_from_own_game_share"] += share
            if tier == "65plus":
                name = play[field+"_returner_player_name"]
                named[f"{name} {job}"]["returns"] += 1
                named[f"{name} {job}"]["on_next"] += int(player in next_unit)
    return {"groups": counts, "high_offensive_use_returners": named}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pbp", type=Path)
    parser.add_argument("participation", type=Path)
    args = parser.parse_args()
    print(json.dumps(measure(args.pbp, args.participation), indent=2, sort_keys=True))
