import collections
import json
import pathlib
import sys

from nfl import integer, load_csv

def decisions(root):
    teams = collections.defaultdict(lambda: collections.defaultdict(collections.Counter))
    for source in sorted(root.glob("pbp-*.csv.gz")):
        for play in load_csv(source):
            if play["season_type"] != "REG" or play.get("yardline_100") in ("", "NA"):
                continue
            year, club = integer(play, "season"), play["posteam"]
            if not club or club == "NA":
                continue
            down = integer(play, "down")
            kind = play["play_type"]
            kick = kind == "field_goal"
            if not kick and (down != 4 or kind not in ("run", "pass", "punt", "qb_scramble")):
                continue
            distance = integer(play, "kick_distance") if kick else 17 + integer(play, "yardline_100")
            band = "under 30" if distance < 30 else "70+" if distance >= 70 else f"{distance // 10 * 10}–{distance // 10 * 10 + 9}"

            quarter, clock, margin = (integer(play, field) for field in
                                     ("qtr", "quarter_seconds_remaining", "score_differential"))
            if quarter == 2 and clock <= 120:
                urgency = "end of first half"
            elif (quarter == 4 and clock <= 300) or quarter > 4:
                urgency = ("late down by more than eight" if margin < -8 else "late trailing" if margin < 0
                           else "late tied" if margin == 0 else "late leading")
            else:
                urgency = "ordinary"

            to_go = integer(play, "ydstogo")
            length = "early down" if down != 4 else "1–2" if to_go <= 2 else "3–5" if to_go <= 5 else "6+"
            counts = teams[year, club][f"{band} · {length} · {urgency}"]
            if down == 4:
                counts["opportunities"] += 1
            if kick:
                counts["attempts"] += 1
            if kick and play["field_goal_result"] == "made":
                counts["makes"] += 1
    return teams

def summarize(root):
    teams = decisions(root)
    for year in range(2021, 2026):
        team_rows = {team: outcomes for (season, team), outcomes in teams.items() if season == year}
        drive_totals = collections.defaultdict(collections.Counter)
        for buckets in team_rows.values():
            for key, values in buckets.items():
                drive_totals[key].update(values)
        stadiums = sorted(team_rows.items(),
                          key=lambda row: (-sum(x["attempts"] for x in row[1].values()), row[0]))
        top = {team: buckets for team, buckets in stadiums[:3]}
        peak = {team: sum(x["attempts"] for x in buckets.values()) for team, buckets in stadiums}
        print(json.dumps({"year": year, "league": drive_totals, "top": top, "attemptsByTeam": peak}, sort_keys=True))

def leading_club_comparisons(root):
    teams = decisions(root)
    for source in sorted(root.glob("pbp-*.csv.gz")):
        season = int(source.name.removeprefix("pbp-").removesuffix(".csv.gz"))
        season_teams = {club: rates for (year, club), rates in teams.items() if year == season}
        assert len(season_teams) == 32, (season, len(season_teams))
        kickers = collections.defaultdict(collections.Counter)
        kicker_clubs = collections.defaultdict(collections.Counter)
        kicker_names = {}
        games = set()
        for play in load_csv(source):
            if play["season_type"] != "REG":
                continue
            games.add(play["game_id"])
            if play["play_type"] != "field_goal":
                continue
            kicker, club = play["kicker_player_id"], play["posteam"]
            if kicker in {"", "NA"} or club not in season_teams:
                continue
            kicker_names[kicker] = play["kicker_player_name"]
            kicker_clubs[kicker][club] += 1
            kickers[kicker]["attempts"] += 1
            kickers[kicker]["makes"] += play["field_goal_result"] == "made"
        assert len(games) == (271 if season == 2022 else 272), (season, len(games))
        leader = min(kickers, key=lambda kicker: (-kickers[kicker]["makes"], kicker))
        leading_club = min(kicker_clubs[leader], key=lambda club: (-kicker_clubs[leader][club], club))
        aggregate = collections.defaultdict(collections.Counter)
        for buckets in season_teams.values():
            for case, totals in buckets.items():
                aggregate[case].update(totals)
        print(json.dumps({
            "year": season,
            "games": len(games),
            "kickingLeader": kicker_names[leader],
            "leaderStat": kickers[leader],
            "leaderClub": leading_club,
            "leaderClubAttempts": kicker_clubs[leader][leading_club],
            "kickingSituations": aggregate,
            "kickerLeaderSituations": season_teams[leading_club],
        }, sort_keys=True))


if __name__ == "__main__":
    root = pathlib.Path(sys.argv[1])
    if sys.argv[2:] == ["--leaders"]:
        leading_club_comparisons(root)
    else:
        summarize(root)
