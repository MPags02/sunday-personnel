"""Play three ordinary seasons, checking named loss tackles against individual game and season lines."""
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
KINDS = {"run": "rushes", "scramble": "rushes", "completion": "catches", "sack": "sacks"}


def recorded_loss(play):
    kind = play["kind"]
    if play["yards"] >= 0 or kind not in KINDS:
        return None
    first = (play.get("tackle") or {}).get("playerID")
    if kind == "sack":
        finish = play.get("pass", {}).get("sackFinish") or {}
        if finish.get("sharedID") is not None:
            return None
        if play["points"] == 2 and play.get("scoringTeam") != play["offenseID"] and play["spot"] + play["yards"] == 0:
            first = finish.get("firstID")
        elif first != finish.get("firstID"):
            return None
    if first not in play["defensiveUnit"]:
        return None
    return str(first), KINDS[kind]


def observed(line):
    sample = line.get("lossTackles") or {}
    return Counter({key: sample.get(key, 0) for key in ("rushes", "catches", "sacks")})


def read_game(game, season, checks, team):
    source = defaultdict(Counter)
    results = Counter()
    for play in game["events"]:
        credit = recorded_loss(play)
        if credit:
            player, kind = credit
            source[player][kind] += 1
            results[kind] += 1
            if play["offenseID"] != team:
                season[player][kind] += 1
        elif play["yards"] < 0 and play["kind"] in KINDS:
            results["withoutIndividualCredit"] += 1
    if checks:
        for player, line in game["players"].items():
            assert observed(line) == source[player], (game["playedFixture"], player, source[player], observed(line))
    return results


def overview(state, checks, local):
    league = Counter()
    named = []
    has_chart = False
    people = {str(p["id"]): p for c in state["clubs"] for p in c["players"]}
    for player, line in state["statistics"].items():
        sample = observed(line)
        league.update(sample)
        has_chart |= "lossTackles" in line
        if player in ("427", "429"):
            named.append({"name": people.get(player, {}).get("name", player), "id": player,
                          "snaps": line["snaps"], "pressures": line["pressures"], "sacks": line["defensiveSacks"],
                          "firstContacts": line.get("runContacts", {}), "lossTackles": dict(sample) if "lossTackles" in line else None})
    if checks:
        local_lines = state["teamStatistics"][str(state["userClub"])]
        for player, line in local_lines.items():
            assert observed(line) == local[player], (state["year"], player, observed(line), local[player])
    return dict(league) if has_chart else None, named


def campaign(executable, folder, candidate, promote):
    folder.mkdir(parents=True)
    receipts = []
    with engine(executable, folder) as send:
        jobs = send("new", seed=28501)
        save = folder / (jobs["careerID"] + ".career")
        send("job", key="4")
        if promote:
            for _ in range(2):
                send("raise", screen="Roster", key="427")
        for year in range(2026, 2029):
            season, results, games = defaultdict(Counter), Counter(), {}
            for _ in range(18):
                send("week")
                state = read_career(save, include_history=False)
                book = state.get("latestGame")
                if book is None:
                    continue
                date = book["playedFixture"]["scheduled"]
                if date["year"] != year or date["week"] in games:
                    continue
                games[date["week"]] = [book["homeID"], book["awayID"], book["homePoints"], book["awayPoints"]]
                results.update(read_game(book, season, candidate, state["userClub"]))
            assert len(games) == 17
            send("seasonEnd")
            send("load", key=save.stem)
            end = read_career(save, include_history=False)
            league, named = overview(end, candidate, season)
            rows = send("view", screen=f"Leaders/{year}/tacklesForLoss")["rows"] if candidate else []
            receipts.append({"year": year, "club": end["userClub"], "games": games, "film": dict(results),
                             "league": league, "depthChoice": named, "leaders": [r["cells"] for r in rows[:3]]})
            print(year, len(games), dict(results), league, flush=True)
            if year < 2028:
                advance_offseason(send, save.stem, year)
        if candidate:
            table = send("view", screen="Leaders/career/tacklesForLoss")
            assert table["rows"] and "tackles for loss" in str(table["columns"]).lower()
    (folder / "seasons.json").write_text(json.dumps(receipts, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("engine", type=Path)
    cli.add_argument("new_save_directory", type=Path)
    cli.add_argument("--candidate", action="store_true")
    cli.add_argument("--promote-carter-jackson", action="store_true")
    args = cli.parse_args()
    campaign(args.engine, args.new_save_directory.resolve(), args.candidate, args.promote_carter_jackson)
