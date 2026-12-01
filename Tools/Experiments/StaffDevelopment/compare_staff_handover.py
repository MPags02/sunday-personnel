"""Play three funded staff decisions with the Windows engine from 5dc503b or its successor.

python Tools/Experiments/StaffDevelopment/compare_staff_handover.py --engine path/to/PersonnelEngine.exe
Select one career with --seed 39173, 54427 or 69131.
Use --quarterback-handover alone to replay the incumbent's veteran passing style after a switch.
"""
import argparse
import hashlib
import json
from pathlib import Path
import plistlib
import runpy
import shutil
from tempfile import TemporaryDirectory

GAME = runpy.run_path(str(Path(__file__).resolve().parents[3] / "Windows/test-offer-comparison.py"))
ENGINE, READ = GAME["engine"], GAME["read_career"]
DEVELOPMENT = "Player development"
# player, observed hiring week after his last rep, candidate caller, job
CASES = {39173: (620, 4, 229, "Offensive coordinator"),
         54427: (753, None, None, None),
         69131: (3049, 11, 235, "Defensive coordinator")}


def copy_save(source, folder):
    folder.mkdir()
    return Path(shutil.copy2(source, folder))


def canonical_line(line):
    # Swift encodes these enum-keyed maps as alternating keys and values in unspecified order.
    for group, key in ((line.get("film", {}).get("receivingAlignment", {}), "locations"),
                       (line.get("rushUsage", {}), "runs")):
        entries = group.get(key)
        if isinstance(entries, list):
            group[key] = dict(zip(entries[::2], entries[1::2]))
    return line


def receipt(state, club, player):
    work = state["teamStatistics"][str(club)][str(player)]
    ledger = plistlib.loads(state["leagueGameSeasons"]["2026"]["data"])
    weeks = [g["week"] for g in ledger if player in g["awayPlayers"] or player in g["homePlayers"]]
    practice = state["market"]["trainingThisSeason"]["healthyWeeksByClub"][str(club)].get(str(player), 0)
    for players in state["teamStatistics"].values():
        for line in players.values():
            canonical_line(line)
    football = ([(g["id"], g["homeScore"], g["awayScore"]) for g in state["schedule"]], state["teamStatistics"])
    digest = hashlib.sha256(plistlib.dumps(football, fmt=plistlib.FMT_BINARY, sort_keys=True)).hexdigest()
    return work, weeks, practice, digest


def play(exe, source, folder, seed, dev_week=None, caller_week=None):
    player, _, caller, job = CASES[seed]
    save = copy_save(source, folder)
    with ENGINE(exe, folder) as send:
        send("load", key=save.stem)
        start = READ(save, include_history=False)
        club = start["userClub"]
        staff = send("view", screen="Staff")
        rows = {int(row["key"]): row for row in staff["rows"] if row["key"].isdigit()}
        office = start["staffOffice"]
        incumbent = next(c for c in office["staffs"][club] if c["role"] == DEVELOPMENT)
        funded = [c for c in office["candidates"] if c["role"] == DEVELOPMENT and
                  any(a["code"] == "hire" for a in rows[c["id"]]["actions"])]
        replacement = max(funded, key=lambda c: (abs(c["teaching"] - incumbent["teaching"]), -c["id"]))
        original = next(p for p in start["clubs"][club]["players"] if p["id"] == player)
        before_change = None
        for week in sorted({w for w in (dev_week, caller_week) if w is not None}):
            current = READ(save, include_history=False)["week"]
            for _ in range(week - current):
                send("week")
            if week == caller_week:
                before_change = READ(save, include_history=False)["teamStatistics"][str(club)][str(player)]
                send("hire", key=str(caller), option=job, screen="Staff")
            if week == dev_week:
                send("hire", key=str(replacement["id"]), option=DEVELOPMENT, screen="Staff")
            send("load", key=save.stem)
        payroll = send("view", screen="Staff")["subtitle"]
        send("seasonEnd")
        end = READ(save, include_history=False)
        work, weeks, available, digest = receipt(end, club, player)
        if before_change is not None:
            assert weeks and max(weeks) < caller_week and before_change == work
        send("retention")
        send("load", key=save.stem)
        spring = READ(save)
        season = next(h for h in spring["playerHistory"][str(player)] if h["year"] == 2026)
        now = next(p for p in spring["clubs"][club]["players"] if p["id"] == player)
        return {"seed": seed, "club": start["clubs"][club]["name"], "player": original["name"],
                "developmentHireWeek": dev_week, "callerHireWeek": caller_week,
                "retained": incumbent["name"], "candidate": replacement["name"],
                "candidateProfile": rows[replacement["id"]]["detail"], "staffPayroll": payroll,
                "callerProfile": rows[caller]["detail"] if caller_week else None,
                "gamesPlayed": weeks, "healthyPracticeWeeks": available, "totalSnaps": work["snaps"],
                "development": season["development"], "springSkills": now["skills"],
                "regularAndPlayoffScoresAndOfficialRegularSeasonLinesSHA256": digest}


def quarterback_handover(exe, source, root, hire):
    folder = root / ("new-caller" if hire else "old-caller")
    file = copy_save(source, folder)
    with ENGINE(exe, folder) as send:
        send("load", key=file.stem)
        for _ in range(9):
            send("week")
        before = READ(file, include_history=False)
        for _ in range(2):
            send("lower", key="601", screen="Roster")
        if hire:
            send("hire", key="229", option="Offensive coordinator", screen="Staff")
        send("load", key=file.stem)
        send("seasonEnd")
        end = READ(file, include_history=False)
        played = end["statistics"]["601"]
        assert canonical_line(played) == canonical_line(before["statistics"]["601"])
        assert played["snaps"] == 483 and played["attempts"] == 202
        def passer(career):
            return next(p for p in career["clubs"][6]["players"] if p["id"] == 601)
        send("retention")
        send("load", key=file.stem)
        spring = READ(file)
        return {"player": passer(before)["name"], "weekTenHiredNash": hire,
                "timesPassedBeforeBenching": played["attempts"], "totalOffensiveSnaps": played["snaps"],
                "yearEndStyle": passer(end)["style"], "springStyle": passer(spring)["style"],
                "seasonReview": spring["playerHistory"]["601"][-1]["development"]}


def study(exe, root, seed, quarterback=False):
    original = root / "original"
    original.mkdir(parents=True)
    with ENGINE(exe, original) as send:
        job = send("new", seed=seed)
        send("job", key=job["rows"][0]["key"])
        source = original / (job["careerID"] + ".career")
    if quarterback:
        for hire in (False, True):
            print(json.dumps(quarterback_handover(exe, source, root, hire), ensure_ascii=False), flush=True)
        return
    baseline = None
    change = CASES[seed][1]
    choices = [(None, None), (1, None), (10, None)]
    if change is not None:
        choices.extend([(None, change), (change, None), (change, change)])
    for i, (dev, caller) in enumerate(choices):
        result = play(exe, source, root / str(i), seed, dev, caller)
        digest = result["regularAndPlayoffScoresAndOfficialRegularSeasonLinesSHA256"]
        if baseline is None:
            baseline = digest
        if caller is None:
            assert digest == baseline, "Development hires unexpectedly changed recorded football"
        print(json.dumps(result, ensure_ascii=False, sort_keys=True), flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine", type=Path, required=True)
    parser.add_argument("--seed", type=int, choices=CASES, action="append")
    parser.add_argument("--quarterback-handover", action="store_true")
    args = parser.parse_args()
    with TemporaryDirectory() as temp:
        seeds = [39173] if args.quarterback_handover else args.seed or CASES
        for seed in seeds:
            study(args.engine.resolve(strict=True), Path(temp) / str(seed), seed, args.quarterback_handover)
