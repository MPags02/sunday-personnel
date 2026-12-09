"""Apply the original paired sack-rate reducer to the adjacent published engines."""

from pathlib import Path
from runpy import run_path
import sys


def main(artifacts, previous_reducer):
    comparison = run_path(previous_reducer)
    load = comparison["prior"]["load"]
    before = load(Path(artifacts), "before-rush")
    after = load(Path(artifacts), "after-rush")
    for arm in (before, after):
        if len(arm) != 48 or sum(row["games"] for row in arm.values()) != 13_056:
            raise ValueError("Expected eight complete six-season careers per engine")
    print("# Career sack rates across the published rush update\n")
    print("Eight paired career seeds ran on published revisions \x607b2b0ee4\x60 before the update and "
          "\x6088a531fe\x60 after. The observer reconciles player pass attempts and sacks to every "
          "regular-season gamebook. Each release includes 48 seasons and 13,056 games. The paired "
          "estimates resample careers. Sack rate uses attempts plus sacks, matching the issue's NFL "
          "reference range of 6.6–7.0%.\n")
    comparison["render"](before, after)


if __name__ == "__main__":
    main(*sys.argv[1:])
