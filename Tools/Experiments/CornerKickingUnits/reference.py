from pathlib import Path
import csv
import collections
import json
import statistics
import sys
import unicodedata

# Input directories contain the NFL competition play/scouting CSVs, NFL schedules/weekly
# rosters, and PFR game participation published by nflverse. See README for filenames.
chart, roster_dir, snaps = map(Path, sys.argv[1:4])
def rows(path):
    with path.open(encoding="utf-8-sig", newline="") as handle:
        yield from csv.DictReader(handle)

bins = collections.defaultdict(list)
for year in range(2021,2026):
    for row in rows(snaps / f"snap_counts_{year}.csv"):
        if row["game_type"] == "REG" and row["position"] == "CB":
            bins[min(4,int(float(row["defense_pct"])*5))].append(float(row["st_pct"]))

schedule = {r["old_game_id"]: (r["season"],r["week"],r["game_id"]) for r in rows(roster_dir/"games.csv") if r["game_type"] == "REG"}
weekly = collections.defaultdict(set)
appeared = set()
appeared_names=set()
def normalized(name):
    return "".join(ch for ch in unicodedata.normalize("NFKD",name.casefold()) if ch.isalnum())
for year in range(2018,2021):
    for r in rows(snaps/f"snap_counts_{year}.csv"):
        if r["game_type"] == "REG" and int(r["st_snaps"]) > 0:
            appeared.add((r["game_id"],r["pfr_player_id"]))
            appeared_names.add((r["game_id"],r["team"],normalized(r["player"])))
    for r in rows(roster_dir/f"rosters-{year}.csv"):
        if r["game_type"] == "REG" and r["jersey_number"]:
            group = r["position"] if r["position"] != "DB" else (r["depth_chart_position"] or r["position"])
            weekly[(str(year),r["week"],r["team"],int(r["jersey_number"]))].add((r["full_name"],group,r["pfr_id"]))
plays = {(r["gameId"],r["playId"]):r for r in rows(chart/"plays.csv") if r["specialTeamsPlayType"] == "Punt" and r["gameId"] in schedule}
mix = collections.Counter()
examples = {}
unmatched = collections.Counter()
all_guns = 0
for r in rows(chart/"PFFScoutingData.csv"):
    key=(r["gameId"],r["playId"])
    if key not in plays: continue
    raw = r["gunners"].split("; ")
    if len(raw)!=2: continue
    all_guns+=1
    season,week,game=schedule[key[0]]
    names=[]
    for tag in raw:
        team,num=tag.split()
        team={"BLT":"BAL","HST":"HOU","CLV":"CLE","ARZ":"ARI","JAC":"JAX"}.get(team,team)
        found={p for p in weekly[(season,week,team,int(num))]
               if (game,p[2]) in appeared or (game,team,normalized(p[0])) in appeared_names}
        if len(found)!=1:
            unmatched[(team,num)]+=1
            break
        names.append(next(iter(found)))
    if len(names)!=2: continue
    positions=" + ".join(sorted(p[1] for p in names))
    mix[positions]+=1
    examples.setdefault(positions,([p[0] for p in names],key))
print("two charted outside releases",all_guns,"both mapped unambiguously",sum(mix.values()))
for grp,count in mix.most_common(15): print(grp,count,examples[grp])
for grp,values in sorted(bins.items()):
    print("defensive share",grp,"n",len(values),"median ST",statistics.median(values),
          "p75",sorted(values)[int(len(values)*.75)],"mean",round(statistics.mean(values),3))
if len(sys.argv) > 4:
    Path(sys.argv[4]).write_text(json.dumps({"n":all_guns,"pairs":dict(mix),"examples":examples},indent=2),encoding="utf8")
