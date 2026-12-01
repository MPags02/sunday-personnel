"""Advance an ordinary signed GM career and reopen its weekly WR rushing film and official ledgers."""

import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path
import runpy
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Tools"))
from audit_simulation import advance_offseason, read_career

engine = runpy.run_path(str(ROOT / "Windows/test-spring-bid-order.py"))["engine"]


def chart(line):
    use = (line.get("rushUsage") or {}).get("receiverSweeps") or {}
    return Counter(
        {
            key: use.get(key, 0)
            for key in ("carries", "yards", "touchdowns", "firstDowns")
        }
    )


def check_week(send, game, user, year, found, season, inspect):
    work = defaultdict(Counter)
    for play in game["events"]:
        motion = play.get("receiverMotion")
        if not motion:
            continue
        receiver = motion["receiverID"]
        assert (
            receiver in play["offensiveUnit"]
            and motion["edgeID"] in play["defensiveUnit"]
        )
        if motion["handoff"]:
            assert (
                play["carrierID"] == receiver
                and play.get("passerID") is None
                and play.get("targetID") is None
            )
            assert (
                motion["blockerID"] in play["offensiveUnit"]
                and motion["forceID"] in play["defensiveUnit"]
            )
            td = int(
                play["points"] >= 6 and play.get("scoringTeam") == play["offenseID"]
            )
            result = Counter(
                carries=1,
                yards=play["yards"],
                touchdowns=td,
                firstDowns=int(td or play["firstDown"]),
            )
            work[str(receiver)].update(result)
            if user == play["offenseID"]:
                season[str(receiver)].update(result)
            kind = (
                "fumble"
                if play["kind"] == "fumble"
                else "touchdown"
                if td
                else "loss"
                if play["yards"] < 0
                else "gain"
            )
        else:
            kind = "fake"
            assert play.get("carrierID") != receiver
        found[kind] += 1
        if kind in inspect:
            continue
        page = send("view", screen=f"Box/{play['offenseID']}/player/{receiver}")
        row = next(r for r in page["rows"] if r["key"] == str(play["id"]))
        chart_text = " ".join(row.get("snapChart", []))
        if kind == "fake":
            assert "Jet fake" in chart_text, row
        else:
            assert (
                "Jet handoff" in str(row)
                and "Perimeter block" in chart_text
                and "Edge block" in chart_text
            ), row
        inspect[kind] = {
            "year": year,
            "date": game["playedFixture"]["scheduled"]["week"],
            "id": play["id"],
            "name": page["title"],
            "cells": row["cells"],
            "credits": row.get("detail"),
            "chart": row.get("snapChart"),
        }
    for player, line in game["players"].items():
        assert chart(line) == work[player], (year, player, chart(line), work[player])


def run_blocks(line):
    return ((line.get("film") or {}).get("assignments") or {}).get("blocks", 0)


def check_blocks(game, user, season, examples):
    expected = Counter()
    for play in game["events"]:
        unit = play.get("offensiveUnit", [])
        if (play["kind"] not in ("run", "fumble") or play.get("attack") is None
                or play.get("pass") is not None or play.get("carrierID") is None or len(unit) != 11):
            continue
        assigned = list(unit[2:7])
        motion = play.get("receiverMotion") or {}
        if motion.get("handoff") and motion.get("sealed") is not None:
            lead = motion["blockerID"]
            assert lead in unit[7:11] and lead not in assigned
            assigned.append(lead)
            examples["sealed" if motion["sealed"] else "defender stayed outside"] += 1
        expected.update(map(str, assigned))
        if play["offenseID"] == user:
            season.update(map(str, assigned))
    assert all(run_blocks(game["players"][player]) == value for player, value in expected.items())
    assert all(run_blocks(line) == expected[player] for player, line in game["players"].items())


def replay(binary, folder, years, promote, seed, club, rank, interview=None, verify_blocks=False):
    folder.mkdir(parents=True)
    history, examples = [], {}
    with engine(binary, folder) as send:
        opening = send("new", seed=seed)
        save = folder / (opening["careerID"] + ".career")
        if interview is not None:
            club = int(opening["rows"][interview - 1]["key"])
        send("job", key=str(club))
        current = read_career(save, include_history=False)
        people = {str(p["id"]): p for p in current["clubs"][club]["players"]}
        roster = send("view", screen="Roster")
        receivers = [r for r in roster["rows"] if people[r["key"]]["position"] == "WR"]
        selected = receivers[rank - 1]
        if promote:
            for _ in range(2):
                send("raise", screen="Roster", key=selected["key"])
        for year in range(2026, 2026 + years):
            season, found, games = defaultdict(Counter), Counter(), set()
            blocks, perimeter = Counter(), Counter()
            for _ in range(18):
                send("week")
                state = read_career(save, include_history=False)
                book = state.get("latestGame")
                if not book:
                    continue
                date = book["playedFixture"]["scheduled"]
                if date["year"] == year and date["week"] not in games:
                    games.add(date["week"])
                    check_week(
                        send, book, state["userClub"], year, found, season, examples
                    )
                    if verify_blocks:
                        check_blocks(book, state["userClub"], blocks, perimeter)
            assert len(games) == 17
            send("seasonEnd")
            send("load", key=save.stem)
            state = read_career(save)
            local = state["teamStatistics"][str(state["userClub"])]
            if verify_blocks:
                assert all(run_blocks(local[player]) == count for player, count in blocks.items())
                assert all(run_blocks(line) == blocks[player] for player, line in local.items())
            for player, line in local.items():
                assert chart(line) == season[player], (
                    year,
                    player,
                    chart(line),
                    season[player],
                )
            for player, line in state["statistics"].items():
                if verify_blocks and run_blocks(line):
                    archived = next(r for r in state["playerHistory"][player] if r["year"] == year)
                    assert run_blocks(archived["line"]) == run_blocks(line)
                if chart(line)["carries"]:
                    archived = next(
                        r for r in state["playerHistory"][player] if r["year"] == year
                    )
                    assert chart(archived["line"]) == chart(line)
            own = send("view", screen="Roster")
            row = next((r for r in own["rows"] if r["key"] == selected["key"]), None)
            history.append(
                {
                    "year": year,
                    "games": len(games),
                    "film": dict(found),
                    **({"perimeterBlocks": dict(perimeter)} if verify_blocks else {}),
                    "club": state["userClub"],
                    "selected": dict(season[selected["key"]]),
                    "depth": row["cells"] if row else None,
                    "reopened_season_stats": [
                        t
                        for t in (row or {}).get("detail", "").splitlines()
                        if "rush yd" in t
                    ],
                }
            )
            print(year, found, flush=True)
            if year + 1 < 2026 + years:
                advance_offseason(send, save.stem, year)
    (folder / "receipts.json").write_text(
        json.dumps(
            {
                "depth_choice": selected["cells"],
                "seed": seed,
                "club": club,
                "promoted": promote,
                "seasons": history,
                "film": examples,
            },
            indent=2,
            ensure_ascii=False,
        )
        + "\n",
        encoding="utf-8",
    )


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("engine", type=Path)
    cli.add_argument("fresh_directory", type=Path)
    cli.add_argument("--years", type=int, default=3)
    cli.add_argument("--promote", action="store_true")
    cli.add_argument("--seed", type=int, default=28501)
    cli.add_argument("--club", type=int, default=4)
    cli.add_argument("--interview", type=int, choices=(1, 2, 3), help="Accept this offer from the new league")
    cli.add_argument("--rank", type=int, default=3)
    cli.add_argument("--verify-blocks", action="store_true", help="Check game, season and archived run-block assignments against film")
    opts = cli.parse_args()
    replay(
        opts.engine.resolve(),
        opts.fresh_directory.resolve(),
        opts.years,
        opts.promote,
        opts.seed,
        opts.club,
        opts.rank,
        opts.interview,
        opts.verify_blocks,
    )
