import csv
import gzip
import io
import json
from collections import Counter, defaultdict
from urllib.request import Request, urlopen

BASE = "https://github.com/nflverse/nflverse-data/releases/download/"
PATHS = {
    "plays": "pbp/play_by_play_2025.csv.gz",
    "participation": "pbp_participation/pbp_participation_2025.csv",
    "rosters": "weekly_rosters/roster_weekly_2025.csv.gz",
}

def records(kind):
    path = PATHS[kind]
    request = Request(BASE + path, headers={"User-Agent": "SundayPersonnel analysis"})
    with urlopen(request, timeout=40) as remote:
        stream = gzip.GzipFile(fileobj=remote) if path.endswith(".gz") else remote
        yield from csv.DictReader(io.TextIOWrapper(stream, encoding="utf-8-sig", newline=""))

def group(position):
    for name, aliases in {
        "RB": ("RB", "FB", "HB"),
        "WR": ("WR", "FL", "SE", "SLWR", "LWR", "RWR"),
        "TE": ("TE", "LTE", "RTE", "H-B"),
        "LB": ("LB", "ILB", "MLB", "OLB", "LLB", "RLB", "SLB", "WLB", "LILB", "RILB", "LOLB", "ROLB"),
        "S": ("S", "FS", "SS", "SAF"),
        "CB": ("CB", "LCB", "RCB", "NB", "NCB", "DCB"),
        "EDGE": ("EDGE", "DE", "LDE", "RDE", "LE", "RE", "EDG"),
        "DT": ("DT", "LDT", "RDT", "NT", "DL"),
        "DB": ("DB",),
        "OL": ("T", "G", "C", "OT", "OG", "OL", "LT", "RT", "LG", "RG"),
        "K": ("K",),
        "P": ("P",),
        "LS": ("LS",),
        "QB": ("QB",),
    }.items():
        if position in aliases:
            return name
    return None

lineups = {}
regular = {}
unusual_returns = 0
for row in records("plays"):
    if row["season_type"] != "REG" or row["kickoff_attempt"] not in ("1", "1.0") or row["play_type"] != "kickoff":
        continue
    if row.get("play_deleted") in ("1", "1.0"):
        continue
    key = row["game_id"], str(int(float(row["play_id"])))
    regular[key] = row
    if row["kickoff_returner_player_id"] and row["return_yards"] not in ("", "NA"):
        description = row["desc"].lower()
        if any(kind in description for kind in ("onside", "safety kick", "free kick")):
            unusual_returns += 1
        else:
            lineups[key] = row
assert len(lineups) > 1000

weekly = defaultdict(set)
season = defaultdict(set)
roster_clubs = defaultdict(set)
for row in records("rosters"):
    player, week, club = row["gsis_id"], row["week"], row["team"]
    if not player or not week.isdigit():
        continue
    roster_clubs[(player, int(week))].add(club)
    position = group(row["depth_chart_position"]) or group(row["position"])
    if position:
        weekly[(player, int(week), club)].add(position)
        season[(player, club)].add(position)

def groups(player, week, team):
    names = weekly[(player, week, team)]
    if len(names) == 1:
        return next(iter(names))
    names = season[(player, team)]
    return next(iter(names)) if len(names) == 1 else "unknown"

def kicking_club(row):
    game_clubs = {row["home_team"], row["away_team"]}
    kicker = row["kicker_player_id"]
    membership = roster_clubs[(kicker, int(row["week"]))] & game_clubs
    receiving = row["return_team"]
    if receiving in game_clubs:
        return next(iter(game_clubs - {receiving}))
    return next(iter(membership)) if len(membership)==1 else None

def first_stop(row, kicking):
    families = [("solo_tackle", 2), ("tackle_with_assist", 2), ("assist_tackle", 4)]
    for family, count in families:
        for index in range(1, count+1):
            player = row[f"{family}_{index}_player_id"]
            team = row[f"{family}_{index}_team"]
            if player and team == kicking:
                return player
    return None

counts = Counter()
stops = Counter()
samples = Counter()
composition = defaultdict(Counter)
club_groups = defaultdict(Counter)
club_lineups = Counter()
by_play = set()
full_by_play = set()
for row in lineups.values():
    team = kicking_club(row)
    if not team:
        counts["kickingTeamMissing"] += 1
        continue
    if row["kicker_player_id"] and team not in roster_clubs[(row["kicker_player_id"], int(row["week"]))]:
        counts["kickingTeamUnconfirmedByRoster"] += 1
    first = first_stop(row, team)
    if first:
        stops[groups(first, int(row["week"]), team)] += 1
    else:
        counts["noFirstTackler"] += 1

for participant in records("participation"):
    key = participant["nflverse_game_id"], str(int(float(participant["play_id"])))
    if key not in regular:
        continue
    full_by_play.add(key)
    if key not in lineups:
        continue
    by_play.add(key)
    row = lineups[key]
    kicker = row["kicker_player_id"]
    team = kicking_club(row)
    if not kicker or not team:
        counts["noKickerOrTeam"] += 1
        continue
    for side in ("offense", "defense"):
        players = participant[side + "_players"].split(";")
        if kicker in players and len(set(players)) == len(players) == 11:
            counts["elevenPlayerLineups"] += 1
            positions = Counter(groups(player, int(row["week"]), team) for player in players)
            club_lineups[team] += 1
            club_groups[team].update(positions)
            samples.update(positions)
            for position in ("RB", "WR", "TE", "LB", "S", "CB", "EDGE"):
                composition[position][positions[position]] += 1
            break
    else:
        counts["couldNotResolveElevenPlayers"] += 1

return_yards = [int(float(row["return_yards"])) for row in lineups.values()]
long_returns = sum(yards >= 40 for yards in return_yards)
print(json.dumps({
    "returnGain": {"ordinaryReturns": len(return_yards), "meanYards": sum(return_yards) / len(return_yards),
                   "atLeast40": long_returns, "atLeast40Rate": long_returns / len(return_yards)},
    "plays": {"regularKickoffs": len(regular), "returns": len(lineups), "excludedNonstandardReturns": unusual_returns,
              "withParticipation": len(full_by_play), "returnsWithParticipation": len(by_play),
              **counts},
    "firstTacklerByPosition": stops, "coverageParticipantsByPosition": samples,
    "coverageJobsPerPlay": composition,
    "coverageJobsByClub": {team: {"lineups": club_lineups[team], "positions": counts} for team, counts in club_groups.items()},
}, indent=2, sort_keys=True))
