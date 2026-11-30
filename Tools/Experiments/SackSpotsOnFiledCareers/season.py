"""Play an ordinary GM season in an empty destination without touching another save."""
import argparse
import json
from pathlib import Path
import shutil

from reopen import engine, read_career


def run(args):
    folder = args.directory.resolve()
    folder.mkdir(parents=True, exist_ok=False)
    with engine(args.engine, folder) as send:
        if args.career:
            initial = read_career(args.career, include_history=False)
            assert initial["week"] == 1
            key = initial["id"]
            save = folder/(key+".career")
            shutil.copyfile(args.career, save)
            send("load", key=key)
        else:
            jobs = send("new", seed=args.seed)
            key = jobs["careerID"]
            send("job", key=jobs["rows"][0]["key"])
            save = folder/(key+".career")
        games = []
        for week in range(1,19):
            send("week")
            state = read_career(save, include_history=False)
            book = state.get("latestGame") or {}
            fixture = (book.get("playedFixture") or {}).get("scheduled") or {}
            if fixture.get("week") == week:
                games.append(dict(week=week, game=book))
        assert len(games) == 17 and state["week"] == 19
        (folder/"books.json").write_text(json.dumps(games), encoding="utf8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("directory", type=Path)
    start = parser.add_mutually_exclusive_group(required=True)
    start.add_argument("--career", type=Path)
    start.add_argument("--seed", type=int)
    run(parser.parse_args())
