"""Follow the same signed player from a live bid through the next spring's archived receipt."""

import argparse
import json
from pathlib import Path
import runpy
import shutil
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Tools"))
from audit_simulation import read_career

engine = runpy.run_path(str(ROOT / "Windows/test-spring-bid-order.py"))["engine"]


def copy_save(source, directory):
    directory.mkdir()
    destination = directory / source.name
    shutil.copyfile(source, destination)
    return destination


def seasons(executable, root, spring):
    root.mkdir()
    if spring:
        league = copy_save(spring, root / "league")
    else:
        saves = root / "league"
        saves.mkdir()
        with engine(executable, saves) as send:
            jobs = send("new", seed=65677)
            key = jobs["careerID"]
            send("job", key=jobs["rows"][0]["key"])
            send("seasonEnd")
            send("retention")
            send("freeAgency")
        league = saves / (key + ".career")
    with engine(executable, league.parent) as send:
        send("load", key=league.stem)
        for player, annual in [(14, 15150), (31, 16600), (33, 2650)]:
            send("offer", screen="Free agents", key=str(player), annual=annual,
                 guaranteed=2 * annual, years=2, option="Even")
        send("resolve")
        filed = copy_save(league, root / "filed-2027")
        board = send("draft")
        while board["phase"] == "Draft":
            board = send("pick", screen="Scouting", key=board["rows"][0]["key"])
        send("finishPreseason")
        send("camp")
        send("next")
        send("seasonEnd")
        send("retention")
        send("freeAgency")
        later = copy_save(league, root / "spring-2028")
    return filed, later


def check(executable, source, folder, expected_year, archive, rejected=False, key=None):
    save = copy_save(source, folder)
    def current_order():
        state = read_career(save, include_history=False)
        assert state["year"] + 1 == expected_year and state["market"]["phase"] == "Free agency"
        return [p["name"] for p in state["clubs"][state["userClub"]]["players"] if p["position"] == "TE"]

    with engine(executable, folder) as send:
        send("load", key=save.stem)
        page = send("view", screen="Bidding results")
        entry = next(r for r in page["rows"] if r["key"] == "14")
        assert page["title"] == "2027 free agency · Round 1"
        assert entry["card"]["grade"] == "83" and entry["card"]["edition"] == "2027 free agency"
        assert any(a["code"] == "navigate" for a in entry["actions"])
        before = current_order()
        placement = next((a for a in entry["actions"] if a["code"] == "placeSigning"), None)
        if rejected:
            assert archive and placement is None and "Current depth" not in entry["detail"] and key
            try:
                send("placeSigning", key="14", option=key, screen="Bidding results")
            except AssertionError as error:
                assert error.args[0][0] == "placeSigning" and error.args[0][1]
            else:
                raise AssertionError("A dated placement key changed the current roster")
        else:
            assert placement
            incumbent = "Ethan Stokes" if archive else "Jack Bates"
            assert placement["title"] == "Move to TE1 ahead of " + incumbent
            key = placement["option"]
            send("placeSigning", key="14", option=key, screen="Bidding results")
        send("load", key=save.stem)
        after = current_order()
        result = {"year": expected_year, "filedYear": 2027, "filedGrade": entry["card"]["grade"],
                  "action": placement["title"] if placement else None, "orderBefore": before, "orderAfter": after}
        if rejected:
            assert before == after
            active = next(r for r in send("view", screen="Roster")["rows"] if r["key"] == "14")
            assert any(a["code"] == "raise" for a in active["actions"])
            send("raise", screen="Roster", key="14")
            send("load", key=save.stem)
            result["afterCurrentRosterMove"] = current_order()
            assert result["afterCurrentRosterMove"][0] == "Devon Tanner"
        else:
            assert after[0] == "Devon Tanner" and before != after
        return result, key


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("previous_engine", type=Path)
    p.add_argument("candidate_engine", type=Path)
    p.add_argument("directory", type=Path)
    source = p.add_mutually_exclusive_group()
    source.add_argument("--first-spring", type=Path, help="Normal first-spring checkpoint from seed 65677, first job")
    source.add_argument("--archived-case", type=Path, help="Use the filed-2027 and spring-2028 saves from an earlier run")
    args = p.parse_args()
    if args.archived_case:
        args.directory.mkdir()
        normal, old = (next((args.archived_case / phase).glob("*.career")) for phase in ("filed-2027", "spring-2028"))
    else:
        normal, old = seasons(args.previous_engine, args.directory, args.first_spring)
    results = {}
    for label, binary in [("previous", args.previous_engine), ("candidate", args.candidate_engine)]:
        results[label + "Live"], _ = check(binary, normal, args.directory / (label + "-live"), 2027, False)
    results["previousArchive"], key = check(args.previous_engine, old, args.directory / "previous-old", 2028, True)
    results["candidateArchive"], _ = check(args.candidate_engine, old, args.directory / "candidate-old", 2028,
                                          True, rejected=True, key=key)
    print(json.dumps(results, indent=2))
