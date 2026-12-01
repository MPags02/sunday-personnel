"""Trace a GM's newly hired coordinator through a full playoff bracket and reload."""
import argparse
from pathlib import Path
import runpy
import shutil
from tempfile import TemporaryDirectory

support = runpy.run_path(str(Path(__file__).with_name("test-offer-comparison.py")))
engine, read_career = support["engine"], support["read_career"]


def play(executable, source_engine, work, seed, job):
    opening = work / f"{seed}-{job}-initial"
    opening.mkdir()
    with engine(source_engine, opening) as send:
        jobs = send("new", seed=seed)
        send("job", key=jobs["rows"][job]["key"])
        for _ in range(18):
            send("week")
    directory = work / f"{seed}-{job}-playoffs"
    directory.mkdir()
    save = directory / (jobs["careerID"] + ".career")
    shutil.copyfile(opening / save.name, save)
    start = read_career(save, include_history=False)
    team = start["userClub"]
    role = "Defensive coordinator"
    original = next(p for p in start["staffOffice"]["staffs"][team] if p["role"] == role)
    with engine(executable, directory) as send:
        send("load", key=save.stem)
        board = send("view", screen="Staff")["rows"]
        candidates = [p for p in start["staffOffice"]["candidates"] if p["role"] == role and p["defense"] != original["defense"]]
        available = {r["key"] for r in board if any(a["code"] == "hire" and a.get("option") == role for a in r["actions"])}
        coach = next(p for p in candidates if str(p["id"]) in available)
        send("hire", screen="Staff", key=str(coach["id"]), option=role)
        readiness = []
        for round_number in range(19, 24):
            state = read_career(save, include_history=False)
            assert state["week"] == round_number
            readiness.append(round(state["clubs"][team]["plan"]["defensiveFamiliarity"] * 100))
            if round_number < 23:
                send("week")
        send("load", key=save.stem)
        after = read_career(save, include_history=False)
        rounds = sorted(f["week"] for f in after["schedule"]
                        if f["week"] >= 19 and team in (f["home"], f["away"]) and "homeScore" in f)
        expected = [40]
        for round_number in range(19, 23):
            prepared = round_number in rounds or (round_number == 19 and bool(rounds))
            expected.append(expected[-1] + 7 * prepared)
        assert readiness == expected, (after["clubs"][team]["name"], rounds, expected, readiness)
        staff = send("view", screen="Staff")["rows"]
        profile = next(r for r in staff if r["key"] == str(coach["id"]))
        assert f"{expected[-1]}% familiar" in profile["detail"].splitlines()[0]
        return_quote = next(r for r in staff if r["key"] == str(original["id"]))
        assert ("returning scheme, 100% familiar" if not rounds else "new scheme, 40% familiar") in return_quote["detail"]
        print(after["clubs"][team]["name"], coach["name"], "played", rounds, "readiness", readiness)
        return rounds


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("executable", type=Path)
    parser.add_argument("--source-engine", type=Path, help="Original release for the seed's regular season")
    args = parser.parse_args()
    with TemporaryDirectory() as tmp:
        played = [play(args.executable, args.source_engine or args.executable, Path(tmp), 76122, job) for job in (0, 2)]
        assert any(played) and not all(played), played
