"""Open copies of uncharted careers. Reading their existing film and roster must not change either."""

import argparse
import hashlib
import json
from pathlib import Path
import shutil

from gm_replay import engine, read_career


def reopen(binary, original, destination):
    destination.mkdir(parents=True)
    copied = destination / original.name
    shutil.copyfile(original, copied)
    before = hashlib.sha256(copied.read_bytes()).hexdigest()
    state = read_career(copied, include_history=False)
    book = state.get("latestGame") or {}
    plays = book.get("events", [])
    assert all("receiverMotion" not in p for p in plays)
    assert all(
        "receiverSweeps" not in l.get("rushUsage", {})
        for l in state["statistics"].values()
    )
    with engine(binary.resolve(), destination.resolve()) as send:
        send("load", key=copied.stem)
        replies = [send("view", screen="Roster")]
        if plays:
            replies.append(send("view", screen="Film"))
        assert "Jet handoff" not in json.dumps(replies)
    assert hashlib.sha256(copied.read_bytes()).hexdigest() == before
    print(
        json.dumps(
            {
                "year": state["year"],
                "events": len(plays),
                "player_lines": len(state["statistics"]),
                "unchanged_sha256": before,
            }
        )
    )


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("binary", type=Path)
    cli.add_argument("source", type=Path)
    cli.add_argument("new_copy_directory", type=Path)
    args = cli.parse_args()
    reopen(args.binary, args.source, args.new_copy_directory)
