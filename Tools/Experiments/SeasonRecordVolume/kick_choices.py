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

if __name__ == "__main__":
    summarize(pathlib.Path(sys.argv[1]))
