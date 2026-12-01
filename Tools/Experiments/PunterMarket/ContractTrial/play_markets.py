"""Replay complete offseasons and regular seasons in an isolated Windows save."""
import argparse
import json
import lzma
import runpy
import shutil
import tempfile
from pathlib import Path

root = Path(__file__).resolve().parents[4]
runtime = runpy.run_path(str(root / "Windows/test-offer-comparison.py"))
read_career = runtime["read_career"]


def copy_career(source, directory):
    original = directory / "original.career"
    if source.suffix == ".xz":
        with lzma.open(source) as compressed, original.open("wb") as target:
            shutil.copyfileobj(compressed, target)
    else:
        shutil.copyfile(source, original)
    key = read_career(original, include_history=False)["id"]
    return original.rename(directory / (key + ".career"))


def payroll(state):
    market = state["market"]
    groups = {"P": [], "K": []}
    for club in state["clubs"]:
        for player in club["players"]:
            position = player["position"]
            key = str(player["id"])
            contract = market["contracts"].get(key)
            if position not in groups or contract is None:
                continue
            line = state["statistics"].get(key, {})
            punts = line.get("punting", {})
            groups[position].append(dict(id=player["id"], club=club["id"], name=player["name"],
                age=player["age"], annual=contract["originalAnnual"],
                earned=contract.get("activeSalary", {}).get("bookedSalary"),
                punts=punts.get("punts", 0), net=punts.get("net", 0), expected=punts.get("expectedNet", 0),
                fg=line.get("fieldGoalAttempts", 0),
                tagged=market.get("taggedPlayers", {}).get(str(club["id"])) == player["id"]))
    return groups


def seasons(executable, source, count):
    with tempfile.TemporaryDirectory() as temporary:
        directory = Path(temporary)
        save = copy_career(source, directory)
        with runtime["engine"](executable, directory) as send:
            page = send("load", key=save.stem)
            for _ in range(count):
                core = read_career(save, include_history=False)
                if core["market"]["phase"].lower() != "retention":
                    page = send("retention")
                    core = read_career(save, include_history=False)
                if core.get("userClub") is None:
                    send("job", key=page["rows"][0]["key"])
                send("freeAgency")
                for _ in range(6):
                    send("resolve")
                page = send("draft")
                while page["phase"] == "Draft":
                    page = send("pick", screen="Scouting", key=page["rows"][0]["key"])
                send("finishPreseason")
                send("camp")
                send("next")
                send("seasonEnd")
                send("load", key=save.stem)
                final = read_career(save, include_history=False)
                assert final["year"] == core["year"] + 1 and final["market"]["cap"] == 255000
                yield {"year": final["year"], "roster": payroll(final)}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("executable", type=Path)
    parser.add_argument("save", type=Path)
    parser.add_argument("years", type=int)
    args = parser.parse_args()
    for season in seasons(args.executable, args.save, args.years):
        print(json.dumps(season, ensure_ascii=False), flush=True)
