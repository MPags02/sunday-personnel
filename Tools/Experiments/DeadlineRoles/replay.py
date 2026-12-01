"""Exercise real midseason trade calls, chart decisions and deadlines via the Windows game."""
import argparse
import json
from pathlib import Path
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import session, read_career


def write(path, payload):
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf8")


def prepare(engine, destination, seed, job):
    destination.mkdir(parents=True, exist_ok=False)
    saves = destination / "career"
    saves.mkdir()
    trace = {}
    with session(engine, saves) as send:
        offers = send("new", seed=seed)
        selected = offers["rows"][job]
        club = int(selected["key"])
        save = saves / (offers["careerID"] + ".career")
        send("job", key=selected["key"])
        for week in range(1, 11):
            if week >= 5:
                office = send("view", screen="Office")
                desk = send("view", screen="Trade calls")
                roster = send("view", screen="Roster")
                game = read_career(save, include_history=False)
                assert game["week"] == week
                copy = destination / f"week-{week}.career"
                shutil.copyfile(save, copy)
                trace[week] = {"club": selected["cells"][0], "id": club, "office": {k: office[k] for k in ("subtitle", "actions", "rows")},
                    "desk": {"status": desk["subtitle"], "calls": [r for r in desk["rows"] if r["cells"][0] == "Incoming call"]},
                    "roster": [{k: r.get(k) for k in ("cells", "key", "reports", "detail")} for r in roster["rows"]]}
            if week < 10:
                send("week")
    write(destination / "weeks.json", trace)
    for w, entry in trace.items():
        calls = [(r['cells'][1:3],r['detail'].split('\n')[0]) for r in entry['desk']['calls']]
        headlines = [r['cells'][:2] for r in entry['office']['rows'] if 'deadline' in ' '.join(r['cells']).lower()]
        print(seed, entry['club'], w, entry['desk']['status'], calls, headlines, flush=True)


def fork(source, destination):
    destination.mkdir(parents=True, exist_ok=False)
    game = read_career(source, include_history=False)
    copy = destination / (game["id"] + ".career")
    shutil.copyfile(source, copy)
    return game, copy


def calendar(engine, source, destination):
    before, save = fork(source, destination)
    with session(engine, destination, before["id"]) as send:
        page = send("advanceCalendar", option="12")
        assert read_career(save, include_history=False)["week"] == 9
        print(page["subtitle"], [r["cells"] for r in page["rows"][:5]], flush=True)
        write(destination / "calendar.json", {"rows": page["rows"][:5], "actions": page["actions"]})


def verify(engine, source, destination, multiweek):
    before, save = fork(source, destination)

    def inspect(send):
        office = send("view", screen="Office")
        desk = send("view", screen="Trade calls")
        titles = [a["title"] for a in office["actions"]] + [r["cells"][1] for r in office["rows"] if r["cells"][0] == "Calendar stopped"]
        notices = [title for title in titles if "trade deadline" in title.lower()]
        return notices, desk

    with session(engine, destination, before["id"]) as send:
        assert before["week"] == 8 and not inspect(send)[0]
        if multiweek:
            send("advanceCalendar", option="12")
        else:
            send("week")
    with session(engine, destination, before["id"]) as send:
        current = read_career(save, include_history=False)
        assert current["week"] == 9
        notices, desk = inspect(send)
        offers = [r for r in desk["rows"] if r["cells"][0] == "Incoming call"]
        expected = "Trade deadline this week"
        if offers:
            expected += f" · {len(offers)} offer" + ("s" if len(offers) != 1 else "")
        assert notices == [expected] and expected == desk["subtitle"]
        assert any(r["cells"][0] == "Trade partner" for r in desk["rows"])
        print("calendar" if multiweek else "weekly", expected)
        for offer in offers:
            send("declineTrade", screen="Trade calls", key=offer["key"])
        assert inspect(send)[0] == ["Trade deadline this week"]
        send("week")
    with session(engine, destination, before["id"]) as send:
        notices, desk = inspect(send)
        assert not notices and desk["subtitle"] == "The trade window is closed."
        assert not any(r["cells"][0] in ("Incoming call", "Trade partner") for r in desk["rows"])


def call(page, code):
    return next((a for a in page.get("actions", []) if a["code"] == code), None)


def receiver_proposal(send, team):
    source = send("view", screen="Club/1")
    target = next(r for r in source["rows"] if r["cells"][0] == "Luis Young")
    own = send("view", screen="Roster")
    outgoing = next(r for r in own["rows"] if r["cells"][1] == "WR6")
    room = "Trade/1"
    open_trade = call(target, "tradeTarget")
    page = send(open_trade["code"], key=target["key"], option=open_trade["option"], screen=room)
    page = send("addTradeAsset", key=f"{team}/player/{outgoing['key']}", screen=room)
    if not call(page, "completeProposal"):
        rights = [r for r in page["rows"] if r["key"].startswith(f"{team}/pick/") and r["cells"][0].startswith("2027 R")]
        for right in reversed(rights):
            page = send("addTradeAsset", key=right["key"], screen=room)
            if call(page, "completeProposal"):
                break
            page = send("removeTradeAsset", key=right["key"], screen=room)
    return target["key"], outgoing["key"], room, page


def buy_receiver(send, team):
    proposal = receiver_proposal(send, team)
    assert call(proposal[3], "completeProposal"), proposal[3]["subtitle"]
    return proposal


def weekly_work(state, people):
    return {p: {t["name"]: line for t in state["clubs"] if (line := state.get("teamStatistics", {}).get(str(t["id"]), {}).get(str(p)))} for p in people}


def play(engine, source, destination, decision, seller):
    before, save = fork(source, destination)
    team = before["userClub"]
    with session(engine, destination, before["id"]) as send:
        if seller:
            desk = send("view", screen="Trade calls")
            offer = next(r for r in desk["rows"] if r["cells"][0] == "Incoming call")
            receipt = next(b for b in before["tradeInbox"] if str(b["id"]) == offer["key"])
            incoming, outgoing = str(receipt["offered"]["players"][0]), str(receipt["wanted"]["players"][0])
            quote = offer["detail"]
            if decision != "wait":
                desk = send("acceptTrade", screen="Trade calls", key=offer["key"])
        else:
            incoming, outgoing, room, page = buy_receiver(send, team)
            response = next(r for r in page["rows"] if r["key"] == "response")
            quote = response["detail"]
            if decision != "wait":
                desk = send("completeProposal", screen=room)
        witness = {"choice": decision, "quote": quote, "club": team, "incoming": incoming, "outgoing": outgoing,
                   "week": before["week"], "before": weekly_work(before, [incoming, outgoing])}
        if decision != "wait":
            arrival = next(r for r in desk["rows"] if r["key"] == incoming)
            witness["arrival"] = {k: arrival[k] for k in ("cells", "actions")}
            if decision == "place":
                act = call(arrival, "placeTradeArrival")
                assert act, arrival
                send(act["code"], screen="Trade calls", key=incoming, option=act["option"])
        trace = {}
        for wk in range(before["week"], 14):
            game = read_career(save, include_history=False)
            assert game["week"] == wk
            trace[wk] = weekly_work(game, [incoming, outgoing])
            if wk == 10:
                desk = send("view", screen="Trade calls")
                assert not any(r["cells"][0] == "Incoming call" for r in desk["rows"])
                witness["closed"] = desk["subtitle"]
            send("week")
        send("seasonEnd")
    with session(engine, destination, before["id"]) as send:
        final = read_career(save, include_history=False)
        trace["final"] = weekly_work(final, [incoming, outgoing])
        for p in (incoming, outgoing):
            log = send("view", screen=f"Player games/{p}/{before['year']}")
            witness.setdefault("game_logs", {})[p] = [{k: r[k] for k in ("cells", "detail")} for r in log["rows"]]
        witness["stats"] = trace
        write(destination / "outcome.json", witness)
        print(decision, quote, witness.get("arrival"), {p: {club: (sum(line.get('schemeSnaps', {}).values()), line.get('specialSnaps', 0), line['pressures'], line['receivingYards']) for club, line in clubs.items()} for p, clubs in trace["final"].items()}, flush=True)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf8")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=lambda p: Path(p).resolve(strict=True))
    sub = parser.add_subparsers(dest="action", required=True)
    setup = sub.add_parser("prepare")
    setup.add_argument("destination", type=Path)
    setup.add_argument("--seed", type=int, required=True)
    setup.add_argument("--job", type=int, default=0)
    gate = sub.add_parser("calendar")
    gate.add_argument("source", type=Path)
    gate.add_argument("destination", type=Path)
    check = sub.add_parser("verify")
    check.add_argument("source", type=Path)
    check.add_argument("destination", type=Path)
    check.add_argument("--calendar", action="store_true")
    follow = sub.add_parser("play")
    follow.add_argument("source", type=Path)
    follow.add_argument("destination", type=Path)
    follow.add_argument("--decision", choices=("wait", "accept", "place"), required=True)
    follow.add_argument("--seller", action="store_true")
    args = parser.parse_args()
    if args.action == "prepare":
        prepare(args.engine, args.destination.resolve(), args.seed, args.job)
    elif args.action == "calendar":
        calendar(args.engine, args.source.resolve(), args.destination.resolve())
    elif args.action == "verify":
        verify(args.engine, args.source.resolve(), args.destination.resolve(), args.calendar)
    elif args.action == "play":
        play(args.engine, args.source.resolve(), args.destination.resolve(), args.decision, args.seller)
