"""Submit and reopen a real offer starting from an unmodified franchise save."""
from pathlib import Path
import argparse
import json
import tempfile
from play_markets import copy_career, runtime


def play(executable, original, subject, annual, years, guarantee):
    with tempfile.TemporaryDirectory() as temporary:
        directory = Path(temporary)
        save = copy_career(original, directory)
        with runtime["engine"](executable, directory) as send:
            office = send("load", key=save.stem)
            state = runtime["read_career"](save, include_history=False)
            if state["market"]["phase"].lower() == "retention":
                if state.get("userClub") is None:
                    send("job", key=office["rows"][0]["key"])
                send("freeAgency")
            before = runtime["read_career"](save, include_history=False)
            skill = next(row for row in send("view", screen="Free agents")["rows"] if row["key"] == str(subject))
            terms = dict(key=str(subject), option="Even", annual=annual, years=years, guaranteed=guarantee)
            check = send("previewTerms", **terms)["offerCheck"]
            assert check["canSubmit"], check
            send("offer", screen="Free agents", **terms)
            send("resolve")
            def receipt():
                table = send("view", screen="Bidding results")
                return next(row for row in table["rows"] if row["key"] == str(subject))
            decision = receipt()
            send("load", key=save.stem)
            assert receipt()["detail"] == decision["detail"]
            after = runtime["read_career"](save, include_history=False)
        market = after["market"]
        club = next((t for t in after["clubs"] if any(p["id"] == subject for p in t["players"])), None)
        previous = before["market"].get("signings", {}).get(str(subject))
        entry = market.get("signings", {}).get(str(subject))
        if club:
            assert entry != previous and entry["club"] == club["id"]
            assert entry["year"] == before["year"] and entry["week"] == before["week"]
            assert entry["terms"] == market["contracts"][str(subject)]
        return dict(player=skill["cells"][0], list=skill["cells"], input=terms, check=check, decision=decision["detail"],
                    team=club["name"] if club else None, signing=entry if club else None)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ["engine", "save"]:
        parser.add_argument(key, type=Path)
    for key in ["player", "annual", "years", "guarantee"]:
        parser.add_argument(key, type=int)
    args = parser.parse_args()
    result = play(args.engine, args.save, args.player, args.annual, args.years, args.guarantee)
    print(json.dumps(result, ensure_ascii=False))
