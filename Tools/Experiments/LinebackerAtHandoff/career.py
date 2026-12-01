"""Follow Atlantic Reach's first two linebackers through three normal seasons and reopen saves."""

import argparse
import json
import runpy
import shutil
import sys
from collections import Counter
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(REPO / "Tools"))
from audit_simulation import advance_offseason, read_career

engine = runpy.run_path(str(REPO / "Windows/test-spring-bid-order.py"))["engine"]
NAMES = {436: "Diego Carroll", 437: "Brett Joseph"}


def campaign(executable, folder, raise_joseph, opening=None):
    folder.mkdir(parents=True)
    receipts = []
    with engine(executable, folder) as send:
        if opening:
            original = read_career(opening, include_history=False)
            assert original["userClub"] == 4 and original["year"] == 2026 and original["week"] == 1
            save = folder / (original["id"] + ".career")
            shutil.copyfile(opening, save)
            send("load", key=save.stem)
        else:
            start = send("new", seed=28501)
            save = folder / (start["careerID"] + ".career")
            send("job", key="4")
        if raise_joseph:
            send("raise", screen="Roster", key="437")
        rank = send("view", screen="Roster")
        chart = {
            r["cells"][0]: r["cells"][1]
            for r in rank["rows"]
            if r["cells"][0] in NAMES.values()
        }
        assert chart["Brett Joseph"] == ("LB1" if raise_joseph else "LB2")
        for year in range(2026, 2029):
            weekly = {}
            work = {name: Counter() for name in NAMES.values()}
            evidence = []
            first_reopen = False
            for _ in range(18):
                send("week")
                state = read_career(save, include_history=False)
                book = state.get("latestGame")
                if not book:
                    continue
                scheduled = book["playedFixture"]["scheduled"]
                week = scheduled["week"]
                if scheduled["year"] != year or week in weekly:
                    continue
                weekly[week] = [book["homePoints"], book["awayPoints"]]
                for play in book["events"]:
                    if play["offenseID"] == state["userClub"] or play["kind"] != "run":
                        continue
                    tackle = play.get("tackle") or {}
                    read = play.get("runRead") or {}
                    hit = read.get("firstContact") or {}
                    for id, name in NAMES.items():
                        counts = work[name]
                        if id == tackle.get("playerID") and play["yards"] < 0:
                            counts["rush_loss"] += 1
                        if id != hit.get("defenderID"):
                            continue
                        counts["missed" if hit["escaped"] else "held"] += 1
                        if hit.get("yardsFromLine", 0) >= 0 or hit["escaped"]:
                            continue
                        counts["held_behind_line"] += 1
                        if play["yards"] < 0:
                            counts["held_behind_line_and_loss"] += 1
                        if len(evidence) < 4:
                            evidence.append(
                                {
                                    "week": week,
                                    "play": play["id"],
                                    "defender": name,
                                    "opponent": play["offenseID"],
                                    "first_contact": hit["yardsFromLine"],
                                    "yards": play["yards"],
                                    "carrier": play["carrierID"],
                                    "tackler": tackle.get("playerID"),
                                }
                            )
                if not first_reopen and evidence:
                    send("load", key=save.stem)
                    restored = read_career(save, include_history=False)["latestGame"]
                    assert (
                        restored["events"] == book["events"]
                        and restored["players"] == book["players"]
                    )
                    first_reopen = True
            assert len(weekly) == 17
            send("seasonEnd")
            send("load", key=save.stem)
            state = read_career(save, include_history=False)
            own = state["teamStatistics"][str(state["userClub"])]
            for id, name in NAMES.items():
                line = own.get(str(id), {})
                work[name]["total_snaps"] = line.get("snaps", 0)
                work[name]["scrimmage_snaps"] = line.get("snaps", 0) - (
                    line.get("specialSnaps") or 0
                )
                if "lossTackles" in line:
                    # Season chart also includes QB scrambles; this observer isolates designed runs.
                    assert (
                        line["lossTackles"].get("rushes", 0) >= work[name]["rush_loss"]
                    )
            receipts.append(
                {
                    "year": year,
                    "games": len(weekly),
                    "chart_at_start": chart if year == 2026 else None,
                    "team": state["userClub"],
                    "score_by_week": weekly,
                    "players": work,
                    "weekly_reopen_verified": first_reopen,
                    "examples": evidence,
                }
            )
            if year < 2028:
                advance_offseason(send, save.stem, year)
    (folder / "receipts.json").write_text(
        json.dumps(receipts, indent=2) + "\n", encoding="utf-8"
    )


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("executable", type=Path)
    cli.add_argument("new_save_folder", type=Path)
    cli.add_argument("--raise-joseph", action="store_true")
    cli.add_argument("--opening", type=Path, help="Saved first week with Carroll and Joseph on Atlantic Reach")
    a = cli.parse_args()
    campaign(a.executable.resolve(), a.new_save_folder.resolve(), a.raise_joseph, a.opening)
