"""Replay a real GM's coordinator departure on Windows. The input is an untouched season-review career."""
import argparse
from pathlib import Path
import runpy
import shutil
from tempfile import TemporaryDirectory

support = runpy.run_path(str(Path(__file__).with_name("test-offer-comparison.py")))
engine, read_career = support["engine"], support["read_career"]


def copy_career(source, directory):
    directory.mkdir()
    live = read_career(source, include_history=False)
    path = directory / (live["id"] + ".career")
    shutil.copyfile(source, path)
    return path


def opening(send, path):
    before = read_career(path, include_history=False)
    send("load", key=path.stem)
    office = send("retention")
    row = next(row for row in office["rows"] if row["key"].startswith("Opening/"))
    screen = row["actions"][0]["option"]
    result = send("view", screen=screen)
    acting = result["rows"][0]
    assert acting["cells"][1] == "Acting"
    assert "If appointed" in acting["detail"]
    assert row["cells"][1] == result["subtitle"]
    send("load", key=path.stem)
    live = read_career(path, include_history=False)
    club = live["userClub"]
    job = next(j for j in live["staffOffice"]["actingCoordinators"] if str(j["interim"]) == acting["key"])
    assert job["departedName"] in result["subtitle"] and live["clubs"][job["destination"]]["name"] in result["subtitle"]
    unit = "offense" if job["role"] == "Offensive coordinator" else "defense"
    known = "offensiveFamiliarity" if unit == "offense" else "defensiveFamiliarity"
    old_plan = before["clubs"][club]["plan"]
    plan = live["clubs"][club]["plan"]
    assert (plan[unit], plan.get(known)) == (old_plan[unit], old_plan.get(known))
    assert next(p for p in live["staffOffice"]["staffs"][job["destination"]] if p["role"] == "Head coach")["name"] == job["departedName"]
    assert any(r["key"] == row["key"] for r in send("view", screen="Staff")["rows"])
    print(result["subtitle"], acting["cells"][0], "kept", plan[unit], plan.get(known, 1), flush=True)
    return club, job, result, unit, known


def replay(executable, source, directory, choice):
    path = copy_career(source, directory)
    with engine(executable, directory) as send:
        club, job, report, unit, known = opening(send, path)
        actor = report["rows"][0]
        if choice == "wait":
            send("freeAgency")
            draft = send("draft")
            while draft["phase"] == "Draft":
                draft = send("pick", screen="Scouting", key=draft["rows"][0]["key"])
            send("finishPreseason")
            send("camp")
            send("next")
            send("week")
            office = send("load", key=path.stem)
            assert not any(row["key"].startswith("Opening/") for row in office["rows"])
            reopened = send("view", screen=report["screen"])
            assert reopened["rows"][0]["key"] == actor["key"]
            live = read_career(path, include_history=False)
            staff = next(p for p in live["staffOffice"]["staffs"][club] if p["role"] == job["role"])
            assert staff["id"] == job["interim"] and staff["games"] > 0
            assert live["clubs"][club]["plan"][unit] == job[unit]
            print("Acting through camp and first game", staff["name"], staff["games"], live["clubs"][club]["plan"][unit], flush=True)
            return

        row = actor if choice == "confirm" else next(r for r in report["rows"][1:] if
            r["actions"] and any("same scheme" in line for line in r["detail"].splitlines()))
        action = row["actions"][0]
        result = send(action["code"], screen=report["screen"], key=row["key"], option=action["option"])
        assert result["screen"] == "Staff"
        send("load", key=path.stem)
        assert not send("view", screen=report["screen"])["rows"]
        after = read_career(path, include_history=False)
        remaining = after["staffOffice"].get("actingCoordinators", [])
        assert not any(j["interim"] == job["interim"] for j in remaining)
        people = after["staffOffice"]["staffs"][club]
        candidate = next(p for p in people if p["role"] == job["role"])
        assert candidate["id"] == int(row["key"])
        assert after["clubs"][club]["plan"][unit] in row["detail"]
        assert after["staffOffice"]["appointments"][-1].get("acting") is None
        print("Appointed", candidate["name"], after["clubs"][club]["plan"][unit],
              after["clubs"][club]["plan"].get(known, 1), flush=True)


def historical(released, candidate, source, directory):
    path = copy_career(source, directory)
    with engine(released, directory) as send:
        send("load", key=path.stem)
        send("retention")
    old = read_career(path, include_history=False)
    with engine(candidate, directory) as send:
        office = send("load", key=path.stem)
        assert not any(row["key"].startswith("Opening/") for row in office["rows"])
        assert not any(row["key"].startswith("Opening/") for row in send("view", screen="Staff")["rows"])
    new = read_career(path, include_history=False)
    club = old["userClub"]
    assert new["staffOffice"]["staffs"][club] == old["staffOffice"]["staffs"][club]
    assert new["clubs"][club]["plan"] == old["clubs"][club]["plan"]
    print("Previously permanent staff and installed scheme survived reload", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("review", type=Path)
    parser.add_argument("--released-engine", type=Path)
    args = parser.parse_args()
    with TemporaryDirectory() as storage:
        root = Path(storage)
        for choice in ("confirm", "alternative", "wait"):
            replay(args.engine, args.review, root / choice, choice)
        if args.released_engine:
            historical(args.released_engine, args.engine, args.review, root / "previous")
