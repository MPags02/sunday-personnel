"""Compare a direct HC interview with an internal promotion and restored coordinator staff.

Use --observe to print the staffing outcomes on an earlier executable.
"""
import argparse
from pathlib import Path
import runpy
import shutil
from tempfile import TemporaryDirectory

support = runpy.run_path(str(Path(__file__).with_name("test-offer-comparison.py")))
engine, read_career = support["engine"], support["read_career"]


def action(page, member, command, option=None):
    row = next(row for row in page["rows"] if row["key"] == str(member))
    return next((a for a in row["actions"] if a["code"] == command and
                 (option is None or option == a.get("option"))), None)


def take(send, page, member, command, option=None):
    choice = action(page, member, command, option)
    if not choice:
        raise AssertionError(f"{member} cannot {command} on {page['screen']}")
    return send(command, screen=page["screen"], key=str(member), option=choice.get("option"))


def branch(executable, original, folder, club, candidate, incumbent, direct):
    folder.mkdir()
    path = folder / original.name
    shutil.copyfile(original, path)
    member, role = candidate["id"], candidate["role"]
    with engine(executable, folder) as send:
        send("load", key=path.stem)
        if direct:
            page = send("view", screen="Head coach interviews")
            take(send, page, member, "hire", "Head coach")
        else:
            page = take(send, send("view", screen="Staff"), member, "hire", role)
            page = take(send, page, member, "headCoach", str(club))
            if action(page, incumbent, "hire", role):
                take(send, page, incumbent, "hire", role)
        send("load", key=path.stem)
        career = read_career(path, include_history=False)
        team = career["clubs"][club]
        staff = career["staffOffice"]["staffs"][club]
        head = next(p for p in staff if p["role"] == "Head coach")
        caller = head if head["callsOffense"] else next(p for p in staff if p["role"] == "Offensive coordinator")
        return ([(p["id"], p["role"]) for p in staff], team["players"], career["year"], career["week"],
                send("view", screen="Staff")["subtitle"], caller["name"], team["plan"]["offense"])


def compare(executable, storage, seed, opening, observe):
    start = storage / str(seed)
    start.mkdir()
    with engine(executable, start) as send:
        jobs = send("new", seed=seed)
        send("job", key=jobs["rows"][opening]["key"])
    path = start / (jobs["careerID"] + ".career")
    before = read_career(path, include_history=False)
    club = before["userClub"]
    staff = before["staffOffice"]
    count = changes = 0
    for candidate in staff["candidates"]:
        role, member = candidate["role"], candidate["id"]
        if role not in ("Offensive coordinator", "Defensive coordinator", "Special teams"):
            continue
        incumbent = next(p["id"] for p in staff["staffs"][club] if p["role"] == role)
        direct = branch(executable, path, start / f"direct-{member}", club, candidate, incumbent, True)
        promoted = branch(executable, path, start / f"promote-{member}", club, candidate, incumbent, False)
        assert direct[:5] == promoted[:5], (seed, candidate["name"], "different final jobs, playing roster, date, or payroll")
        changed = direct[5:] != promoted[5:]
        assert observe or not changed, (seed, candidate["name"], direct[5:], promoted[5:])
        print(seed, candidate["name"], role, direct[5:], promoted[5:], flush=True)
        changes += changed
        count += 1
    assert count == 12
    return count, changes


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("--observe", action="store_true")
    args = parser.parse_args()
    with TemporaryDirectory() as directory:
        outcomes = [compare(args.engine, Path(directory), seed, opening, args.observe)
                    for seed, opening in ((76122, 0), (52917, 1))]
    print(f"{sum(c for c, _ in outcomes)} matched appointments; {sum(d for _, d in outcomes)} differed")
