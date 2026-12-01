"""Create the 2026 season on 1edd3d2, play 2027–29 on e816fba, then compare Park's actual 2030 offers."""
import argparse
import json
from pathlib import Path
import shutil
from tempfile import TemporaryDirectory

from replay_veteran_offers import ENGINE, READ, create_spring, player_film, play_through_season_end


PLAYER = "2909"


def prepare_next_market(exe, source, workspace):
    save = create_spring(source, workspace / "career")
    with ENGINE(exe, save.parent) as send:
        send("load", key=save.stem)
        for year, recorded_yards in ((2027, 906), (2028, 953), (2029, 1065)):
            for _ in range(6):
                send("resolve")
            play_through_season_end(send)
            current = READ(save)
            seasons = [v for v in current["playerHistory"].get(PLAYER, []) if v["year"] == year]
            print(json.dumps({"season": year, "Park": [player_film(v["line"]) for v in seasons]}), flush=True)
            if sum(v["line"]["receivingYards"] for v in seasons) != recorded_yards:
                raise ValueError("This roster and season differ from the recorded fixture. Supply the original --source-engine or --opening-2030.")
            review = send("retention")
            if READ(save, include_history=False).get("userClub") is None:
                send("job", key=review["rows"][0]["key"])
            send("freeAgency")
    return save


def market_choice(exe, opening, folder, annual):
    folder.mkdir()
    save = folder / opening.name
    shutil.copyfile(opening, save)
    with ENGINE(exe, folder) as send:
        send("load", key=save.stem)
        baseline = READ(save)
        market = baseline["market"]
        if baseline["year"] != 2029 or market["round"] != 1 or not any(
                p["id"] == int(PLAYER) and p["name"] == "José Park" for p in market["freeAgents"]):
            raise ValueError("This replay requires the untouched early 2030 market with José Park available.")
        if annual:
            terms = dict(key=PLAYER, option="Even", annual=annual, years=1, guaranteed=annual)
            check = send("previewTerms", **terms)["offerCheck"]
            if not check["canSubmit"]:
                raise ValueError(check)
            send("offer", screen="Free agents", **terms)
        send("resolve")
        screen = send("view", screen="Bidding results")
        result = next((r for r in screen["rows"] if r["key"] == PLAYER), {})
        placement = next((a for a in result.get("actions", []) if a["code"] == "placeSigning"), None)
        if placement and annual:
            send("placeSigning", screen="Bidding results", key=PLAYER, option=placement["option"])
        for _ in range(5):
            send("resolve")
        play_through_season_end(send)
        send("load", key=save.stem)
        end = READ(save)
        receipt = end["market"].get("signings", {}).get(PLAYER)
        if receipt == market.get("signings", {}).get(PLAYER) or (receipt and receipt["year"] != 2029):
            receipt = None
        roster = next((c["name"] for c in end["clubs"] if any(p["id"] == int(PLAYER) for p in c["players"])), None)
        available = next((p for p in end["market"]["freeAgents"] if p["id"] == int(PLAYER)), None)
        seasons = [s for s in end["playerHistory"].get(PLAYER, []) if s["year"] == 2030]
        return {"annualSubmitted": annual, "roundOne": result.get("detail"), "signing": receipt, "club": roster,
                "unsignedWeeksOut": available["weeksOut"] if available else None,
                "regularSeason": [player_film(v["line"]) for v in seasons]}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine", type=Path, required=True, help="Candidate e816fba Windows PersonnelEngine.exe.")
    parser.add_argument("--source-engine", type=Path, help="Release 1edd3d2 Windows PersonnelEngine.exe for the original 2026 season.")
    parser.add_argument("--opening-2030", type=Path, help="Optional copy of the same untouched 2030 opening save.")
    parser.add_argument("--save-opening", type=Path, help="New directory for a copy of the untouched 2030 career.")
    parser.add_argument("--offer", choices=(0, 4_000, 11_800), type=int, action="append",
                        help="Annual salary in thousands, all guaranteed. Use 0 to leave recruitment to rivals.")
    args = parser.parse_args()
    exe = args.engine.resolve(strict=True)
    with TemporaryDirectory() as directory:
        workspace = Path(directory)
        source = args.source_engine.resolve(strict=True) if args.source_engine else exe
        initial = args.opening_2030.resolve(strict=True) if args.opening_2030 else prepare_next_market(exe, source, workspace)
        if args.save_opening:
            args.save_opening.mkdir(parents=True)
            shutil.copyfile(initial, args.save_opening / initial.name)
        for index, annual in enumerate(args.offer or (0, 4_000, 11_800)):
            result = market_choice(exe, initial, workspace / f"choice-{index}", annual)
            print(json.dumps(result, ensure_ascii=False, sort_keys=True), flush=True)


if __name__ == "__main__":
    main()
