"""Compare unmodified end-of-season saves under two normal Windows engines."""
import argparse
from collections import Counter
import json
from pathlib import Path
import shutil
from statistics import median

from replay_tight_end_careers import read_career, session


def players(game):
    found = {a["id"]: (c["id"], a, "active") for c in game["clubs"] for a in c["players"]}
    for status in ("injured", "practice"):
        for club, group in game["market"].get("reserves", {}).get(status, {}).items():
            for a in group:
                found[a["id"]] = (int(club), a, status)
    for a in game["market"].get("freeAgents", []):
        found[a["id"]] = (None, a, "free agent")
    return found


def spring(engine, source, folder, career):
    folder.mkdir(parents=True, exist_ok=True)
    save = folder / (career + ".career")
    shutil.copyfile(source, save)
    with session(engine, folder, career) as send:
        send("retention")
    with session(engine, folder, career) as send:
        page = send("view", screen="Roster")
        reports = {r["key"]: r["reports"].get("development", []) for r in page["rows"] if r.get("reports")}
    return read_career(save), reports


def compare(engine, candidate, end, folder):
    base = read_career(end)
    career = base["id"]
    year = base["year"]
    old, old_reports = spring(engine, end, folder / "released", career)
    new, new_reports = spring(candidate, end, folder / "candidate", career)
    a, b = players(old), players(new)
    assert a.keys() == b.keys() and old.get("retirees") == new.get("retirees")
    assert old["market"].get("contracts") == new["market"].get("contracts")
    attendance = base["market"].get("trainingThisSeason", {})
    teaching = base.get("seasonInstruction", {})
    rows = []
    # An all-year multiplier would also reduce the separate game-work term in
    # recognition. Calculate that counterfactual directly, without changing the game.
    for key, (club, player, status) in players(base).items():
        if key not in a:
            continue
        pid = str(key)
        before, after = a[key][1], b[key][1]
        assert before["style"] == after["style"] and before["weeksOut"] == after["weeksOut"]
        delta = {s: after["skills"][s] - x for s, x in before["skills"].items()}
        terms = teaching.get("attendance", {}).get(pid, {})
        attached = Counter()
        for profile, count in terms.items():
            attached[teaching["profiles"][int(profile)]["club"]] += count
        healthy = {team: attendance.get("healthyWeeksByClub", {}).get(str(team), {}).get(pid, 0) for team in attached}
        hist = [s for s in new.get("playerHistory", {}).get(pid, []) if s["year"] == year]
        review = hist[-1].get("development", {}) if hist else {}
        case = base.get("injuriesByPlayer", {}).get(pid, [])
        stats = base.get("statistics", {}).get(pid, {})
        special = stats.get("specialSnaps") or 0
        specialist = player["position"] in ("K", "P")
        played = special if specialist else stats.get("snaps", 0) - special
        attachedWeeks = sum(attached.values())
        missedFraction = max(0, 1 - sum(healthy.values()) / attachedWeeks) if attachedWeeks else 0
        currentAccess = 0.55 if player["weeksOut"] else 1
        blanket = 1.5 * min(1, played / (100 if specialist else 600)) * currentAccess * 0.45 * missedFraction
        rows.append(dict(id=key, name=player["name"], pos=player["position"], year=year, age=player["age"],
                         status=status, club=club, activeRehab=player["weeksOut"] > 0, attached=dict(attached), healthy=healthy,
                         away=attendance.get("unsignedWeeks", {}).get(pid, 0), injuries=case,
                         oldInjury=any(i["year"] < year for i in case), thisInjury=any(i["year"] == year for i in case),
                         snaps=stats.get("snaps", 0), special=special, delta=delta,
                         blanketClaimedGameRecognitionLoss=blanket,
                         review=review, publicBefore=old_reports.get(pid), publicAfter=new_reports.get(pid)))
    return rows


def summary(rows):
    actual = [r for r in rows if any(abs(d) > 1e-8 for d in r["delta"].values())]
    def ranges(group):
        v = sorted(r["delta"]["technique"] for r in group)
        return [len(group), round(median(v), 3), round(min(v), 3)] if group else [0]
    return {"year_players": len(rows), "changed_players_median_min_technique": ranges(actual),
            "nonzeroTechniqueChange": ranges([r for r in actual if abs(r["delta"]["technique"]) > 1e-8]),
            "affectedByPosition": {p: ranges([r for r in actual if r["pos"] == p]) for p in sorted({r["pos"] for r in rows})},
            "recoveringAtSpring": [sum(r["activeRehab"] for r in rows), sum(r["activeRehab"] for r in actual)],
            "awarenessChanges": sum(abs(r["delta"]["awareness"]) > 1e-8 for r in rows),
            "unknownOrCompleteWhenChanged": [r["name"] for r in actual if not r["attached"] or sum(r["healthy"].values()) >= sum(r["attached"].values())],
            "signedAfterTimeAway": ranges([r for r in actual if r["away"] and r["club"] is not None]),
            "multipleTeachingClubs": ranges([r for r in actual if len(r["attached"]) > 1]),
            "onlyPriorInjury": ranges([r for r in actual if r["oldInjury"] and not r["thisInjury"]]),
            "noDatedInjury": ranges([r for r in actual if not r["injuries"]])}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("candidate", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("end", type=Path, nargs="+")
    args = parser.parse_args()
    args.output.mkdir(exist_ok=True, parents=True)
    all_rows = []
    for n, source in enumerate(args.end):
        saved = args.output / f"cohort-{n}.json"
        result = compare(args.engine.resolve(), args.candidate.resolve(), source.resolve(), args.output / str(n))
        saved.write_text(json.dumps(result, ensure_ascii=False), encoding="utf-8")
        all_rows += result
        print(n, json.dumps(summary(result)), flush=True)
    print("TOTAL", json.dumps(summary(all_rows)), flush=True)
