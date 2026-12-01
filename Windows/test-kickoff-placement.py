"""Reopen an ordinary Windows season and check the actual kickoff film and next series.

python -B Windows/test-kickoff-placement.py path/to/PersonnelEngine.exe
Use --source-engine older/PersonnelEngine.exe to check untouched archived film as well.
"""
import argparse
from pathlib import Path
import runpy
from tempfile import TemporaryDirectory

support = runpy.run_path(str(Path(__file__).with_name("test-offer-comparison.py")))
engine = support["engine"]
read_career = support["read_career"]


def start(send, seed):
    jobs = send("new", seed=seed)
    send("job", key=jobs["rows"][0]["key"])
    return jobs["careerID"]


def check_season(executable, directory):
    directory.mkdir()
    counts = {}
    seen_weeks = set()
    with engine(executable, directory) as send:
        identifier = start(send, 118307)
        for week in range(1, 19):
            send("week")
            send("load", key=identifier)
            career = read_career(directory / (identifier + ".career"), include_history=False)
            game = career["latestGame"]
            if game["playedFixture"]["scheduled"]["week"] != week:
                continue
            seen_weeks.add(week)
            rows = {row["key"]: row for row in send("view", screen="Film")["rows"]}
            events = game["events"]
            for index, play in enumerate(events):
                if play["kind"] != "kickoff" or play.get("onside") or play.get("safetyKick"):
                    continue
                chart = play["kickoffPlacement"]
                assert chart["kickerID"] in play["defensiveUnit"]
                row = rows[str(play["id"])]
                assert "Kicker:" in row["detail"], row
                assert any(entry.startswith("Kick call:") for entry in row["snapChart"]), row
                finish = chart["finish"]
                counts[finish] = counts.get(finish, 0) + 1
                if finish == "returned":
                    assert play["returnerID"] in play["offensiveUnit"]
                    assert "Returner:" in row["detail"]
                    next_spot = chart["fieldedAt"] + play["returnYards"]
                else:
                    assert "returnerID" not in play and "returnYards" not in play
                    next_spot = {"deepTouchback": 35, "bouncedTouchback": 20,
                                 "sideline": 40, "shortOfZone": 40}[finish]
                    assert str(next_spot) in row["cells"][2]
                if play["points"] or index + 1 == len(events):
                    continue
                following = events[index + 1]
                if following["kind"] != "kickoff" and following["offenseID"] == play["offenseID"]:
                    assert following["spot"] == next_spot, (week, play, following)
    assert len(seen_weeks) == 17, seen_weeks
    assert {"returned", "deepTouchback", "bouncedTouchback"}.issubset(counts), counts
    print(f"{len(seen_weeks)} reopened gamebooks, {sum(counts.values())} kicks", counts)


def check_legacy(original, candidate, directory):
    directory.mkdir()
    with engine(original, directory) as send:
        identifier = start(send, 55143)
        send("week")
        before = send("view", screen="Film")["rows"]
    with engine(candidate, directory) as send:
        send("load", key=identifier)
        after = send("view", screen="Film")["rows"]
        assert before == after
        path = directory / (identifier + ".career")
        game = read_career(path, include_history=False)["latestGame"]
        kicks = [play for play in game["events"] if play["kind"] == "kickoff"]
        assert kicks and all("kickoffPlacement" not in kick for kick in kicks)
        for _ in range(2):
            send("week")
            send("load", key=identifier)
            game = read_career(path, include_history=False)["latestGame"]
            if any(play.get("kickoffPlacement") for play in game["events"]):
                break
        else:
            raise AssertionError("The resumed career played no new charted kickoff")
    print(f"{len(before)} historical film rows preserved, including {len(kicks)} kickoffs")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("--source-engine", type=Path)
    args = parser.parse_args()
    with TemporaryDirectory() as files:
        check_season(args.engine, Path(files) / "current")
        if args.source_engine:
            check_legacy(args.source_engine, args.engine, Path(files) / "earlier")
