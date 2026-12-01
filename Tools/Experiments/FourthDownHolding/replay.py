"""Create a signed GM week, replay it with another Windows build and verify the reopened gamebook."""

import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import runpy
import shutil
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Tools"))
from audit_simulation import read_career

engine = runpy.run_path(str(ROOT / "Windows/test-spring-bid-order.py"))["engine"]


def checkpoint(binary, folder, seed, week):
    folder.mkdir(parents=True)
    with engine(binary.resolve(), folder.resolve()) as send:
        market = send("new", seed=seed)
        path = folder / (market["careerID"] + ".career")
        send("job", key=market["rows"][0]["key"])
        for _ in range(1, week):
            send("week")
        state = read_career(path, include_history=False)
        assert state["week"] == week and state["year"] == 2026
        print(path)


def game(binary, folder, original, number, advance=True):
    folder.mkdir(parents=True)
    save = folder / original.name
    shutil.copyfile(original, save)
    with engine(binary.resolve(), folder.resolve()) as send:
        send("load", key=save.stem)
        if advance:
            send("week")
            send("load", key=save.stem)
        state = read_career(save, include_history=False)
        book = state["latestGame"]
        events = book["events"]
        index = next(i for i, p in enumerate(events) if p["id"] == number)
        p = events[index]
        next_play = events[index + 1] if index + 1 < len(events) else {}
        name = {p["id"]: p["name"] for t in state["clubs"] for p in t["players"]}
        offense = p["offenseID"]
        assert p["down"] == 4 and "holding on" in p["detail"].lower()
        accepted = p["kind"] == "offensivePenalty"
        film_page = send("view", screen="Film")
        row = next(r for r in film_page["rows"] if r["key"] == str(number))
        box = send("view", screen=f"Box/{offense}")
        accepted_total = int(
            next(r for r in box["rows"] if r["key"] == "stat-Accepted penalties")[
                "cells"
            ][1]
        )
        charged = send("view", screen=f"Box/{offense}/stat/Accepted penalties")
        assert (str(number) in {r["key"] for r in charged["rows"]}) == accepted
        counted = sum(
            (e["kind"] == "offensivePenalty" and e["offenseID"] == offense)
            or (e["kind"] == "defensivePenalty" and e["offenseID"] != offense)
            for e in events
        )
        assert accepted_total == counted
        attempts = Counter(
            e["passerID"]
            for e in events
            if e["kind"] in ("completion", "incompletion", "interception")
            and e.get("passerID") is not None
        )
        carries, rushing_yards, sacks_taken = Counter(), Counter(), Counter()
        for snap in events:
            runner = snap.get("carrierID")
            if runner is not None and snap["kind"] in ("run", "scramble", "fumble", "kneel"):
                carries[runner] += 1
                rushing_yards[runner] += snap["yards"]
            if snap["kind"] == "sack" and snap.get("passerID") is not None:
                sacks_taken[snap["passerID"]] += 1
        for id, line in book["players"].items():
            assert line["attempts"] == attempts[int(id)]
            assert line["rushes"] == carries[int(id)]
            assert line["rushYards"] == rushing_yards[int(id)]
            assert line["sacksTaken"] == sacks_taken[int(id)]
        if accepted:
            assert p.get("passerID") is None and p.get("carrierID") is None
        else:
            blocker = p["declinedHoldingOn"]
            assert blocker in p["offensiveUnit"] and p["yards"] < p["toGo"]
            assert any(
                "Penalty declined" in line and name[blocker] in line
                for line in row["snapChart"]
            )
            snaps = send("view", screen=f"Box/{offense}/player/{blocker}")
            assert str(number) in {r["key"] for r in snaps["rows"]}
            if p["quarter"] == next_play.get("quarter") and not p["points"]:
                assert next_play["offenseID"] != offense and next_play["down"] == 1
                assert next_play["spot"] == 100 - p["spot"] - p["yards"]
        stop = next((e for e in events[index + 1 :] if e["offenseID"] != offense), None)
        extra_points = sum(
            e["points"]
            for e in events[index + 1 :]
            if e["id"] < (stop or {"id": 10**6})["id"]
            and e.get("scoringTeam") == offense
        )
        if not advance:
            assert save.read_bytes() == original.read_bytes()
        return {
            "input_sha256": hashlib.sha256(original.read_bytes()).hexdigest(),
            "user_club": state["userClub"],
            "home": book["homeID"],
            "away": book["awayID"],
            "fixture": book["playedFixture"]["scheduled"],
            "final": [book["homePoints"], book["awayPoints"]],
            "quarter": p["quarter"],
            "seconds": p["seconds"],
            "offense": offense,
            "spot": p["spot"],
            "needed": p["toGo"],
            "play": number,
            "kind": p["kind"],
            "yards": p["yards"],
            "original_kind": p.get("traceHoldingKind"),
            "original_gain": p.get("traceHoldingGain"),
            "passer": name.get(p.get("passerID")),
            "runner": name.get(p.get("carrierID")),
            "runner_game_totals": (
                {"carries": carries[p["carrierID"]], "yards": rushing_yards[p["carrierID"]]}
                if p.get("carrierID") is not None else None
            ),
            "target": name.get(p.get("targetID")),
            "quarterback_hit": name.get(p.get("rusherID")),
            "detail": p["detail"],
            "accepted_team_penalties": accepted_total,
            "film_result": row["cells"],
            "flag_on_snap_chart": [
                line
                for line in (row.get("snapChart") or [])
                if "Penalty declined" in line
            ],
            "next": {
                k: next_play.get(k)
                for k in ("quarter", "offenseID", "spot", "down", "toGo", "kind")
            },
            "points_before_next_possession": extra_points,
        }


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("binary", type=Path)
    cli.add_argument("fresh", type=Path)
    source = cli.add_mutually_exclusive_group(required=True)
    source.add_argument("--seed", type=int)
    source.add_argument("--checkpoint", type=Path)
    source.add_argument(
        "--filed", type=Path, help="Reopen an already filed game without advancing."
    )
    cli.add_argument("--week", type=int)
    cli.add_argument("--play", type=int)
    args = cli.parse_args()
    if args.seed is not None:
        if not args.week:
            cli.error("--seed needs --week")
        checkpoint(args.binary, args.fresh, args.seed, args.week)
    else:
        if args.play is None:
            cli.error("--checkpoint or --filed needs --play")
        print(
            json.dumps(
                game(
                    args.binary,
                    args.fresh,
                    args.checkpoint or args.filed,
                    args.play,
                    advance=args.filed is None,
                ),
                ensure_ascii=False,
                indent=2,
            )
        )
