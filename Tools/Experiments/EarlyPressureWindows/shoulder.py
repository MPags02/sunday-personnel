"""Measure a prospective rusher clearing an actual blocker before the ball leaves."""
import argparse
import csv
import gzip
import json
import math
from collections import Counter, defaultdict
from itertools import groupby
from pathlib import Path

from nfl_rush_path import collect_plays, records


def geometry(passer, rusher, blocker):
    dx, dy = passer[0] - rusher[0], passer[1] - rusher[1]
    gap = math.hypot(dx, dy)
    if gap < 0.01:
        return 0, 0
    bx, by = blocker[0] - rusher[0], blocker[1] - rusher[1]
    return (bx * dx + by * dy) / gap, abs(bx * dy - by * dx) / gap


def see_play(play, rows, idx):
    frames = defaultdict(dict)
    events = {}
    for row in rows:
        frame = int(row[idx["frameId"]])
        frames[frame][row[idx["nflId"]]] = float(row[idx["x"]]), float(row[idx["y"]])
        events.setdefault(row[idx["event"]], frame)
        sign = 1 if row[idx["playDirection"]] == "right" else -1
    snap = events.get("ball_snap", events.get("autoevent_ballsnap"))
    dead = [events[e] for e in ("pass_forward", "qb_sack", "qb_strip_sack") if e in events]
    if snap is None or not dead:
        return None
    end = min(dead)
    line = frames[snap].get("NA")
    if not line or end <= snap or play["qb"] not in frames[end]:
        return None
    engaged = defaultdict(set)
    prior_clear = set()
    first_cue = None
    threats = {}
    # Grade, future target, and eventual sack play no part in detecting a cue.
    for f in range(snap, end + 1):
        now, earlier = frames[f], frames.get(f - 2, {})
        q, old_q = now.get(play["qb"]), earlier.get(play["qb"])
        if q is None:
            prior_clear.clear()
            continue
        clear = set()
        for rid, assigned in play["blocks"].items():
            if rid not in now or rid not in play["rush"]:
                continue
            r = now[rid]
            gap = math.dist(q, r)
            if gap <= 2.5:
                threats.setdefault(rid, f)
            if first_cue or f - snap > 22 or f >= end:
                continue
            touched = {b for b in assigned if b in now and math.dist(now[b], r) <= 1.35}
            if (not old_q or rid not in earlier or not 2.5 < gap <= 5.5 or not engaged[rid]
                    or math.dist(old_q, earlier[rid]) - gap < 0.25):
                engaged[rid].update(touched)
                continue
            # Everyone who actually started in pass protection can obstruct this path,
            # including a different blocker replacing the previously engaged one.
            path = {b: geometry(q, r, now[b]) for b in play["blockers"] if b in now}
            screened = any(-0.1 <= ahead <= gap and across <= 0.85 for ahead, across in path.values())
            beaten = [b for b in engaged[rid] if b in path and path[b][0] <= -0.20]
            engaged[rid].update(touched)
            if screened or not beaten:
                continue
            clear.add(rid)
            if rid not in prior_clear or f - snap > 22 or first_cue:
                continue
            # Snapshot short-route eligibility and nearby coverage now. A separated
            # receiver here is not necessarily a legal, seen, or accurate throw.
            routes = []
            for receiver in play["routes"]:
                if receiver not in now:
                    continue
                target = now[receiver]
                landmark = (target[0] - line[0]) * sign
                markers = [(math.dist(target, now[db]), db) for db in play["cover"] if db in now]
                if -4 <= landmark <= 6 and math.dist(q, target) <= 13 and markers:
                    sep, marker = min(markers)
                    routes.append((round(sep, 2), receiver, marker, round(landmark, 2)))
            first_cue = dict(frame=f, at=round((f-snap)/10, 1), rusher=rid,
                             blocker=min(beaten, key=lambda b: (math.dist(now[b], r), b)),
                             gap=round(gap, 2), routes=sorted(routes, reverse=True),
                             eventual_target=play["target"], graded=rid in play["graded"])
        prior_clear = clear
    if first_cue:
        hit = threats.get(first_cue["rusher"])
        first_cue["lead"] = None if hit is None else (hit-first_cue["frame"])/10
    return dict(cue=first_cue, early=any(f-snap <= 25 for f in threats.values()), sack=play["sack"],
                qb=play["qb"], release=(end-snap)/10, complete=play["complete"])


def run(args):
    plays = collect_plays(args)
    roster = list(records(args.roster))
    ids = {p["gsis_id"]: p["gsis_it_id"] for p in roster if p["gsis_id"] and p["gsis_it_id"]}
    names = {p["gsis_it_id"]: p["full_name"] for p in roster if p["gsis_it_id"]}
    for row in records(args.plays):
        p = plays.get((row["old_game_id"], row["play_id"]))
        if p:
            p.update(routes=set(), cover=set(), target=ids.get(row["receiver_player_id"]) if not p["sack"] else None,
                     complete=row["complete_pass"] == "1")
    for row in records(args.tracking / "scouting.csv.gz"):
        p = plays.get((row["gameId"], row["playId"]))
        if p and row["pff_role"] in ("Coverage", "Pass Route"):
            p["cover" if row["pff_role"] == "Coverage" else "routes"].add(row["nflId"])
    totals = Counter()
    examples = {}
    for path in sorted(args.tracking.glob("tracking_*.csv.gz")):
        game = path.name.removeprefix("tracking_").split(".")[0]
        with gzip.open(path, "rt", newline="") as stream:
            reader = csv.reader(stream)
            idx = {name: i for i, name in enumerate(next(reader))}
            for pid, rows in groupby(reader, key=lambda r: r[idx["playId"]]):
                play = plays.get((game, pid))
                if not play or not (s := see_play(play, rows, idx)):
                    continue
                cue = s["cue"]
                totals["all"] += 1
                if s["early"]:
                    totals["early"] += 1
                if s["sack"]:
                    totals["sack"] += 1
                if not cue:
                    continue
                lead = cue["lead"]
                open_short = [r for r in cue["routes"] if r[0] >= 2]
                window = ("before_threat" if lead is not None and lead > 0 else
                          "already_threat" if lead is not None else "never_near_before_release")
                option = "open_short" if open_short else "covered_short" if cue["routes"] else "no_short"
                finish = "sack" if s["sack"] else "complete" if s["complete"] else "other_pass"
                totals["cue"] += 1
                totals["cue." + window] += 1
                totals["cue." + finish] += 1
                totals["cue." + option] += 1
                if cue["graded"]:
                    totals["cue.graded"] += 1
                if cue["graded"] and lead is not None and lead >= .4:
                    totals["graded_400ms." + option + "." + finish] += 1
                if lead is not None and lead >= .4:
                    totals["400ms." + option + "." + finish] += 1
                if open_short and cue["eventual_target"] in [r[1] for r in open_short]:
                    totals["cue.eventual_target_open_short." + finish] += 1
                key = window + "." + option + "." + finish
                if key not in examples and (lead is None or lead >= .4):
                    best = cue["routes"][0] if cue["routes"] else None
                    examples[key] = dict(game=game, play=pid, qb=names.get(s["qb"]), rusher=names.get(cue["rusher"]),
                        blocker=names.get(cue["blocker"]), at=cue["at"], lead=lead, gap=cue["gap"],
                        receiver=names.get(best[1]) if best else None, closest=names.get(best[2]) if best else None,
                        separation=best[0] if best else None, target=names.get(cue["eventual_target"]), terminal=s["release"])
    print(json.dumps(dict(counts=dict(sorted(totals.items())), examples=examples), indent=2))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tracking", type=Path)
    parser.add_argument("plays", type=Path)
    parser.add_argument("roster", type=Path)
    run(parser.parse_args())
