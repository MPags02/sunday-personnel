"""Exercise optional Windows coaching history on a real spring file and an optional GM departure."""
from argparse import ArgumentParser
from pathlib import Path
import runpy
import shutil
from tempfile import TemporaryDirectory

helpers = runpy.run_path(str(Path(__file__).with_name("test-offer-comparison.py")))
engine, read = helpers["engine"], helpers["read_career"]


def check_years(exe, save, folder, enter_retention):
    folder.mkdir()
    career = folder / save.name
    shutil.copyfile(save, career)
    with engine(exe, folder) as send:
        page = send("load", key=career.stem)
        if enter_retention:
            page = send("retention")
        state = read(career, include_history=False)
        if state.get("userClub") is None:
            send("job", key=page["rows"][0]["key"])
    state = read(career, include_history=False)
    jobs = state["staffOffice"]["appointments"]
    years = sorted({job["year"] for job in jobs}, reverse=True)
    assert years
    with engine(exe, folder) as send:
        send("load", key=career.stem)
        history = send("view", screen="History")
        assert any(a.get("option") == "History/Coaches" for a in history["actions"])
        latest = send("view", screen="History/Coaches")
        assert latest["subtitle"].startswith(f"{years[0]} season file")
        for index, year in enumerate(years):
            path = f"History/Coaches/{year}"
            if year in {season["year"] for season in state["history"]}:
                season = send("view", screen=f"History/{year}")
                assert any(a.get("option") == path for a in season["actions"])
            report = send("view", screen=path)
            expected = [job for job in reversed(jobs) if job["year"] == year]
            assert len(report["rows"]) == len(expected)
            for entry, job in zip(report["rows"], expected):
                title = "Acting " + job["role"].lower() if job.get("acting") else job["role"]
                assert entry["cells"] == [job["name"], title, state["clubs"][job["club"]]["name"]]
                source = job.get("previousClub")
                if source is not None and source != job["club"]:
                    assert f"Joined from {state['clubs'][source]['name']}" in entry["detail"]
                assert not entry.get("actions")
            if index + 1 < len(years):
                assert any(a.get("option") == f"History/Coaches/{years[index + 1]}" for a in report["actions"])
        print(len(jobs), "appointments,", len(years), "season files;", sum(bool(j.get("acting")) for j in jobs), "acting")
    if enter_retention:
        assert any(j.get("acting") for j in jobs)
    assert read(career, include_history=False)["staffOffice"]["appointments"] == jobs


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("spring", type=Path)
    parser.add_argument("--departure-review", type=Path)
    parser.add_argument("--no-moves", type=Path)
    args = parser.parse_args()
    with TemporaryDirectory() as directory:
        root = Path(directory)
        fresh = root / "fresh"
        fresh.mkdir()
        with engine(args.engine, fresh) as send:
            opening = send("new", seed=88367)
            send("job", key=opening["rows"][0]["key"])
            history = send("view", screen="History")
            file = fresh / (opening["careerID"] + ".career")
            appointments = read(file, include_history=False)["staffOffice"].get("appointments", [])
            assert any(a.get("option") == "History/Coaches" for a in history["actions"]) == bool(appointments)
        if args.no_moves:
            older = root / "earlier"
            older.mkdir()
            file = Path(shutil.copy2(args.no_moves, older))
            with engine(args.engine, older) as send:
                send("load", key=file.stem)
                assert not read(file, include_history=False)["staffOffice"].get("appointments")
                assert not any(a.get("option") == "History/Coaches" for a in send("view", screen="History")["actions"])
                assert not send("view", screen="History/Coaches")["rows"]
        check_years(args.engine, args.spring, root / "hiring", False)
        if args.departure_review:
            check_years(args.engine, args.departure_review, root / "departure", True)
