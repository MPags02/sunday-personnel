"""Check how a rejected GM bid and an accepted one affect real league contracts.

python Windows/test-spring-bid-order.py path/to/PersonnelEngine.exe
Use --source-engine to make the two season-opening careers on the original 94d324f.
"""
import argparse
from contextlib import contextmanager
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "Tools"))
from audit_simulation import advance_offseason, read_career


@contextmanager
def engine(executable, saves):
    with subprocess.Popen(
        [str(executable.resolve())], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
        env=dict(os.environ, SUNDAY_PERSONNEL_SAVES=str(saves)), encoding="utf-8",
        creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
    ) as process:
        def send(action, **fields):
            process.stdin.write(json.dumps(dict(action=action, **fields)) + "\n")
            process.stdin.flush()
            page = json.loads(process.stdout.readline())
            assert "error" not in page, (action, page.get("error"))
            return page

        try:
            yield send
        finally:
            process.stdin.close()
            assert process.wait(timeout=60) == 0


def opening(engine_path, directory, year):
    directory.mkdir()
    with engine(engine_path, directory) as send:
        jobs = send("new", seed=45173)
        key = jobs["careerID"]
        send("job", key=jobs["rows"][0]["key"])
        for season in range(2026, year - 1):
            send("seasonEnd")
            advance_offseason(send, key, season)
        send("seasonEnd")
        jobs = send("retention")
        if not jobs.get("phase"):
            send("job", key=jobs["rows"][0]["key"])
        send("freeAgency")
    return directory / (key + ".career")


def decisions(executable, directory, source, offers, withdrawn=False):
    directory.mkdir()
    career = directory / source.name
    shutil.copyfile(source, career)
    with engine(executable, directory) as send:
        send("load", key=career.stem)
        for player, annual, guarantee in offers:
            terms = dict(key=str(player), option="Even", annual=annual, years=1, guaranteed=guarantee)
            assert send("previewTerms", **terms)["offerCheck"]["canSubmit"]
            send("offer", screen="Free agents", **terms)
            if withdrawn:
                send("withdraw", screen="Pending offers", key=str(player))
        send("resolve")
        send("load", key=career.stem)
        results = send("view", screen="Bidding results")
    state = read_career(career, include_history=False)
    contracts = {pid: (record["club"], record["terms"]) for pid, record in state["market"]["signings"].items()
                 if record["year"] == state["year"] and record["week"] == state["week"]}
    return contracts, {int(row["key"]): row for row in results["rows"]}


def test(candidate, original, directory):
    for year, target, second, expected_club in [(2028, 408, 308, "Piedmont Copperwings"),
                                                 (2029, 410, 411, "Lake City Herons")]:
        source = opening(original, directory / f"spring-{year}", year)
        minimum = [(target, 750, 0)]
        quiet, rows = decisions(candidate, directory / f"quiet-{year}", source, [])
        assert expected_club in rows[target]["cells"][2]
        for label, offers, withdrawn in [
            ("withdrawn", minimum, True), ("minimum", minimum, False),
            ("slightly-higher", [(target, 800, 0)], False), ("two-minimums", minimum + [(second, 750, 0)], False),
        ]:
            observed, results = decisions(candidate, directory / f"{label}-{year}", source, offers, withdrawn)
            assert observed == quiet, (year, label, sorted(k for k in set(observed) | set(quiet) if observed.get(k) != quiet.get(k)))
            if not withdrawn:
                assert "Signed elsewhere" in results[target]["cells"][2]
        if original != candidate:
            prior, _ = decisions(original, directory / f"old-{year}", source, minimum)
            different = sum(quiet.get(k) != prior.get(k) for k in quiet.keys() | prior.keys())
            print(year, "original contracts changed by the rejected minimum", different)
            assert different == {2028: 12, 2029: 7}[year]
        if year == 2028:
            offer = [(408, 21_274, 21_274)]
            bought, results = decisions(candidate, directory / "winning-offer", source, offer)
            assert "Signed with your club" in results[408]["cells"][2]
            assert bought["408"][1]["salaries"] == [21_274] and bought != quiet
            if original != candidate:
                previous, _ = decisions(original, directory / "old-winning-offer", source, offer)
                assert previous == bought
        print(year, "rejected proposals preserved every winning club and contract")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("engine", type=Path)
    parser.add_argument("--source-engine", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as temporary:
        test(args.engine.resolve(), (args.source_engine or args.engine).resolve(), Path(temporary))
