"""Record every regular-season drive through the ordinary Windows weekly actions.

Run replay_rebuilding_trades.py first. Supply one of its opening-day.career files.
Use --promote "Cecil Mercer=OG2" to replay a deliberate GM depth decision.
"""
import argparse
from collections import Counter
from pathlib import Path
import shutil

from replay_tight_end_careers import read_career, save_json, session


SCRIMMAGE = {"run", "completion", "incompletion", "interception", "sack", "scramble", "fumble", "kneel"}


def possessions(book):
    groups = []
    new_series = True
    for play in book["events"]:
        if play["kind"] == "kickoff":
            new_series = True
            continue
        if new_series or play["offenseID"] != groups[-1][0]["offenseID"]:
            groups.append([])
            new_series = False
        groups[-1].append(play)
    rows = []
    for group in groups:
        snaps = [p for p in group if p["kind"] in SCRIMMAGE]
        if not snaps:
            continue
        thirds = [p for p in snaps if p["down"] == 3]
        early = [p for p in snaps if p["down"] <= 2]
        rows.append({
            "club": group[0]["offenseID"], "openingSpot": snaps[0]["spot"], "snaps": len(snaps),
            "longestGain": max(p["yards"] for p in snaps),
            "gains20": sum(p["yards"] >= 20 for p in snaps),
            "gains40": sum(p["yards"] >= 40 for p in snaps),
            "entered20": any(p["spot"] >= 80 for p in snaps),
            "offensiveTD": any(p["points"] >= 6 and p.get("turnoverLostBy") is None for p in snaps),
            "earlySnaps": len(early), "earlyYards": sum(p["yards"] for p in early),
            "thirds": len(thirds), "thirdDistance": sum(p["toGo"] for p in thirds),
            "thirdFirsts": sum(p["yards"] >= p["toGo"] and p.get("turnoverLostBy") is None for p in thirds),
            "puntAfterScrimmage": any(p["kind"] == "punt" for p in group),
            "firstQuarter": snaps[0]["quarter"], "clock": snaps[0]["seconds"],
        })
    return rows


def run(engine, opening, folder, promotions):
    game = read_career(opening, include_history=False)
    assert game["week"] == 1
    club = game["userClub"]
    save = folder / (game["id"] + ".career")
    shutil.copyfile(opening, save)
    games = {}
    with session(engine, folder, game["id"]) as send:
        for change in promotions:
            name, target = change.rsplit("=", 1)
            row = next(r for r in send("view", screen="Roster")["rows"] if r["cells"][0] == name)
            if row["cells"][1].rstrip("0123456789") != target.rstrip("0123456789"):
                raise ValueError("Choose a higher rank at the player's own position.")
            while row["cells"][1] != target:
                if int(row["cells"][1].lstrip("ABCDEFGHIJKLMNOPQRSTUVWXYZ")) <= int(target.lstrip("ABCDEFGHIJKLMNOPQRSTUVWXYZ")):
                    raise ValueError("The destination must be above the player's initial rank.")
                roster = send("raise", screen="Roster", key=row["key"])
                row = next(r for r in roster["rows"] if r["cells"][0] == name)
        for _ in range(18):
            send("week")
            game = read_career(save, include_history=False)
            book = game.get("latestGame")
            if not book:
                continue
            fixture = book["playedFixture"].get("scheduled", {})
            if fixture.get("year") != game["year"] or fixture.get("week", 23) > 18:
                continue
            punts = Counter(p["offenseID"] for p in book["events"] if p["kind"] == "punt")
            games[fixture["fixture"]] = {"week": fixture["week"], "home": book["homeID"], "away": book["awayID"],
                                          "homeScore": book["homePoints"], "awayScore": book["awayPoints"],
                                          "punts": punts, "drives": possessions(book)}
    assert len(games) == 17
    totals = Counter()
    for book in games.values():
        totals["points"] += book["homeScore"] if club == book["home"] else book["awayScore"]
        totals["punts"] += book["punts"][club]
        for drive in book["drives"]:
            if drive["club"] != club:
                continue
            totals["possessions"] += 1
            for key in ["openingSpot", "entered20", "offensiveTD", "earlySnaps", "earlyYards",
                        "thirds", "thirdDistance", "thirdFirsts", "gains20", "gains40", "snaps"]:
                totals[key] += drive[key]
            totals["startsInPlusTerritory"] += drive["openingSpot"] > 50
            totals["touchdownsWithRedZoneSnap"] += drive["entered20"] and drive["offensiveTD"]
    save_json(folder / "drives.json", {"club": club, "promotions": promotions, "totals": totals, "games": games})
    print(dict(totals))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("opening", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--promote", action="append", default=[])
    args = parser.parse_args()
    folder = args.output.resolve()
    folder.mkdir(parents=True, exist_ok=True)
    if any(folder.iterdir()):
        parser.error("Choose an empty output folder.")
    run(args.engine.resolve(strict=True), args.opening.resolve(strict=True), folder, args.promote)
