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
            calls = [p for p in game["events"] if "holding on" in p["detail"].lower()]
            if not calls:
                continue
            film = {r["key"]: r for r in send("view", screen="Film")["rows"]}
            for p in calls:
                team = p["offenseID"]
                names = [players[i] for i in p["offensiveUnit"] if i in players and any(
                    ending.format(players[i]["name"]) in p["detail"]
                    for ending in ("Holding on {} during the block.", "Offensive holding on {}, declined.")
                )]
                assert len(names) == 1, p["detail"]
                person = names[0]
                accepted = p["kind"] == "offensivePenalty"
                row = film[str(p["id"])]
                assert any(person["name"] in item for item in row["cells"] + (row.get("snapChart") or []))
                counts[person["position"]] += 1
                flags.append({"week":week,"fixture":fixture["fixture"],"quarter":p["quarter"],
                              "seconds":p["seconds"],"play":p["id"],"down":p["down"],
                              "offense":team,"club":film[str(p["id"])]["cells"][1],
                              "id":person["id"],"name":person["name"],"position":person["position"],
                              "flag":p["detail"],"accepted":accepted})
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
