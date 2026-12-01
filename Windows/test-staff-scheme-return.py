"""Replay three same-week North Sound hires and one completed practice on Windows."""
import argparse
from pathlib import Path
import runpy
import shutil
from tempfile import TemporaryDirectory

support = runpy.run_path(str(Path(__file__).with_name("test-offer-comparison.py")))
engine, read_career = support["engine"], support["read_career"]


def hire(send, person, expected):
    board = send("view", screen="Staff")
    row = next(r for r in board["rows"] if r["key"] == str(person["id"]))
    action = next(a for a in row["actions"] if a["code"] == "hire" and a["option"] == person["role"])
    quote = next(line for line in row["detail"].splitlines() if line.startswith("Defense · "))
    assert expected in quote and person["name"] in quote, quote
    send(action["code"], screen="Staff", key=row["key"], option=action["option"])
    return quote


def trial(executable, work):
    untouched = work / "untouched"
    untouched.mkdir()
    with engine(executable, untouched) as send:
        offer = send("new", seed=76122)
        send("job", key=offer["rows"][0]["key"])
        original = untouched / (offer["careerID"] + ".career")
    before = read_career(original, include_history=False)
    club = before["userClub"]
    role = "Defensive coordinator"
    incumbent = next(c for c in before["staffOffice"]["staffs"][club] if c["role"] == role)
    candidates = [c for c in before["staffOffice"]["candidates"] if c["role"] == role]
    for branch in ["different", "same", "keep", "play"]:
        directory = work / branch
        directory.mkdir()
        save = directory / original.name
        shutil.copyfile(original, save)
        with engine(executable, directory) as send:
            send("load", key=save.stem)
            quote = "Kept the original staff"
            if branch != "keep":
                changed = branch != "same"
                candidate = next(c for c in candidates if (c["defense"] != incumbent["defense"]) == changed)
                hire(send, candidate, "new scheme, 40%" if changed else "same scheme, 100%")
                if branch == "play":
                    send("week")
                send("load", key=save.stem)
                expected = {"same": "same scheme, 100%", "different": "returning scheme, 100%", "play": "new scheme, 40%"}
                quote = hire(send, incumbent, expected[branch])
            send("load", key=save.stem)
            after = read_career(save, include_history=False)
            staff = after["staffOffice"]["staffs"][club]
            assert [c["id"] for c in staff] == [c["id"] for c in before["staffOffice"]["staffs"][club]]
            if branch != "play":
                assert staff == before["staffOffice"]["staffs"][club]
                assert after["clubs"][club]["players"] == before["clubs"][club]["players"]
            assert after["week"] == before["week"] + int(branch == "play")
            plan = after["clubs"][club]["plan"]
            familiarity = plan.get("defensiveFamiliarity", 1)
            assert plan["defense"] == incumbent["defense"] and familiarity == (0.4 if branch == "play" else 1)
            current = next(r for r in send("view", screen="Staff")["rows"] if r["key"] == str(incumbent["id"]))
            assert f"{round(familiarity * 100)}% familiar" in current["detail"].splitlines()[0]
            print(branch, quote, "· filed", current["detail"].splitlines()[0])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("executable", type=Path)
    args = parser.parse_args()
    with TemporaryDirectory() as tmp:
        trial(args.executable, Path(tmp))
