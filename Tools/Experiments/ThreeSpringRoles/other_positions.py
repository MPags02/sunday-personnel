"""Follow a receiver and a tackle who change clubs, then keep or release each after the team's last game."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
from shutil import copyfile

from cohort import engine, read_career


def write(path, record):
    path.write_text(json.dumps(record, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def prepare(executable, root, seed, position, opening_index, depth):
    folder = root / str(seed)
    checkpoint = folder / "checkpoint"
    checkpoint.mkdir(parents=True, exist_ok=False)
    with engine(executable, checkpoint) as send:
        key = send("new", seed=seed)["careerID"]
        path = checkpoint / (key + ".career")
        buyer = read_career(path, include_history=False)["openings"][opening_index]
        send("job", key=str(buyer))
        for _ in range(8):
            send("week")
        game = read_career(path, include_history=False)
        assert game["week"] == 9 and game["userClub"] == buyer
        reserve = next(p for p in reversed(game["clubs"][buyer]["players"])
                       if p["position"] == position and not p.get("weeksOut", 0))
        reserve_key = f"{buyer}/player/{reserve['id']}"
        targets = []
        for team in game["clubs"]:
            if team["id"] == buyer:
                continue
            for player in team["players"]:
                if player["position"] != position or player.get("weeksOut", 0) or not 23 <= player["age"] <= 29:
                    continue
                line = game["teamStatistics"].get(str(team["id"]), {}).get(str(player["id"]), {})
                if line.get("snaps", 0) >= 180:
                    targets.append((team, player, line["snaps"]))

        deal = None
        for seller, player, _ in sorted(targets, key=lambda t: abs(t[2] - 300))[:24]:
            club = seller["id"]
            desk = f"Trade/{club}"
            proposal = send("tradeTarget", key=str(player["id"]), option=str(club))
            picks = [r for r in proposal["rows"] if r["key"].startswith(f"{buyer}/pick/")]
            send("addTradeAsset", key=reserve_key, screen=desk)
            for round_number in (5, 4, 3, 2):
                label = f"{game['year'] + 1} R{round_number}"
                pick = next((r for r in picks if r["cells"][0].startswith(label)), None)
                if pick is None:
                    continue
                reply = send("addTradeAsset", key=pick["key"], screen=desk)
                if any(a["code"] == "completeProposal" for a in reply["actions"]):
                    send("completeProposal", screen=desk)
                    deal = seller, player, pick["cells"][0]
                    break
                send("removeTradeAsset", key=pick["key"], screen=desk)
            if deal:
                break
            send("removeTradeAsset", key=reserve_key, screen=desk)
            send("removeTradeAsset", key=f"{club}/player/{player['id']}", screen=desk)
        assert deal, "No club accepted an offer in the specified range"
        seller, player, pick = deal
        player_key = str(player["id"])
        roster = send("view", screen="Roster")
        row = next(r for r in roster["rows"] if r["key"] == player_key)
        move = "lower" if depth == "last" else "raise"
        while any(a["code"] == move for a in row.get("actions", [])):
            roster = send(move, key=player_key, screen="Roster")
            row = next(r for r in roster["rows"] if r["key"] == player_key)
        for _ in range(13):
            send("week")
        game = read_career(path, include_history=False)
        assert game["week"] == 22
        assert not any(f["week"] == 22 and buyer in (f["home"], f["away"]) for f in game["schedule"])
        splits = {c["name"]: game["teamStatistics"].get(str(c["id"]), {}).get(player_key, {})
                  for c in [seller, game["clubs"][buyer]]}
        write(folder / "case.json", dict(cid=key, club=buyer, source=seller["id"], id=player["id"],
              position=position, name=player["name"], price=pick, outgoingPlayer=reserve["name"], depthDecision=depth, splits=splits))


def contract_decision(executable, folder, arm, choice):
    case = json.loads((folder / "case.json").read_bytes())
    saved = folder / arm / choice
    saved.mkdir(parents=True, exist_ok=False)
    key, pid = case["cid"], case["id"]
    path = saved / (key + ".career")
    copyfile(folder / "checkpoint" / path.name, path)
    with engine(executable, saved) as send:
        send("load", key=key)
        if choice == "release":
            roster = send("view", screen="Roster")
            row = next(r for r in roster["rows"] if r["key"] == str(pid))
            assert any(a["code"] == "release" for a in row.get("actions", []))
            send("release", key=str(pid))
        send("week")
        send("retention")
        send("load", key=key)
        game = read_career(path)
        assert game["week"] == 23
        active = next(((t, p) for t in game["clubs"] for p in t["players"] if p["id"] == pid), None)
        free_agent = next((p for p in game["market"]["freeAgents"] if p["id"] == pid), None)
        assert bool(active) != bool(free_agent)
        player = active[1] if active else free_agent
        season = game["playerHistory"][str(pid)][-1]
        room = ("Roster" if active else "Free agents") if game.get("userClub") is not None else "Office"
        page = send("view", screen=room)
        row = next((r for r in page.get("rows", []) if r["key"] == str(pid)), None)
        if game.get("userClub") == case["club"]:
            assert row and row["cells"]
        write(saved / "reopened-contract-and-growth.json", dict(name=player["name"],
              currentClub=active[0]["name"] if active else None, observer=game.get("userClub"), room=page["title"],
              currentCard=row["cells"] if row else None, springSkills=player["skills"],
              development=season.get("development"), seasonSnaps=season["line"]["snaps"]))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("folder", type=Path)
    parser.add_argument("arm", help="A new result directory name, for example original or candidate")
    parser.add_argument("--prepare", action="store_true", help="Make both championship checkpoints with this engine")
    args = parser.parse_args()
    scenarios = [(778013, "WR", 0, "last"), (778127, "OT", 2, "first")]
    with ThreadPoolExecutor(max_workers=2) as pool:
        if args.prepare:
            tasks = [pool.submit(prepare, args.engine, args.folder, *s) for s in scenarios]
            for task in tasks:
                task.result()
        tasks = [pool.submit(contract_decision, args.engine, args.folder / str(seed), args.arm, decision)
                 for seed, *_ in scenarios for decision in ["keep", "release"]]
        for task in tasks:
            task.result()
