"""Compare the same spring review with actual vs. full recorded healthy practice.

This is an explicitly constructed causal control for the annual training input.
It changes one attendance counter in a separate copy. The original is untouched.
Use audit_age_and_work.py --seed 95173, then pass its 2027-end.career and ID 3104.
"""
import argparse
from pathlib import Path
import plistlib
import shutil

from audit_age_and_work import players
from replay_tight_end_careers import read_career, session


def compare(engine, source, folder, player, include_legacy=False):
    original = read_career(source, include_history=False)
    club, athlete = players(original)[player]
    career = original["id"]
    training = original["market"]["trainingThisSeason"]
    weeks = training["observedWeeks"]
    observed = training["healthyWeeksByClub"][str(club)].get(str(player), 0)
    if observed == weeks:
        raise ValueError("This player was already available throughout the recorded season.")
    labels = ["recorded", "full-attendance-control"]
    if include_legacy:
        labels.extend(["no-practice-ledger", "partial-club-ledger"])
    results = []
    for label in labels:
        arm = folder / label
        arm.mkdir()
        save = arm / (career + ".career")
        if label == "recorded":
            shutil.copyfile(source, save)
        else:
            envelope = plistlib.loads(source.read_bytes())
            paged = "dynasty" in envelope
            live = plistlib.loads(envelope["dynasty"]["live"]) if paged else envelope["career"]
            practice = live["market"]["trainingThisSeason"]
            if label == "full-attendance-control":
                practice["healthyWeeksByClub"][str(club)][str(player)] = weeks
            elif label == "no-practice-ledger":
                del practice["healthyWeeksByClub"]
            else:
                group = practice["healthyWeeksByClub"][str(club)]
                practice["healthyWeeksByClub"][str(club)] = {p: min(w, weeks // 2) for p, w in group.items()}
            if paged:
                envelope["dynasty"]["live"] = plistlib.dumps(live, fmt=plistlib.FMT_BINARY, sort_keys=False)
            save.write_bytes(plistlib.dumps(envelope, fmt=plistlib.FMT_BINARY, sort_keys=False))
        with session(engine, arm, career) as send:
            send("retention")
        reviewed = read_career(save)
        after = players(reviewed)[player][1]
        history = next(s for s in reviewed["playerHistory"][str(player)] if s["year"] == original["year"])
        results.append((after["skills"], history["development"]))
    print(athlete["name"], "actual vs control healthy weeks:", observed, weeks)
    for label, result in zip(labels, results):
        print(label, "same season-end health:", athlete["weeksOut"], "skills:", result[0], "review:", result[1])
    print("Equal spring skills and staff review:", results[0] == results[1])
    if include_legacy:
        print("Missing ledger matches full-attendance fallback:", results[2] == results[1])
        print("Partial club ledger matches full-attendance fallback:", results[3] == results[1])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("season_end_save", type=Path)
    parser.add_argument("player", type=int)
    parser.add_argument("empty_output", type=Path)
    parser.add_argument("--include-legacy", action="store_true")
    args = parser.parse_args()
    out = args.empty_output.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        parser.error("Use an empty output folder.")
    compare(args.engine.resolve(strict=True), args.season_end_save.resolve(strict=True), out, args.player, args.include_legacy)
