"""Replay a frozen retention decision in a private save on an ordinary Windows engine."""
import argparse
import hashlib
import json
import lzma
from pathlib import Path
import runpy
import shutil
import tempfile

HERE = Path(__file__).resolve().parent
windows = runpy.run_path(str(HERE.parents[2] / "Windows/test-offer-comparison.py"))
engine, read = windows["engine"], windows["read_career"]


def fixture(name, target):
    manifest = json.loads((HERE / "fixtures/manifest.json").read_text(encoding="utf8"))
    info = manifest[name]
    data = lzma.decompress((HERE / "fixtures" / (name + ".career.xz")).read_bytes())
    assert hashlib.sha256(data).hexdigest() == info["sha256"]
    active = target / info["filename"]
    active.write_bytes(data)
    return active


def terms(market, player):
    contract = market["contracts"].get(str(player))
    if not contract or not contract["salaries"]:
        return None
    return dict(annual=contract["originalAnnual"], years=len(contract["salaries"]),
                guaranteed=contract["guaranteed"])


def rights_after(before, after):
    market, prior = after["market"], before["market"]
    rows = []
    for club in after["clubs"]:
        for player in club["players"]:
            pid = player["id"]
            deal = terms(market, pid)
            if deal and prior["rights"].get(str(pid)) == club["id"]:
                designation = market.get("taggedPlayers", {}).get(str(club["id"]))
                rows.append(dict(id=pid, club=club["id"], name=player["name"], position=player["position"],
                                 tag=designation == pid, **deal))
    return rows


def play_spring(send):
    for _ in range(6):
        send("resolve")
    page = send("draft")
    while page["phase"] == "Draft":
        page = send("pick", screen="Scouting", key=page["rows"][0]["key"])
    send("finishPreseason")
    send("camp")
    send("next")
    send("seasonEnd")


def season_receipt(state):
    games = [g for g in state["schedule"] if g["week"] <= 18 and 29 in (g["home"], g["away"])]
    margins = [(g["homeScore"] - g["awayScore"]) * (1 if g["home"] == 29 else -1) for g in games]
    people = []
    for pid in (2953, 1353, 1324):
        contract = state["market"]["contracts"].get(str(pid), {})
        line = state["statistics"].get(str(pid), {})
        club = next((c["id"] for c in state["clubs"] if any(p["id"] == pid for p in c["players"])), None)
        people.append(dict(id=pid, club=club, earned=contract.get("activeSalary", {}).get("bookedSalary"),
                           snaps=line.get("snaps", 0), punting=line.get("punting")))
    return dict(pacific=dict(wins=sum(v > 0 for v in margins), losses=sum(v < 0 for v in margins),
                             ties=sum(v == 0 for v in margins)), players=people)


def rival(executable, active, follow):
    state = read(active, include_history=False)
    with engine(executable, active.parent) as send:
        page = send("load", key=active.stem)
        if not isinstance(state.get("userClub"), int):
            send("job", key=page["rows"][0]["key"])
        send("freeAgency")
        send("load", key=active.stem)
        settled = read(active, include_history=False)
        output = dict(userClub=settled["userClub"], tags=settled["market"].get("taggedPlayers", {}),
                      players=rights_after(state, settled))
        if follow:
            play_spring(send)
            send("load", key=active.stem)
            end = read(active, include_history=False)
            output["season"] = season_receipt(end)
    return output


def human(executable, folder):
    output = {}
    for action, annual, guarantee in [("tag", 0, 0), ("extend", 18480, 18480),
                                     ("extend", 15000, 7500), ("extend", 750, 0)]:
        child = folder / (action + str(annual))
        child.mkdir()
        active = fixture("silver-basin-2028", child)
        with engine(executable, child) as send:
            send("load", key=active.stem)
            fields = dict(annual=annual, years=1, guaranteed=guarantee, option="Even") if action == "extend" else {}
            send(action, key="1308", screen="Roster", **fields)
            send("load", key=active.stem)
        state = read(active, include_history=False)
        market = state["market"]
        key = action + (" " + str(annual) if action == "extend" else "")
        output[key] = dict(agreement=terms(market, 1308), designated=market.get("taggedPlayers", {}).get(str(state["userClub"])),
                           counter=market.get("counters", {}).get("1308", {}).get("terms"))
    return output


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    source = parser.add_mutually_exclusive_group()
    source.add_argument("--retention", type=Path, help="Optional original .career from another spring")
    source.add_argument("--human", action="store_true", help="Replay the four Silver Basin GM choices")
    parser.add_argument("--follow", action="store_true", help="Finish Pacific Point's following season")
    args = parser.parse_args()
    if args.follow and (args.human or args.retention):
        parser.error("--follow is for the built-in Pacific Point spring")
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        if args.human:
            print(json.dumps(human(args.engine, folder), indent=2))
        else:
            active = Path(shutil.copyfile(args.retention, folder / args.retention.name)) if args.retention else fixture("pacific-2029", folder)
            print(json.dumps(rival(args.engine, active, args.follow), indent=2))
