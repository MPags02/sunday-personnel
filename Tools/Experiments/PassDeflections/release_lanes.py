"""Join charted pass-rush and blocking assignments to synchronous ball paths and official pass defenses."""
import argparse
import csv
import gzip
import json
import math
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np
import pandas as pd

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("tracking", type=Path)
parser.add_argument("league", type=Path)
parser.add_argument("--games",type=int)
args = parser.parse_args()
files = sorted(args.tracking.glob("tracking_*.csv.gz"))
if args.games: files = files[:args.games]
games = {int(f.name.split("_",1)[1].split(".")[0]) for f in files}
def rows(path):
    with (gzip.open(path,"rt",encoding="utf-8-sig") if path.suffix == ".gz" else path.open(encoding="utf-8-sig")) as f:
        yield from csv.DictReader(f)
def integer(x): return int(float(x)) if x and x not in {"NA","NaN"} else None
roster = {p["gsis_id"]:(integer(p["gsis_it_id"]),p["position"],p["full_name"]) for p in rows(args.league/"roster_2021.csv")}
scout = defaultdict(dict)
for p in rows(args.tracking/"scouting.csv.gz"):
    key=(int(p["gameId"]),int(p["playId"]))
    if key[0] in games: scout[key][int(p["nflId"])]=(p["pff_role"],p["pff_positionLinedUp"],integer(p["pff_nflIdBlockedPlayer"]))
plays = {}
for p in rows(args.league/"play_by_play_2021.csv.gz"):
    game=integer(p["old_game_id"])
    if game not in games or p["season_type"]!="REG" or p["two_point_attempt"]=="1" or p["penalty"]=="1" or p["qb_spike"]=="1" or p["sack"]=="1" or p["pass_attempt"]!="1":continue
    plays[game,integer(p["play_id"])]=p
items, matches = [], []
coverage, events = Counter(), Counter()
columns=["playId","nflId","frameId","team","x","y","event","playDirection"]
for f in files:
    game=int(f.name.split("_",1)[1].split(".")[0])
    df=pd.read_csv(f,usecols=columns,low_memory=False)
    for pid,d in df.groupby("playId",sort=False):
        key=(game,int(pid))
        if key not in plays or key not in scout:continue
        p=plays[key]; roles=scout[key]
        qb=next((i for i,(job,_,_) in roles.items() if job=="Pass"),None)
        pd_ids={roster[x][0] for x in (p["pass_defense_1_player_id"],p["pass_defense_2_player_id"]) if x in roster}
        interceptor=roster.get(p["interception_player_id"],(None,None,None))[0]
        pd_ids.discard(None)
        front={i for i,v in roles.items() if v[0]=="Pass Rush"}
        for i in pd_ids:
            if i in roles: coverage[roles[i][0]]+=1
        ball=d[d.team=="football"]
        sent=ball[ball.event.isin(["pass_forward","pass_shovel","autoevent_passforward"])].sort_values("frameId")
        snap=ball[ball.event.isin(["ball_snap","autoevent_ballsnap"])].sort_values("frameId")
        if qb is None or sent.empty or snap.empty:continue
        first=int(sent.iloc[0].frameId); los=float(snap.iloc[0].x); sign=1 if sent.iloc[0].playDirection=="right" else -1
        positions=defaultdict(dict)
        for a in d[d.frameId.between(first,first+4)].itertuples(index=False):
            positions[int(a.frameId)-first][0 if a.team=="football" else int(a.nflId)]=(float(a.x),float(a.y))
        hand=positions[0]
        if qb not in hand or 0 not in hand:continue
        events["released throws"]+=1
        if front & pd_ids: events["throws with official credit to an actual rusher"]+=1
        qx,qy=hand[qb]
        for who in sorted(front):
            if who not in hand:continue
            x,y=hand[who]
            blocks=[i for i,v in roles.items() if v[0]=="Pass Block" and v[2]==who and i in hand]
            blocker=min((math.dist(hand[i],hand[who]) for i in blocks),default=None)
            ranges=[]
            for t in range(4):
                n,m=positions[t],positions[t+1]
                if any(w not in n or w not in m for w in (0,who)):continue
                a,b=n[0],m[0];c,e=n[who],m[who]
                dx,dy=a[0]-c[0],a[1]-c[1]
                vx,vy=(b[0]-e[0])-dx,(b[1]-e[1])-dy
                fpart=max(0,min(1,-(dx*vx+dy*vy)/max(.0001,vx*vx+vy*vy)))
                bx=a[0]+(b[0]-a[0])*fpart
                if (bx-los)*sign>3.5:continue
                ranges.append((math.hypot(dx+vx*fpart,dy+vy*fpart),(t+fpart)/10,(bx-los)*sign))
            if not ranges:continue
            dist,when,dep=min(ranges)
            observed=who in pd_ids
            items.append((observed,dist,math.dist((qx,qy),(x,y)),blocker,dep,when))
            if observed:
                matches.append(dict(game=game,play=pid,rusher=who,alignment=roles[who][1],blockers=blocks,
                    nearestBallYards=round(dist,2),blockerAtRelease=round(blocker,2) if blocker is not None else None,
                    ballFromLOS=round(dep,2),timeAfterRelease=round(when,2),intercepted=interceptor==who,desc=p["desc"]))
def summary(data):
    def centile(xs): return [round(float(x),2) for x in np.quantile(xs,[.1,.25,.5,.75,.9])] if xs else []
    return dict(n=len(data),ballYards=centile([x[1] for x in data]),qbYards=centile([x[2] for x in data]),
        assignedBlockerYards=centile([x[3] for x in data if x[3] is not None]),
        ballFromLOS=centile([x[4] for x in data]),secondsAfterRelease=centile([x[5] for x in data]))
result={"games":len(files),"events":events,"creditedPDByAssignment":coverage,"observed":summary([x for x in items if x[0]]),
        "otherRushes":summary([x for x in items if not x[0]]),"bands":{},"matches":matches}
for lo,hi in [(0,.75),(.75,1.25),(1.25,2),(2,3),(3,6),(6,100)]:
    pop=[x for x in items if lo<=x[1]<hi]
    result["bands"][f"{lo}-{hi}"]={"rusherThrows":len(pop),"credited":sum(x[0] for x in pop)}
print(json.dumps(result,indent=2))
