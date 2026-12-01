"""Replay Ellis Berry's original club reunion or an older Hayden Gaines checkpoint."""
import argparse
from pathlib import Path
import runpy
import shutil
import tempfile


helpers = runpy.run_path(str(Path(__file__).with_name("test-offer-comparison.py")))
engine, read = helpers["engine"], helpers["read_career"]


def fox_river(executable, saves):
    with engine(executable, saves) as send:
        page = send("new", seed=51671)
        file = saves / (page["careerID"] + ".career")
        send("job", key=page["rows"][0]["key"])
        for _ in range(5):
            send("seasonEnd")
            page = send("retention")
            state = read(file, include_history=False)
            if state["year"] == 2030:
                return file
            if not isinstance(state.get("userClub"), int):
                send("job", key=page["rows"][0]["key"])
            send("freeAgency")
            for _ in range(6):
                send("resolve")
            page = send("draft")
            while page["phase"] == "Draft":
                page = send("pick", screen="Scouting", key=page["rows"][0]["key"])
            send("finishPreseason")
            send("camp")
            send("next")
    raise AssertionError("Fox River checkpoint was not reached")


def test(executable, source, saves, coach_id, role, expected_salary):
    before = read(source, include_history=False)
    destination = saves / (before["id"] + ".career")
    shutil.copyfile(source, destination)
    club = before["userClub"]
    original = {person["role"]: person for person in before["staffOffice"]["staffs"][club]}
    route = "Return to staff/" + str(coach_id)
    with engine(executable, saves) as send:
        send("load", key=destination.stem)
        staff = send("view", screen="Staff")
        available = next(row for row in staff["rows"] if row["key"] == str(coach_id))
        assert any(action.get("option") == route for action in available["actions"]), available
        former = [row for row in staff["rows"] if any(action.get("option", "").startswith("Return to staff/")
                                                    for action in row["actions"])]
        shortcut, = (action for action in staff["actions"] if action["title"].startswith("Former coordinator"))
        home = send("view", screen=shortcut["option"])
        assert {row["key"] for row in home["rows"]} == {row["key"] for row in former}
        entry = next(row for row in home["rows"] if row["key"] == str(coach_id))
        assert original[role]["name"] in home["subtitle"] + entry["detail"]
        assert entry["cells"][1:] == [role, expected_salary]
        print("From Staff", shortcut["title"], "opened", len(home["rows"]), "candidate(s)")
        preview = send("view", screen=route)
        assert original[role]["name"] in preview["subtitle"]
        offer = preview["rows"][0]
        assert offer["cells"][1:] == [role, expected_salary], offer
        assert any(action["code"] == "hire" and action["option"] == role for action in offer["actions"])
        print("Review", preview["subtitle"], offer["cells"], offer["detail"], sep="\n")
        answer = send("hire", screen=home["screen"], key=str(coach_id), option=role)
        assert answer["screen"] == "Staff"
    with engine(executable, saves) as send:
        send("load", key=destination.stem)
        closed = send("view", screen=route)
        assert not closed["rows"] and not any(action["code"] == "hire" for action in closed["actions"])
    final = read(destination, include_history=False)
    new = {p["role"]: p for p in final["staffOffice"]["staffs"][club]}
    assert new[role]["id"] == coach_id
    assert all(new[job]["id"] == person["id"] for job, person in original.items() if job != role)
    assert [p["id"] for p in final["clubs"][club]["players"]] == [p["id"] for p in before["clubs"][club]["players"]]
    assert not any(person["id"] == coach_id for person in final["staffOffice"]["candidates"])
    print("Reopened", new[role]["name"], role, final["clubs"][club]["plan"]["offense"], final["clubs"][club]["plan"]["defense"])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("--source-engine", type=Path, help="Original 50ee53d Windows build used for seed 51671")
    parser.add_argument("--career", type=Path)
    parser.add_argument("--gaines", action="store_true", help="Use the 2050 Silver Basin review instead of Fox River")
    args = parser.parse_args()
    if args.gaines and not args.career:
        parser.error("--gaines requires the Silver Basin career checkpoint")
    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        original = root / "original"
        original.mkdir()
        scratch = root / "trial"
        scratch.mkdir()
        source = args.career or fox_river(args.source_engine or args.engine, original)
        witness = (266, "Defensive coordinator", "$1.92M") if args.gaines else (230, "Offensive coordinator", "$1.52M")
        test(args.engine, source, scratch, *witness)
