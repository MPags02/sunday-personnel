import csv
import gzip
import collections
import sys
import unicodedata
from pathlib import Path

root=Path(sys.argv[1])
def name(s):
    return "".join(ch for ch in unicodedata.normalize("NFKD",s.casefold()) if ch.isalnum())
def rows(p):
    read = gzip.open if p.suffix==".gz" else open
    with read(p,"rt",encoding="utf-8-sig",newline="") as h:yield from csv.DictReader(h)

plays={}
needed=collections.Counter()
for p in rows(root/"play_by_play_2024.csv.gz"):
    if p["season_type"]=="REG" and p["play_type"] in ("extra_point","field_goal") and p["defteam"]:
        ident=(p["game_id"],p["defteam"])
        needed[ident]+=1
        plays[p["game_id"],p["play_id"]]=ident
available=collections.Counter()
work=collections.Counter()
known=set()
for r in rows(root/"pbp_participation_2024.csv"):
    game=r["nflverse_game_id"]
    for n in r["defense_names"].split(";"):
        if n.strip():known.add((game,name(n)))
    ident=plays.get((r["nflverse_game_id"],r["play_id"]))
    if not ident:continue
    names=[name(n) for n in r["defense_names"].split(";") if n.strip()]
    if len(set(names))!=11:continue
    available[ident]+=1
    for n in names:work[ident,n]+=1

totals=collections.Counter()
witness={}
for r in rows(Path(sys.argv[2])):
    if r["game_type"]!="REG" or r["position"]!="CB" or float(r["defense_pct"])<.8:continue
    ident=r["game_id"],r["team"]
    if not needed[ident] or needed[ident]!=available[ident]:continue
    if (ident[0],name(r["player"])) not in known and int(r["st_snaps"])>0:continue
    total=needed[ident];snaps=work[ident,name(r["player"])]
    # A zero official special-snap count independently verifies a true zero on every kicked try and field goal.
    if not snaps and int(r["st_snaps"])>0:
        totals["zeroWithOtherTeams"]+=1
    totals["exposed"]+=1;totals["chances"]+=total;totals["took"]+=snaps
    if not snaps:
        totals["zero"]+=1
        if not int(r["st_snaps"]):
            totals["officialZero"]+=1
            witness.setdefault("zero",(ident,r["player"],r["defense_snaps"],total))
    if snaps==total:
        totals["all"]+=1
        witness.setdefault("all",(ident,r["player"],r["defense_snaps"],total))
print(totals,witness)
