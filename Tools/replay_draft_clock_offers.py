"""Exercise, save and reopen both human paths and all rival trades through actual Windows engine commands."""
import argparse
import json
import shutil
from pathlib import Path
from time import perf_counter

from audit_simulation import read_career
from replay_scouting_choices import session


def action(page, code):
    return next(a for a in page["actions"] if a["code"] == code)


def play(engine, prep, output, take=False, require_offer=False):
    output.mkdir(parents=True, exist_ok=False)
    saves = output / "saves"
    saves.mkdir()
    initial = read_career(prep, include_history=False)
    cid = initial["id"]
    save = saves / (cid + ".career")
    shutil.copyfile(prep, save)
    holds = []
    times = []
    with session(engine, saves, cid) as send:
        t = perf_counter()
        board = send("draft")
        times.append(perf_counter() - t)
    while board.get("phase") == "Draft":
        with session(engine, saves, cid) as send:
            board = send("view", screen="Scouting")
            incoming = next((a for a in board["actions"] if a.get("option") == "Draft pick offer"), None)
            if incoming:
                offer = send("view", screen=incoming["option"])
                assert "Next turn #" in offer["subtitle"] and "Receive" in offer["subtitle"]
                snapshot = read_career(save, include_history=False)["draft"]
                slot = snapshot["cursor"] + 1
                old = snapshot["clockOffer"]
                record = {"slot": slot, "club": offer["title"], "terms": offer["subtitle"], "target": old["target"]}
                assert len(board["rows"]) > 0 and send("view", screen="Scouting")["subtitle"] == board["subtitle"]
                saved_offer = output / f"offer-{slot}.career"
                shutil.copyfile(save, saved_offer)
            else:
                offer = None
        with session(engine, saves, cid) as send:
            if offer:
                same = send("view", screen="Draft pick offer")
                assert same["title"] == offer["title"] and same["subtitle"] == offer["subtitle"]
                use = take and not holds
                term = action(same, "acceptDraftClockBid" if use else "declineDraftClockBid")
                t = perf_counter()
                board = send(term["code"], option=term["option"], screen="Draft pick offer")
                times.append(perf_counter() - t)
                updated = read_career(save, include_history=False)["draft"]
                record["accepted"] = use
                holds.append(record)
                if use:
                    selected = updated["selected"][slot-1]
                    assert selected["athlete"]["id"] == old["target"] and selected["teamID"] == old["buyer"]
                    receipt = send("view", screen="All draft picks")
                    row = next(r for r in receipt["rows"] if r["key"] == str(old["target"]))
                    assert selected["draftTradeNote"] in row["detail"] and " for #" in row["detail"]
                    record["took"] = selected["athlete"]["name"]
                    record["receipt"] = selected["draftTradeNote"]
                    continue
                assert updated["cursor"] == snapshot["cursor"] and updated["remainingVisits"] == snapshot["remainingVisits"]
                assert [(p["athlete"]["id"],p.get("teamID")) for p in snapshot["board"]] == [(p["athlete"]["id"],p.get("teamID")) for p in updated["board"]]
                assert not any(a.get("option") == "Draft pick offer" for a in board["actions"])
            remaining = [r for r in board["rows"] if r.get("scouting") and any(a["code"] == "pick" for a in r.get("actions", []))]
            pick = next((r for r in remaining if r["scouting"]["position"] in ("OT","EDGE","WR","CB")),remaining[0])
            t = perf_counter()
            board = send("pick", key=pick["key"], screen="Scouting")
            times.append(perf_counter() - t)
    with session(engine, saves, cid) as send:
        assert send("view", screen="Office")["phase"] == "Training camp"
        tracker = send("view", screen="All draft picks")
        games = read_career(save, include_history=False)
        drafted = games["draft"]
        assert len(drafted["selected"]) == 224
        for bid in drafted.get("clockTransactions",[]):
            s = drafted["selected"][bid["slot"]-1]
            assert s["athlete"]["id"] == bid["target"] and s["teamID"] == bid["buyer"]
            row = next(r for r in tracker["rows"] if r["key"] == str(bid["target"]))
            assert s["draftTradeNote"] in row["detail"]
    if require_offer and not holds:
        raise ValueError("This draft produced no incoming call to exercise.")
    (output/"summary.json").write_text(json.dumps({"offers": holds, "seconds": times, "trades": drafted.get("clockTransactions",[])}, indent=2), encoding="utf8")
    print(output.name, "offers", holds, "trades", len(drafted.get("clockTransactions",[])), "worst Windows command", round(max(times),3), flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("engine", type=Path)
    parser.add_argument("predraft", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--accept", action="store_true")
    parser.add_argument("--require-offer", action="store_true")
    args = parser.parse_args()
    play(args.engine.resolve(), args.predraft, args.output, args.accept, args.require_offer)
