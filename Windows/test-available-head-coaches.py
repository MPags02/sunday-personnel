"""Check available head-coach interviews and the retained coordinator on real Windows saves."""
import argparse
from pathlib import Path
import runpy
from tempfile import TemporaryDirectory

support = runpy.run_path(str(Path(__file__).with_name("test-offer-comparison.py")))
engine = support["engine"]
read_career = support["read_career"]
HEAD = "Head coach"
COORDINATORS = {"Offensive coordinator", "Defensive coordinator", "Special teams"}


def staff(career, club):
    return {member["role"]: member for member in career["staffOffice"]["staffs"][club]}


def review(executable, directory, seed, offer, coach, predecessor, scheme):
    directory.mkdir()
    with engine(executable, directory) as send:
        jobs = send("new", seed=seed)
        identifier = jobs["careerID"]
        path = directory / (identifier + ".career")
        send("job", key=jobs["rows"][offer]["key"])
        before = read_career(path, include_history=False)
        club = before["userClub"]
        roster = staff(before, club)
        available = {c["id"]: c for c in before["staffOffice"]["candidates"]}
        old = roster["Offensive coordinator"]
        assert old["name"] == predecessor
        ordinary = send("view", screen="Staff")
        index = next(a for a in ordinary["actions"] if a.get("option") == "Head coach interviews")
        selected = next(r for r in ordinary["rows"] if r["cells"][0] == coach)
        direct = next(a for a in selected["actions"] if a.get("focusKey") == selected["key"])
        assert direct["option"] == index["option"]
        assert any(a["code"] == "hire" and a["option"] == "Offensive coordinator" for a in selected["actions"])
        board = send("view", screen=direct["option"])
        eligible = {str(c["id"]) for c in available.values() if c["role"] in COORDINATORS | {HEAD}}
        assert {r["key"] for r in board["rows"]} == eligible
        assert len(board["rows"]) == len(eligible)
        row = next(r for r in board["rows"] if r["key"] == direct["focusKey"])
        assert row["cells"][2] == "Delegates to OC"
        assert predecessor in row["detail"] and scheme in row["detail"]
        action = next(a for a in row["actions"] if a["option"] == HEAD)
        for r in board["rows"]:
            if "Over budget" in r["detail"]:
                assert not r["actions"]
        unchanged = read_career(path, include_history=False)
        assert roster == staff(unchanged, club)
        result = send(action["code"], key=row["key"], option=action["option"], screen=board["screen"])
        assert result["screen"] == "Staff"
        send("load", key=identifier)
        after = read_career(path, include_history=False)
        installed = staff(after, club)
        assert installed[HEAD]["id"] == int(selected["key"])
        assert installed["Offensive coordinator"] == old
        assert all(installed[r] == m for r, m in roster.items() if r != HEAD)
        assert after["clubs"][club]["plan"]["offense"] == scheme
        assert after["clubs"][club]["players"] == before["clubs"][club]["players"]
        assert selected["key"] not in {r["key"] for r in send("view", screen=board["screen"])["rows"]}
        print(coach, row["cells"][3], "appointed,", predecessor, "retained with", scheme)


def check_budget(executable, directory):
    directory.mkdir()
    with engine(executable, directory) as send:
        jobs = send("new", seed=774301)
        identifier = jobs["careerID"]
        send("job", key=jobs["rows"][0]["key"])
        for coach in (234, 246, 239, 242):
            row = next(r for r in send("view", screen="Staff")["rows"] if r["key"] == str(coach))
            hire = next(a for a in row["actions"] if a["code"] == "hire")
            send("hire", key=row["key"], option=hire["option"], screen="Staff")
        send("load", key=identifier)
        board = send("view", screen="Head coach interviews")
        row = next(r for r in board["rows"] if r["cells"][0] == "Tristan Fields")
        assert "Over budget · Golden Gate Seals" in row["detail"]
        assert "$12.94M / $12.90M" in row["detail"]
        assert not row["actions"]
        print("Golden Gate kept its interview and withheld an appointment $39,000 over budget")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    args = parser.parse_args()
    with TemporaryDirectory() as storage:
        review(args.engine, Path(storage) / "north", 76122, 0, "Dominic Ingram", "Joshua Dawson", "Max protection")
        review(args.engine, Path(storage) / "magnolia", 52917, 1, "Micah Greene", "Christian Chang", "Max protection")
        check_budget(args.engine, Path(storage) / "budget")
