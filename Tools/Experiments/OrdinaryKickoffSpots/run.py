"""Play fixed NFL-style seasons and replay each fixture at three ordinary kick spots."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import runpy
import json
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
SEEDS = [118307, 118313, 118321, 118327, 118337, 118341, 5737, 33809, 61522, 274150, 963843, 4135761]


def windows_scores(engine_path, seed, output):
    protocol = runpy.run_path(str(REPO / "Windows/test-offer-comparison.py"))
    with tempfile.TemporaryDirectory() as temporary:
        saves = Path(temporary)
        with protocol["engine"](engine_path, saves) as send:
            jobs = send("new", seed=seed)
            send("job", key=jobs["rows"][0]["key"])
            for _ in range(18):
                send("week")
            send("load", key=jobs["careerID"])
        state = protocol["read_career"](saves / (jobs["careerID"] + ".career"), include_history=False)
    scores = [
        {
            "fixture": book["fixture"], "week": book["week"],
            "home": book["home"], "away": book["away"],
            "homePts": book["homePoints"], "awayPts": book["awayPoints"],
        }
        for book in state["leagueGameStats"] if book["year"] == state["year"]
    ]
    assert len(scores) == 272
    (output / f"ordinary-Windows-{seed}-official-scores.json").write_text(json.dumps(scores), encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--seeds", type=int, nargs="+", default=SEEDS)
    parser.add_argument("--jobs", type=int, default=3)
    parser.add_argument("--windows-engine", type=Path)
    parser.add_argument("--driver", type=Path, help="Reuse a compiled copy of season.swift from this revision")
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(exist_ok=True, parents=True)
    if args.windows_engine:
        windows_scores(args.windows_engine.resolve(), args.seeds[0], output)
    with tempfile.TemporaryDirectory(dir=output) as temporary:
        target = Path(temporary)
        if args.driver:
            driver = args.driver.resolve()
        else:
            swift = (HERE / "season.swift").read_text(encoding="utf-8").replace("@testable import PersonnelCore", "")
            main_file = target / "main.swift"
            main_file.write_text(swift, encoding="utf-8")
            driver = target / ("field-positions.exe" if sys.platform == "win32" else "field-positions")
            sources = sorted((REPO / "Sources/PersonnelCore").rglob("*.swift"))
            response = target / "inputs.rsp"
            response.write_text("\n".join(f'"{s.as_posix()}"' for s in [*sources, main_file]), encoding="utf-8")
            subprocess.run(["swiftc", "-O", "-whole-module-optimization", "@" + str(response), "-o", driver], check=True)

        def play(seed):
            subprocess.run([driver, str(seed), output / f"matched-season-{seed}.json"], check=True)

        with ThreadPoolExecutor(max_workers=args.jobs) as pool:
            list(pool.map(play, args.seeds))
    subprocess.run([sys.executable, "-B", HERE / "summarize.py", output], check=True)


if __name__ == "__main__":
    main()

