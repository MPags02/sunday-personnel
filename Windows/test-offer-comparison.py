"""Replay the GM's own offer and the public signing recap in a real spring market.

python Windows/test-offer-comparison.py path/to/PersonnelEngine.exe
Add --source-engine path/to/94d324f/PersonnelEngine.exe for the original fixture.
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
from audit_simulation import read_career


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


def result(executable, directory, source, player, annual, years, guarantee):
    directory.mkdir()
    career = directory / source.name
    shutil.copyfile(source, career)
    with engine(executable, directory) as send:
        send("load", key=career.stem)
        terms = dict(key=str(player), option="Even", annual=annual, years=years, guaranteed=guarantee)
        review = send("previewTerms", **terms)
        assert review["offerCheck"]["canSubmit"]
        send("offer", screen="Free agents", **terms)
        send("resolve")

        def selected():
            return next(row for row in send("view", screen="Bidding results")["rows"] if row["key"] == str(player))

        row = selected()
        send("load", key=career.stem)
        assert selected()["detail"] == row["detail"]
    return row, read_career(career, include_history=False)


def test(candidate, source_engine, directory):
    source = directory / "spring"
    source.mkdir()
    with engine(source_engine, source) as send:
        page = send("new", seed=45173)
        career = source / (page["careerID"] + ".career")
        send("job", key=page["rows"][0]["key"])
        send("seasonEnd")
        send("retention")
        send("freeAgency")
        send("resolve")

    cases = [
        (2111, 5_100, 3, 15_000, "Against your offer · "),
        (2111, 7_800, 2, 13_500, "Against your offer · "),
        (2513, 1_500, 2, 2_800, "Final offers · "),
        (2111, 8_311, 1, 8_311, "Signed with your club"),
        (2111, 750, 1, 0, "Your offer fell short of his terms for this job."),
    ]
    for i, (player, annual, years, guarantee, expected) in enumerate(cases):
        terms = player, annual, years, guarantee
        row, state = result(candidate, directory / f"candidate-{i}", career, *terms)
        assert expected in row["detail"], row
        if i == 0:
            assert "$15.00M guaranteed" in row["detail"]
            assert "guarantee gave this offer" not in row["detail"]
            signing = state["market"]["signings"][str(player)]
            assert signing["terms"]["guaranteed"] == 11_469
            assert "The $11.47M guarantee gave this offer its strongest advantage." in signing["reason"]
        if i == 2:
            assert "Your earlier offer fell short" in row["detail"] and "2 at signing" in row["detail"]
        if source_engine != candidate:
            _, old = result(source_engine, directory / f"original-{i}", career, *terms)
            assert old["clubs"] == state["clubs"] and old["random"] == state["random"]
            assert old["market"]["signings"] == state["market"]["signings"]
            assert old["market"]["contracts"] == state["market"]["contracts"]
        print(row["cells"][0], row["detail"].replace("\n\n", " | "))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("engine", type=Path)
    parser.add_argument("--source-engine", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as temporary:
        test(args.engine.resolve(), (args.source_engine or args.engine).resolve(), Path(temporary))
