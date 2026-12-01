"""Follow an on-clock shortlist through an ordinary, saved Windows draft."""
import argparse
import json
from pathlib import Path
import re
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import advance_market, choose, pickable, prospects, session
from audit_simulation import read_career


def write(path, data):
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False), encoding="utf8")


def active(page, code):
    return next((a for a in page.get("actions", []) if a["code"] == code), None)


def record(row):
    card = row["scouting"]
    return {f: card.get(f) for f in ("name", "position", "rank", "round", "boardRole", "confidence", "brief", "visits", "depthTitle")} | {"id": row["key"]}


def prepare(engine, output, seed, job, positions):
    output.mkdir(parents=True, exist_ok=False)
    saves = output / "saves"
    saves.mkdir()
    with session(engine, saves) as send:
        jobs = send("new", seed=seed)
        career = jobs["careerID"]
        save = saves / (career + ".career")
        offer = jobs["rows"][job]
        send("job", key=offer["key"])
        board = send("view", screen="Scouting")
        selected = []
        for pos in positions:
            pool = [r for r in prospects(board) if r["scouting"]["position"] == pos]
            selected += pool[:3]
        for row in selected:
            card = row["scouting"]
            role = next(r["name"] for r in card["roles"] if r["teamRole"])
            key = row["key"]
            board = send("boardRole", screen="Scouting", key=key, option=role)
            fresh = next(r for r in prospects(board) if r["key"] == key)
            if not any(a["code"] == "film" and a.get("option") == role for a in fresh["actions"]):
                send("week")
            board = send("film", screen="Scouting", key=key, option=role)
            board = send("pin", screen="Scouting", key=key)
        notes = [record(r) for r in prospects(board) if r["scouting"]["pinned"]]
        write(output / "shortlist.json", {"seed": seed, "club": offer["cells"], "positions": positions, "players": notes})
        send("seasonEnd")
        advance_market(send)
        shutil.copyfile(save, output / "before-draft.career")
        print("ready", seed, offer["cells"], [(r["name"], r["position"], r["rank"]) for r in notes], flush=True)


def fork(save, folder):
    folder.mkdir(parents=True, exist_ok=False)
    career = read_career(save, include_history=False)["id"]
    target = folder / (career + ".career")
    shutil.copyfile(save, target)
    return career, target


def priority(pool, positions):
    pins = [r for r in pool if r["scouting"]["pinned"]]
    for pos in positions:
        matched = [r for r in pins if r["scouting"]["position"] == pos]
        if matched:
            return matched[0]
    return choose(pool, positions)


def clock(engine, prepared, output, require_offer):
    notes = json.loads((prepared / "shortlist.json").read_text(encoding="utf8"))
    career, save = fork(prepared / "before-draft.career", output)
    with session(engine, output, career) as send:
        board = send("draft")
        while board.get("phase") == "Draft":
            incoming = next((a for a in board["actions"] if a.get("option") == "Draft pick offer"), None)
            pool = pickable(board)
            if not require_offer or incoming:
                for pos in notes["positions"]:
                    at_position = [r for r in pool if r["scouting"]["position"] == pos]
                    if any(r["scouting"]["pinned"] for r in at_position) or not at_position:
                        continue
                    row = at_position[0]
                    role = next(r["name"] for r in row["scouting"]["roles"] if r["teamRole"])
                    board = send("boardRole", screen="Scouting", key=row["key"], option=role)
                    if any(a["code"] == "film" and a.get("option") == role for a in row["actions"]):
                        send("film", screen="Scouting", key=row["key"], option=role)
                    board = send("pin", screen="Scouting", key=row["key"])
                pool = pickable(board)
                target = priority(pool, notes["positions"])
                # Commit to our actual board before viewing the other team's terms.
                others = [record(r) for r in pool if r["scouting"]["pinned"] and r != target]
                state = {"seed": notes["seed"], "positions": notes["positions"], "clock": board["subtitle"], "target": record(target), "others": others}
                if incoming:
                    offer = send("view", screen=incoming["option"])
                    state["incoming"] = {k: offer[k] for k in ("title", "subtitle", "actions", "rows")}
                write(output / "decision.json", state)
                shutil.copyfile(save, output / "decision.career")
                print("clock", notes["seed"], state["clock"], target["scouting"]["name"], state.get("incoming", {}).get("subtitle", "manual"), flush=True)
                return
            target = priority(pool, notes["positions"])
            board = send("pick", key=target["key"], screen="Scouting")
        print("no incoming offer", notes["seed"], flush=True)


def propose(send, distance, bonus_round):
    desk = send("view", screen="Draft trade")
    current = int(re.search(r"#(\d+)", desk["subtitle"])[1])
    for partner in desk["rows"]:
        turn = re.search(r"#(\d+)", partner["cells"][1])
        if not turn or int(turn[1]) < current + distance:
            continue
        club = partner["key"]
        route = "Trade/" + club
        board = send("tradeCurrentPick", screen=route, key=club, option=partner["actions"][0]["option"])
        rights = [row for row in board["rows"] if row["key"].startswith(club + "/pick/")]
        first = next(r for r in rights if re.search(r"#" + turn[1] + r"\b", r["cells"][0]))
        second = next((r for r in rights if r != first and "#" in r["cells"][0] and re.search(r"R" + str(bonus_round) + r"\b", r["cells"][0])), None)
        board = send("addTradeAsset", screen=route, key=first["key"])
        if second:
            board = send("addTradeAsset", screen=route, key=second["key"])
        if active(board, "completeProposal"):
            return route, board, [r["key"] for r in [first, second] if r]
    raise ValueError("No club accepted this distance and compensation")


def revisit(engine, saved_clock, output, distance, bonus_round):
    career, _ = fork(saved_clock / "decision.career", output)
    with session(engine, output, career) as send:
        route, page, _ = propose(send, distance, bonus_round)
        terms = active(page, "completeProposal")["confirm"]
        link = next((a for a in page["actions"] if a.get("title", "").startswith("Pinned prospects")), None)
        if link:
            shortlist = send("view", screen=link["option"])
            actual_board = send("view", screen="Scouting")
            expected = [r for r in pickable(actual_board) if r["scouting"]["pinned"]]
            assert [r["key"] for r in shortlist["rows"]] == [r["key"] for r in expected]
            for actual, source in zip(shortlist["rows"], expected):
                card = source["scouting"]
                role = next(r for r in card["roles"] if r["name"] == card["brief"]["role"])
                assert actual["cells"][1] == role["name"] and role["confidence"] in actual["detail"]
                assert card["brief"]["takeaway"] in actual["detail"] and not actual.get("actions")
                assert len(actual["additionalStats"]) == len(card["ratings"])
                for filed, rating in zip(actual["additionalStats"], card["ratings"]):
                    estimate = f"{rating['low']}–{rating['high']}" if rating.get("low") is not None else "Unscouted"
                    assert filed.startswith(rating["label"] + " · " + estimate)
            back = next(a for a in shortlist["actions"] if a["title"] == "Back to offer")
            restored = send("view", screen=back["option"])
            assert active(restored, "completeProposal")["confirm"] == terms
        else:
            partners = send("view", screen=next(a["option"] for a in page["actions"] if a["title"] == "Back to trade partners"))
            board = send("view", screen=next(a["option"] for a in partners["actions"] if a["title"] == "Back to draft board"))
            shortlist = {"rows": [r for r in pickable(board) if r["scouting"]["pinned"]]}
            desk = send("view", screen=next(a["option"] for a in board["actions"] if a["title"] == "Trade this pick"))
            other = next(r for r in desk["rows"] if r["key"] == route.split("/")[-1])
            build = active(other, "tradeCurrentPick")
            restored = send(build["code"], screen=route, key=other["key"], option=build["option"])
            assert "Receive · Choose assets" in restored["subtitle"] and not active(restored, "completeProposal")
        witness = {"quote": page["subtitle"], "open": link, "players": [r["cells"] for r in shortlist["rows"]],
                   "return": restored["subtitle"], "ready": bool(active(restored, "completeProposal"))}
        write(output / "back-to-offer.json", witness)
        print(witness, flush=True)


def follow(engine, saved_clock, output, choice, distance, bonus_round):
    state = json.loads((saved_clock / "decision.json").read_text(encoding="utf8"))
    career, path = fork(saved_clock / "decision.career", output)
    before = read_career(path, include_history=False)
    our = before["userClub"]
    initial = before["draft"]["cursor"] + 1
    evidence = {"decision": state, "choice": choice}
    key = state["target"]["id"]
    with session(engine, output, career) as send:
        board = send("view", screen="Scouting")
        if choice == "manual":
            route, page, received = propose(send, distance, bonus_round)
            evidence["quote"] = {"title": page["title"], "terms": page["subtitle"], "confirmation": active(page, "completeProposal")["confirm"], "received": received}
            board = send("completeProposal", screen=route)
        elif "incoming" in state:
            offer = send("view", screen="Draft pick offer")
            assert offer["subtitle"] == state["incoming"]["subtitle"]
            response = active(offer, "acceptDraftClockBid" if choice == "accept" else "declineDraftClockBid")
            board = send(response["code"], screen="Draft pick offer", option=response["option"])
        if choice == "hold":
            same = next(r for r in pickable(board) if r["key"] == key)
            assert same["scouting"]["name"] == state["target"]["name"]
            board = send("pick", screen="Scouting", key=key)
        evidence["after"] = {"title": board["title"], "turn": board["subtitle"], "actions": board["actions"]}
        lost = next((a for a in board["actions"] if a.get("option") == "Trade-back selections"), None)
        if lost:
            tracker = send("view", screen=lost["option"])
            evidence["lost"] = [r["cells"] for r in tracker["rows"]]
        if choice != "hold" and board.get("phase") == "Draft":
            evidence["still_available"] = any(r["key"] == key for r in pickable(board))
        shutil.copyfile(path, output / "after-trade.career")
    with session(engine, output, career) as send:
        page = send("view", screen="Scouting")
        used_positions = {state["target"]["position"]} if choice == "hold" else set()
        if page["phase"] == "Draft":
            assert page["subtitle"] == evidence["after"]["turn"]
        while page.get("phase") == "Draft":
            incoming = next((a for a in page["actions"] if a.get("option") == "Draft pick offer"), None)
            if incoming:
                offer = send("view", screen=incoming["option"])
                decline = active(offer, "declineDraftClockBid")
                page = send(decline["code"], screen=incoming["option"], option=decline["option"])
            pool = pickable(page)
            if not used_positions:
                pick = priority(pool, state["positions"])
            else:
                other_positions = [r for r in pool if r["scouting"]["position"] not in used_positions]
                priorities = [r for r in other_positions if r["scouting"]["pinned"] or
                              (r["scouting"].get("depthTitle") or "").endswith("No active player")]
                pick = (priorities or other_positions or pool)[0]
            used_positions.add(pick["scouting"]["position"])
            page = send("pick", screen="Scouting", key=pick["key"])
        tracker = send("view", screen="All draft picks")
        final = read_career(path, include_history=False)["draft"]
        assert len(final["selected"]) == len(final["order"]) == 224
        rows = {r["key"]: r["cells"] for r in tracker["rows"]}
        assert len(rows) == 224
        for slot, (selection, right) in enumerate(zip(final["selected"], final["order"]), 1):
            athlete = selection["athlete"]
            assert selection["draftSlot"] == slot and right["owner"] == selection["teamID"]
            expected = [athlete["position"] + " · " + athlete["name"], f"#{slot}", before["clubs"][right["owner"]]["name"]]
            assert rows[str(athlete["id"])][:3] == expected
        evidence["target_at_camp"] = next(r["cells"] for r in tracker["rows"] if r["key"] == key)
        evidence["our_class"] = [r["cells"] for r in tracker["rows"] if r["cells"][3] == "Our pick"][::-1]
        first_taken = final["selected"][initial - 1]
        assert (first_taken["teamID"] == our) == (choice == "hold")
        evidence["at_original_slot"] = next(r["cells"] for r in tracker["rows"] if r["key"] == str(first_taken["athlete"]["id"]))
        write(output / "outcome.json", evidence)
        print(choice, initial, evidence.get("quote", {}).get("terms", ""), evidence["target_at_camp"], evidence.get("lost", []), evidence["our_class"][:3], flush=True)


def rookie_year(engine, played, output):
    outcome = json.loads((played / "outcome.json").read_text(encoding="utf8"))
    saved = next(p for p in played.glob("*.career") if p.stem != "after-trade")
    career, path = fork(saved, output)
    camp = read_career(path, include_history=False)
    people = [p for p in camp["draft"]["selected"] if p["teamID"] == camp["userClub"] or
              p["athlete"]["id"] == int(outcome["decision"]["target"]["id"])]
    with session(engine, output, career) as send:
        send("finishPreseason")
        send("camp")
        send("next")
        opening = send("view", screen="Roster")
        send("seasonEnd")
    with session(engine, output, career) as send:
        final = read_career(path, include_history=False)
        names = {}
        for p in people:
            who = str(p["athlete"]["id"])
            row = next((r for r in opening["rows"] if r["key"] == who), None)
            stats = final["statistics"].get(who, {})
            names[p["athlete"]["name"]] = {"position": p["athlete"]["position"], "slot": p["draftSlot"],
                "picked_by": camp["clubs"][p["teamID"]]["name"], "opening_depth_at_our_club": row["cells"][1] if row else None,
                "rookie_season": stats}
        write(output / "rookies.json", names)
        print("rookie year", [(n, p["slot"], p["opening_depth_at_our_club"], p["rookie_season"].get("snaps", 0)) for n, p in names.items()], flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=lambda p: Path(p).resolve(strict=True))
    actions = parser.add_subparsers(dest="action", required=True)
    prep = actions.add_parser("prepare")
    prep.add_argument("output", type=Path)
    prep.add_argument("--seed", type=int, required=True)
    prep.add_argument("--job", type=int, default=0)
    prep.add_argument("--positions", nargs="+", required=True)
    start = actions.add_parser("clock")
    start.add_argument("prepared", type=Path)
    start.add_argument("output", type=Path)
    start.add_argument("--incoming", action="store_true")
    followup = actions.add_parser("follow")
    followup.add_argument("saved_clock", type=Path)
    followup.add_argument("output", type=Path)
    followup.add_argument("--choice", choices=("manual", "hold", "accept"), required=True)
    followup.add_argument("--distance", type=int, default=3)
    followup.add_argument("--bonus-round", type=int, default=5)
    review = actions.add_parser("revisit")
    review.add_argument("saved_clock", type=Path)
    review.add_argument("output", type=Path)
    review.add_argument("--distance", type=int, required=True)
    review.add_argument("--bonus-round", type=int, required=True)
    year = actions.add_parser("season")
    year.add_argument("played", type=Path)
    year.add_argument("output", type=Path)
    args = parser.parse_args()
    if args.action == "prepare":
        prepare(args.engine, args.output.resolve(), args.seed, args.job, args.positions)
    elif args.action == "clock":
        clock(args.engine, args.prepared.resolve(), args.output.resolve(), args.incoming)
    elif args.action == "follow":
        follow(args.engine, args.saved_clock.resolve(), args.output.resolve(), args.choice, args.distance, args.bonus_round)
    elif args.action == "revisit":
        revisit(args.engine, args.saved_clock.resolve(), args.output.resolve(), args.distance, args.bonus_round)
    else:
        rookie_year(args.engine, args.played.resolve(), args.output.resolve())
