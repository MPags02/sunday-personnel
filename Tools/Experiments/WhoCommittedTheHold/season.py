"""Inspect the named blocker on every holding flag from a normal signed Windows season."""
import argparse
from collections import Counter
import json
from pathlib import Path
import runpy
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Tools"))
from audit_simulation import read_career

engine = runpy.run_path(str(ROOT / "Windows/test-spring-bid-order.py"))["engine"]

def blocking_work(snap, players):
    assignments = []

    def add(duty, blocker, opponent, result=None):
        if blocker is None or opponent is None:
            return
        assert blocker in snap["offensiveUnit"] and opponent in snap["defensiveUnit"]
        b, d = players[blocker], players[opponent]
        assignments.append({"duty": duty, "blocker_id": blocker, "blocker": b["name"],
                            "position": b["position"], "defender_id": opponent,
                            "defender": d["name"], "result": result})

    passing = snap.get("pass", {})
    if passing:
        add("first rush", snap.get("blockerID"), snap.get("rusherID"),
            "pressured" if passing["pressured"] else "released")
        other = passing.get("otherRush", {})
        add("other line set", other.get("blockerID"), other.get("rusherID"))
        blitz = passing.get("blitz", {})
        add("blitz assignment", blitz.get("blockerID"), blitz.get("rusherID"))
        displaced = blitz.get("displaced", {})
        add("line set behind blitz", displaced.get("blockerID"), displaced.get("rusherID"))
        pickup = passing.get("pickup", {})
        if pickup.get("madeContact"):
            add("help made contact", pickup.get("playerID"), pickup.get("opponentID"))
        screen = passing.get("screenBlock", {})
        add("screen block", screen.get("blockerID"), screen.get("defenderID"),
            "sealed" if screen.get("sealed") else "defeated")
    running = snap.get("runRead", {})
    contact = running.get("firstContact", {})
    add("block lost at entry", contact.get("block", {}).get("blockerID"), contact.get("defenderID"))
    climb = running.get("climbingBlock", {})
    add("climbing block", climb.get("blockerID"), climb.get("linebackerID"),
        "sealed" if climb.get("blockerSealed") else "defeated")
    back = running.get("backsideBlock", {})
    add("backside zone block", back.get("guardID"), back.get("tackleID"),
        "sealed" if back.get("guardSealed") else "defeated")
    sweep = snap.get("receiverMotion", {})
    add("jet lead", sweep.get("blockerID"), sweep.get("forceID"),
        "sealed" if sweep.get("sealed") else "defeated")
    front = snap.get("shortYardage", {})
    add("short-yardage front", front.get("blockerID"), front.get("defenderID"))
    sneak = snap.get("sneak", {})
    add("sneak center", sneak.get("centerID"), sneak.get("defenderID"))
    add("sneak guard", sneak.get("guardID"), sneak.get("defenderID"))
    return {"kind": snap["kind"], "yards": snap["yards"], "assignments": assignments}


def audit(binary, output, seed):
    output.mkdir(parents=True)
    flags, fixtures, counts = [], set(), Counter()
    with engine(binary, output) as send:
        jobs = send("new", seed=seed)
        key = jobs["careerID"]
        send("job", key=jobs["rows"][0]["key"])
        save = output / (key + ".career")
        for week in range(1, 19):
            send("week")
            state = read_career(save, include_history=False)
            game = state.get("latestGame")
            if not game:
                continue
            fixture = game["playedFixture"]["scheduled"]
            if fixture["week"] != week or fixture["fixture"] in fixtures:
                continue
            fixtures.add(fixture["fixture"])
            players = {p["id"]: p for club in state["clubs"] for p in club["players"]}
            calls = [p for p in game["events"]
                     if p.get("offensiveHolding") is not None or "holding on" in p["detail"].lower()]
            if not calls:
                continue
            film = {r["key"]: r for r in send("view", screen="Film")["rows"]}
            for p in calls:
                team = p["offenseID"]
                names = [players[i] for i in p["offensiveUnit"] if i in players and any(
                    ending.format(players[i]["name"]) in p["detail"]
                    for ending in ("Holding on {} during the block.", "Offensive holding on {}, declined.")
                )]
                assert len(names) == 1 or (not names and p.get("offensiveHolding") == {}), p["detail"]
                person = names[0] if names else None
                accepted = p["kind"] == "offensivePenalty"
                row = film[str(p["id"])]
                visible = row["cells"] + (row.get("snapChart") or [])
                if person:
                    assert any(person["name"] in item for item in visible)
                else:
                    assert any("offensive holding" in item.lower() for item in visible)
                position = person["position"] if person else "unassigned"
                counts[position] += 1
                block = p.get("offensiveHolding", {}).get("block")
                flags.append({"week":week,"fixture":fixture["fixture"],"quarter":p["quarter"],
                              "seconds":p["seconds"],"play":p["id"],"down":p["down"],
                              "offense":team,"club":film[str(p["id"])]["cells"][1],
                              "id":person["id"] if person else None,
                              "name":person["name"] if person else None, "position":position,
                              "flag":p["detail"],"accepted":accepted})
                if block:
                    assert block["blockerID"] == person["id"] and block["defenderID"] in p["defensiveUnit"]
                    opponent = players[block["defenderID"]]
                    assert any(person["name"] in item and opponent["name"] in item for item in visible)
                    flags[-1]["holding_block"] = {"duty":block["duty"], "defender":opponent["name"]}
                if before := p.get("snapBeforeHolding"):
                    assert len(before) == 1 and "snapBeforeHolding" not in before[0]
                    flags[-1]["before"] = blocking_work(before[0], players)
        send("load",key=key)
        state = read_career(save, include_history=False)
        assert state["userClub"] is not None and len(fixtures)==17
    return {"seed":seed,"club":state["userClub"],"games":len(fixtures),"positions":counts,"flags":flags}


if __name__ == "__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary",type=Path)
    parser.add_argument("fresh",type=Path)
    parser.add_argument("seed",type=int)
    args=parser.parse_args()
    print(json.dumps(audit(args.binary.resolve(),args.fresh.resolve(),args.seed),indent=2))
