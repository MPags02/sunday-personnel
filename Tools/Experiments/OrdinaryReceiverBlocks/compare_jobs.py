"""Compare official gamebooks and reopened league records; reopen a pre-chart game in two Windows engines."""
import argparse
import json
from pathlib import Path
import shutil
import tempfile

from reconcile import engine, read_career


def original_film(exe, save, folder):
    folder.mkdir()
    shutil.copyfile(save, folder / save.name)
    with engine(exe.resolve(), folder.resolve()) as send:
        send("load", key=save.stem)
        return send("view", screen="Film")["rows"]


def check(old_log, trial_log, old_engine, trial_engine, old_save):
    old, trial = (json.loads(p.read_bytes()) for p in (old_log, trial_log))
    assert old["games"] == trial["games"] and old["reopened"] == trial["reopened"]
    assert not old["blocks"] and trial["blocks"]
    with tempfile.TemporaryDirectory() as tmp:
        a, b = (original_film(exe, old_save, Path(tmp) / folder)
                for exe, folder in ((old_engine, "old"), (trial_engine, "new")))
        assert a == b
    c = read_career(old_save, include_history=False)
    print(json.dumps(dict(seed=old["seed"], games=len(old["games"]),
                          player_game_lines=sum(x["player_lines"] for x in old["games"]),
                          players=len(c["statistics"]), club_boxes=len(c["teamStatistics"]),
                          identical_old_film_rows=len(a), added_facts=len(trial["blocks"])), indent=2))


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    for field in ("old_log", "trial_log", "old_engine", "trial_engine", "old_save"):
        cli.add_argument(field, type=Path)
    check(**vars(cli.parse_args()))
