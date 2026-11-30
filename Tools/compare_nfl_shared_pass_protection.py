"""Measure shared first pass-block opponents in NFL Big Data Bowl 2023 PFF charts.

Requires pandas. Optional original NFL tracking measures simultaneous proximity,
a positional observation and not a judgment that either player's block succeeded.
Input paths may be ordinary CSVs or gzipped CSVs.
"""
import argparse
from itertools import combinations, groupby
import json
from pathlib import Path

import numpy as np
import pandas as pd


KEY = ["gameId", "playId"]
LINE = {"LT": "OT", "LG": "OG", "C": "C", "RG": "OG", "RT": "OT"}
FRONT_END = {"pass_forward", "qb_sack", "qb_strip_sack", "run"}


def assigned_blockers(chart_file, play_file):
    chart = pd.read_csv(chart_file, usecols=KEY + ["nflId", "pff_role", "pff_positionLinedUp", "pff_nflIdBlockedPlayer"])
    plays = pd.read_csv(play_file, usecols=["old_game_id", "play_id", "qb_dropback", "season_type", "play_type", "two_point_attempt"], low_memory=False)
    official = plays[(plays.qb_dropback == 1) & (plays.season_type == "REG") & (plays.play_type != "no_play") & (plays.two_point_attempt != 1)]
    official = official.rename(columns={"old_game_id": "gameId", "play_id": "playId"})
    chart = chart.merge(official[KEY], on=KEY, validate="many_to_one")
    blockers = chart[(chart.pff_role == "Pass Block") & chart.pff_nflIdBlockedPlayer.notna()].copy()
    rushers = chart[chart.pff_role == "Pass Rush"][KEY + ["nflId"]].rename(columns={"nflId": "rusher"})
    blockers = blockers.merge(rushers, left_on=KEY + ["pff_nflIdBlockedPlayer"], right_on=KEY + ["rusher"], validate="many_to_one")
    blockers["position"] = blockers.pff_positionLinedUp.map(LINE)
    blockers["offensive_line"] = blockers.position.notna()
    opponents = blockers.groupby(KEY + ["rusher"]).offensive_line
    blockers["shared_on_line"] = opponents.transform("sum") > 1
    blockers["has_non_line_blocker"] = opponents.transform("sum") < opponents.transform("size")
    return chart[KEY].drop_duplicates(), blockers


def close_frames(play, pairs, radius, minimum_frames):
    """Compare each charted guard/center pair on its named rusher before the play's resolution."""
    starts = play[play.event.isin({"ball_snap", "autoevent_ballsnap"})].frameId
    ends = play[play.event.isin(FRONT_END)].frameId
    if starts.empty or ends.empty or ends.min() <= starts.min():
        return []
    start, end = int(starts.min()), int(ends.min())
    frames = play[play.frameId.between(start, end) & play.nflId.notna()]
    xy = frames.pivot(index="frameId", columns="nflId", values=["x", "y"]).reindex(range(start, end + 1))
    results = []
    for rusher, group in pairs.groupby("rusher"):
        for left, right in combinations(group.itertuples(), 2):
            positions = {left.pff_positionLinedUp, right.pff_positionLinedUp}
            if positions not in ({"LG", "C"}, {"RG", "C"}):
                continue
            ids = [left.nflId, right.nflId, rusher]
            if not all(player in xy["x"] for player in ids):
                continue
            # Missing coordinates interrupt a measured stretch of contact.
            coordinates = xy.loc[:, [(axis, player) for player in ids for axis in ["x", "y"]]]
            if not coordinates.notna().all(axis=1).any():
                continue
            distances = [np.hypot(xy["x"][blocker] - xy["x"][rusher], xy["y"][blocker] - xy["y"][rusher]) for blocker in ids[:2]]
            farther = np.maximum(*distances)
            longest = max((sum(1 for _ in run) for within, run in groupby(farther <= radius) if within), default=0)
            pair = {"rusher": int(rusher), "blockers": [int(left.nflId), int(right.nflId)], "longest_frames": longest}
            if longest >= minimum_frames:
                def arrival(distance):
                    stretch = (distance <= radius).rolling(minimum_frames).sum() == minimum_frames
                    return int(stretch[stretch].index[0] - minimum_frames + 1)
                first_a, first_b = (arrival(distance) for distance in distances)
                joint = arrival(farther)
                pair["first_blocker_seconds"] = (min(first_a, first_b) - start) / 10
                pair["between_arrivals_seconds"] = abs(first_a - first_b) / 10
                pair["joint_seconds"] = (joint - start) / 10
                pair["seconds_until_resolution"] = (end - joint) / 10
            results.append(pair)
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("scouting", type=Path, help="pffScoutingData.csv from NFL Big Data Bowl 2023")
    parser.add_argument("plays", type=Path, help="nflverse 2021 regular-season play-by-play CSV")
    parser.add_argument("--tracking", type=Path, nargs="+", help="Weekly or individual-game NFL tracking CSVs")
    parser.add_argument("--radius", type=float, default=1.5, help="Maximum distance from each blocker to the rusher in yards")
    parser.add_argument("--frames", type=int, default=3, help="Minimum consecutive 10 Hz samples with both blockers in range")
    args = parser.parse_args()
    if args.radius <= 0 or args.frames < 1:
        parser.error("radius and frames must be positive")
    plays, blockers = assigned_blockers(args.scouting, args.plays)
    eligible = blockers[blockers.offensive_line & ~blockers.has_non_line_blocker]
    by_position = {}
    for position, rows in eligible.groupby("position"):
        by_position[position] = {"named_assignments": len(rows), "also_assigned_another_lineman": int(rows.shared_on_line.sum())}
    result = {"games": int(plays.gameId.nunique()), "dropbacks": len(plays), "no_non_lineman_assigned_to_named_rusher": by_position}

    if args.tracking:
        pairs = eligible[eligible.shared_on_line].groupby(KEY)
        seen = set()
        checked = joint = 0
        positive = negative = None
        timing = []
        for path in args.tracking:
            tracking = pd.read_csv(path, usecols=KEY + ["nflId", "frameId", "x", "y", "event"])
            for key, play in tracking.groupby(KEY, sort=False):
                if key not in pairs.indices or key in seen:
                    continue
                seen.add(key)
                for pair in close_frames(play, pairs.get_group(key), args.radius, args.frames):
                    checked += 1
                    both = pair["longest_frames"] >= args.frames
                    joint += int(both)
                    if both:
                        timing.append([pair["first_blocker_seconds"], pair["between_arrivals_seconds"],
                                       pair["joint_seconds"], pair["seconds_until_resolution"]])
                    if both and positive is None:
                        positive = dict(game=int(key[0]), play=int(key[1]), **pair)
                    if pair["longest_frames"] == 0 and negative is None:
                        negative = dict(game=int(key[0]), play=int(key[1]), **pair)
        metrics = ["first_blocker_seconds", "between_arrivals_seconds", "joint_seconds", "seconds_until_resolution"]
        medians = dict(zip(metrics, np.median(timing, axis=0))) if timing else {}
        result["unassisted_by_non_line_blocker_center_guard_pairs"] = {
            "checked": checked, "jointly_close": joint, "yards": args.radius, "consecutive_frames": args.frames,
            "median_timing_when_jointly_close": medians, "jointly_close_example": positive, "never_jointly_close_example": negative,
        }
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
