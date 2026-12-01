"""Summarize paired fixtures and recompute uncertainty at the league level."""
from collections import Counter
import json
from pathlib import Path
import random
from statistics import mean
import sys


def drive_rates(drives):
    return {
        "drives": len(drives),
        "firstSnap": mean(d["start"] for d in drives),
        "touchdown": mean(d["td"] for d in drives),
        "fieldGoal": mean(d["fg"] for d in drives),
        "punt": mean(d["punt"] for d in drives),
        "threePlaysOrFewerAndPunt": mean(d["punt"] and d["scrimmageSnaps"] <= 3 for d in drives),
        "snappedInsideOpponent20": mean(d["reached20"] for d in drives),
    }


def interval(seasons):
    rng = random.Random(834521)
    years = [mean(values) for values in seasons]
    size = len(years)
    draws = sorted(sum(rng.choices(years, k=size)) / size for _ in range(40000))
    return {"difference": mean(years), "lower": draws[999], "upper": draws[38999]}


def compare(seasons, spot):
    game_gains, kickoff_gains = [], []
    returned_controls = 0
    for _, rows in sorted(seasons.items()):
        alternate = {r["fixture"]: r for r in rows if r["spot"] == spot}
        points, opening_points = [], []
        for original in (r for r in rows if r["spot"] == 25):
            new = alternate[original["fixture"]]
            difference = new["homePts"] + new["awayPts"] - original["homePts"] - original["awayPts"]
            points.append(difference / 2)
            before = original.get("openingDrive")
            after = new.get("openingDrive")
            assert (before and before["kind"]) == (after and after["kind"])
            if not before:
                continue
            if before["kind"] == "returned":
                assert before == after
                returned_controls += 1
            else:
                assert after["start"] - before["start"] == spot - 25
                opening_points.append(6 * (after["td"] - before["td"]) + 3 * (after["fg"] - before["fg"]))
        game_gains.append(points)
        kickoff_gains.append(opening_points)
    return {
        "pointsPerTeamGame": interval(game_gains),
        "pointsOnOpeningTouchbackDrive": interval(kickoff_gains),
        "identicalOpeningReturns": returned_controls,
    }


def summarize(folder):
    seasons = {
        f.stem.split("-")[-1]: json.loads(f.read_text(encoding="utf-8"))
        for f in sorted(folder.glob("matched-season-*.json"))
    }
    if not seasons:
        raise ValueError("Expected matched-season-<seed>.json in the output directory")
    for seed, rows in seasons.items():
        assert Counter(r["spot"] for r in rows) == {25: 272, 30: 272, 35: 272}
        saved_file = folder / f"ordinary-Windows-{seed}-official-scores.json"
        if saved_file.exists():
            saved = json.loads(saved_file.read_text(encoding="utf-8"))
            baseline = {r["fixture"]: r for r in rows if r["spot"] == 25}
            assert len(saved) == 272
            assert all(
                all(baseline[r["fixture"]][key] == r[key] for key in ("week","home","away","homePts","awayPts"))
                for r in saved
            )
    result = {"leagueCount": len(seasons), "seeds": list(seasons), "spots": {}}
    for spot in (25, 30, 35):
        rows = [r for games in seasons.values() for r in games if r["spot"] == spot]
        drives = [d for r in rows for d in r["kicksWithFollowingDrive"]]
        first = [r["openingDrive"] for r in rows if r.get("openingDrive")]
        rates = {
            key: sum(r[key] for r in rows) / (2 * len(rows))
            for key in ("rushingTD", "passingTD", "fg", "fgAttempts", "punts", "interceptions", "turnovers", "madePAT")
        }
        rates["points"] = sum(r["homePts"] + r["awayPts"] for r in rows) / (2 * len(rows))
        result["spots"][spot] = {
            "teamGame": rates,
            "allOrdinaryKickoffDrives": drive_rates(drives),
            "touchbackDrives": drive_rates([d for d in drives if d["kind"] == "touchback"]),
            "returnedKickDrives": drive_rates([d for d in drives if d["kind"] == "returned"]),
            "matchedOpeningTouchbacks": drive_rates([d for d in first if d["kind"] == "touchback"]),
        }
        if spot != 25:
            result["spots"][spot]["matchedDifference"] = compare(seasons, spot)
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    summarize(Path(sys.argv[1]))

