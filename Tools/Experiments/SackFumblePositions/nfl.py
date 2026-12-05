import csv
import gzip
import io
import json
from collections import Counter, defaultdict
from urllib.request import Request, urlopen

SEASONS = (2022, 2023, 2024, 2025)
BASE = "https://github.com/nflverse/nflverse-data/releases/download/"


def rows(path):
    request = Request(BASE + path, headers={"User-Agent": "SundayPersonnel sack-fumble study"})
    with urlopen(request, timeout=40) as response:
        decoded = gzip.GzipFile(fileobj=response) if path.endswith(".gz") else response
        yield from csv.DictReader(io.TextIOWrapper(decoded, encoding="utf-8-sig", newline=""))


def position_group(position):
    labels = {
        "OL": {"C", "G", "T", "OL", "OT", "OG", "LT", "LG", "RT", "RG", "OC"},
        "DL": {"DL", "DE", "DT", "EDGE", "EDG", "NT", "LDE", "RDE", "LDT", "RDT", "LE", "RE"},
        "LB": {"LB", "ILB", "OLB", "MLB", "SLB", "WLB", "LLB", "RLB", "LOLB", "ROLB", "LILB", "RILB"},
        "DB": {"CB", "DB", "S", "SAF", "FS", "SS", "NB", "NCB", "LCB", "RCB"},
        "QB": {"QB"},
        "skill": {"RB", "FB", "HB", "TE", "WR", "FL", "SE", "SLWR", "LWR", "RWR", "LTE", "RTE"},
        "specialist": {"K", "P", "LS"},
    }
    return next((name for name, group in labels.items() if position in group), None)


def summarize(year):
    by_week = defaultdict(set)
    by_club = defaultdict(set)
    suffix = ".csv.gz" if year >= 2024 else ".csv"
    for row in rows(f"weekly_rosters/roster_weekly_{year}{suffix}"):
        player, week, team = row["gsis_id"], row["week"], row["team"]
        position = position_group(row["depth_chart_position"]) or position_group(row["position"])
        if position and player and week.isdigit():
            by_week[player, week, team].add(position)
            by_club[player, team].add(position)

    def position(player, week, team):
        groups = by_week[player, week, team]
        if len(groups) == 1:
            return next(iter(groups))
        groups = by_club[player, team]
        return next(iter(groups)) if len(groups) == 1 else "unknown"

    events = Counter()
    recovery = defaultdict(Counter)
    indexed = set()
    for row in rows(f"pbp/play_by_play_{year}.csv.gz"):
        if row["season_type"] != "REG" or row["sack"] not in ("1", "1.0") or row["play_type"] == "no_play":
            continue
        identifier = row["game_id"], row["play_id"]
        assert identifier not in indexed
        indexed.add(identifier)
        events["sacks"] += 1
        if row["fumble"] not in ("1", "1.0"):
            continue
        if not row["posteam"] or row["fumbled_1_team"] != row["posteam"]:
            events["sackWithOtherOrUnknownFirstFumbler"] += 1
            continue
        events["sackFumbles"] += 1
        if row["fumbled_2_player_id"]:
            events["anotherFumbleAfterTheFirst"] += 1
        club = row["fumble_recovery_1_team"]
        if not club:
            events["outOfBoundsOrNoRecordedRecovery"] += 1
            continue
        recoverer = row["fumble_recovery_1_player_id"]
        if club == row["posteam"]:
            side = "offense"
            if recoverer and recoverer == row["fumbled_1_player_id"]:
                events["recoveredByOriginalCarrier"] += 1
        elif club == row["defteam"]:
            side = "defense"
        else:
            events["recoveryTeamUnresolved"] += 1
            continue
        recovery[side][position(recoverer, row["week"], club)] += 1
    return {"events": dict(events), "recoveries": {key: dict(values) for key, values in recovery.items()}}


summary = {year: summarize(year) for year in SEASONS}
totals = Counter()
recovered = defaultdict(Counter)
for values in summary.values():
    totals.update(values["events"])
    for side, positions in values["recoveries"].items():
        recovered[side].update(positions)
print(json.dumps({"seasons": summary, "total": {"events": totals, "recoveries": recovered}}, indent=2, sort_keys=True))
