"""Play a rebuilding club's spring both ways through the Windows game.

python Tools/replay_rebuilding_trades.py ENGINE.exe EMPTY_OUTPUT --seed 96317
Use --seed 96323 for the cornerback decision. --only-quotes stops at the draft.
--spring-save accepts an existing retention checkpoint, copied into the output.
"""
import argparse
from pathlib import Path
import shutil

from replay_tight_end_careers import choose, pickable, read_career, save_json, session


CASES = {
    96317: ("Emmanuel Archer", "OT", 2, "Damon Logan", "Nathan James"),
    96323: ("Eli Rivera", "CB", 3, None, "Donovan Francis"),
}


def make_spring(engine, folder, seed):
    folder.mkdir()
    with session(engine, folder) as send:
        jobs = send("new", seed=seed)
        save = folder / (jobs["careerID"] + ".career")
        send("job", key=jobs["rows"][0]["key"])
        send("seasonEnd")
        retention = send("retention")
        if not retention.get("phase"):
            send("job", key=retention["rows"][0]["key"])
    return save


def player_target(game, name):
    return next((club["id"], player["id"]) for club in game["clubs"] for player in club["players"]
                if player["name"] == name)


def tag_quarterback(send, name):
    if name:
        row = next(r for r in send("view", screen="Roster")["rows"] if r["cells"][0] == name)
        send("tag", screen="Roster", key=row["key"])


def run_market(send, bids=()):
    send("freeAgency")
    for name, annual, guarantees in bids:
        market = send("view", screen="Free agents")
        player = next(row for row in market["rows"] if row["cells"][0] == name)
        send("offer", screen="Free agents", key=player["key"], annual=annual,
             years=2, guaranteed=guarantees, option="Even")
    for _ in range(6):
        send("resolve")


def offer(send, game, name, round_number, pick_id=None):
    seller, player = player_target(game, name)
    page = send("tradeTarget", key=str(player), option=str(seller))
    prefix = f'{game["userClub"]}/pick/'
    if pick_id is None:
        pick = next(r for r in page["rows"] if r["key"].startswith(prefix)
                    and r["cells"][0].startswith(f'{game["year"] + 1} R{round_number} '))
    else:
        pick = next(r for r in page["rows"] if r["key"] == prefix + str(pick_id))
    page = send("addTradeAsset", screen=page["screen"], key=pick["key"])
    return {
        "seller": seller, "player": player, "pickID": int(pick["key"].split("/")[-1]),
        "pick": pick["cells"][0], "pickTerms": pick["detail"], "clubReply": page["rows"][0]["detail"],
        "accepted": any(a["code"] == "completeProposal" for a in page["actions"]),
        "screen": page["screen"],
    }


def clock_quotes(engine, folder, spring, seed):
    folder.mkdir()
    game = read_career(spring, include_history=False)
    name = CASES[seed][4]
    save = folder / (game["id"] + ".career")
    shutil.copyfile(spring, save)
    with session(engine, folder, game["id"]) as send:
        tag_quarterback(send, CASES[seed][3])
        run_market(send)
        shutil.copyfile(save, folder / "before-clock.career")
        send("draft")
        shutil.copyfile(save, folder / "on-clock.career")
    quotes = {}
    clubs = {}
    right = None
    for phase in ("before-clock", "on-clock"):
        shutil.copyfile(folder / (phase + ".career"), save)
        game = read_career(save, include_history=False)
        with session(engine, folder, game["id"]) as send:
            quote = offer(send, game, name, 2, right)
            right = quote["pickID"]
            quotes[phase] = quote
            clubs[phase] = [game["clubs"][i] for i in (game["userClub"], quote["seller"])]
    quotes["sameBuyer"], quotes["sameSeller"] = [
        a == b for a, b in zip(clubs["before-clock"], clubs["on-clock"])
    ]
    save_json(folder / "quotes.json", quotes)
    print(name, [(p, quotes[p]["pick"], quotes[p]["accepted"]) for p in ("before-clock", "on-clock")])


def play_choice(engine, folder, spring, seed, trade, bids=(), protections=()):
    folder.mkdir()
    game = read_career(spring, include_history=False)
    save = folder / (game["id"] + ".career")
    shutil.copyfile(spring, save)
    name, position, round_number, quarterback, _ = CASES[seed]
    tracked = None
    with session(engine, folder, game["id"]) as send:
        tag_quarterback(send, quarterback)
        quote = offer(send, game, name, round_number)
        save_json(folder / "offer.json", quote)
        if trade:
            if not quote["accepted"]:
                raise ValueError(f"The rebuilding trade is no longer accepted: {quote}")
            send("completeProposal", screen=quote["screen"])
            tracked = quote["player"]
        run_market(send, bids)
        board = send("draft")
        while board.get("phase") == "Draft":
            draft = read_career(save, include_history=False)["draft"]
            right = draft["order"][draft["cursor"]]
            right_id = right["year"] * 1000 + right["round"] * 40 + right["original"]
            pool = pickable(board)
            if not trade and right_id == quote["pickID"]:
                row = choose(pool, (position,))
                tracked = int(row["key"])
                save_json(folder / "draft-choice.json", {"clock": board["subtitle"], "choice": row["cells"],
                          "alternatives": [r["cells"] for r in pool if r["scouting"]["position"] == position][:4]})
            else:
                row = choose(pool, ("EDGE", "WR", "OG", "S"))
            board = send("pick", key=row["key"], screen="Scouting")
        draft = read_career(save, include_history=False)["draft"]
        index = next(i for i, r in enumerate(draft["order"]) if
                     r["year"] * 1000 + r["round"] * 40 + r["original"] == quote["pickID"])
        tracker = send("view", screen="All draft picks")
        selection = next(r for r in tracker["rows"] if f"#{index + 1}" in r["cells"])
        save_json(folder / "pick-used.json", {"slot": index + 1, "selection": selection["cells"]})
        cutdown = send("finishPreseason")
        def player_row(page):
            return next(r for r in page["rows"] if r["key"] == str(tracked))
        if player_row(cutdown)["cells"][2] == "Release":
            send("protect", screen="Cutdown", key=str(tracked))
        for name in [b[0] for b in bids] + list(protections):
            candidate = next((r for r in cutdown["rows"] if r["cells"][0] == name), None)
            if candidate is not None and candidate["cells"][2] == "Release":
                cutdown = send("protect", screen="Cutdown", key=candidate["key"])
        send("camp")
        send("next")
        row = player_row(send("view", screen="Roster"))
        original_depth = row["cells"][1]
        while row["cells"][1] != position + "1":
            row = player_row(send("raise", screen="Roster", key=str(tracked)))
        save_json(folder / "depth.json", {"opening": original_depth, "starter": row["cells"]})
        for signing, _, _ in bids:
            roster = send("view", screen="Roster")
            signed = next((r for r in roster["rows"] if r["cells"][0] == signing), None)
            if signed is None:
                print(signing, "did not sign")
                continue
            start = signed["cells"][1].rstrip("0123456789") + "1"
            while signed["cells"][1] != start:
                roster = send("raise", screen="Roster", key=signed["key"])
                signed = next(r for r in roster["rows"] if r["cells"][0] == signing)
            print(signing, signed["cells"])
        shutil.copyfile(save, folder / "opening-day.career")
        for _ in range(4):
            send("week")
        send("seasonEnd")
        shutil.copyfile(save, folder / "season-end.career")
    with session(engine, folder, game["id"]) as send:
        row = player_row(send("view", screen="Roster"))
        lines = row["reports"]["seasonStats"]
        save_json(folder / "reopened-player.json", {"player": tracked, "contract": row["cells"], "season": lines})
        print(folder.name, selection["cells"], row["cells"], lines[:2])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--seed", type=int, choices=CASES, default=96317)
    parser.add_argument("--only-quotes", action="store_true")
    parser.add_argument("--spring-save", type=Path)
    parser.add_argument("--bid", action="append", default=[], metavar="PLAYER=ANNUAL:GUARANTEE",
                        help="Offer two even years, amounts in thousands, and promote the signing if he accepts.")
    parser.add_argument("--protect", action="append", default=[], metavar="PLAYER", help="Keep this player at cutdown.")
    args = parser.parse_args()
    engine = args.engine.resolve(strict=True)
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        parser.error("Choose an empty output folder to preserve earlier saves.")
    source = args.spring_save.resolve(strict=True) if args.spring_save else make_spring(engine, out / "opening", args.seed)
    clock_quotes(engine, out / "market", source, args.seed)
    if not args.only_quotes:
        bids = []
        for value in args.bid:
            name, amounts = value.rsplit("=", 1)
            annual, guaranteed = map(int, amounts.split(":"))
            bids.append((name, annual, guaranteed))
        for name, trade in (("trade", True), ("keep", False)):
            play_choice(engine, out / name, source, args.seed, trade, bids, args.protect)
