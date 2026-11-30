"""Count fumbles on named designed rushes by the ball carrier's position and whether the snap was aborted."""
import argparse
from collections import Counter, defaultdict
import csv
import gzip
import io
import json
from pathlib import Path

from compare_nfl_contact_fumbles import RELEASE, flagged, named, opportunity
from compare_nfl_strip_sack_recoverers import stream


def classify(play, roster):
    kind = opportunity(play)
    if not kind or kind[0] != "designed_run":
        return None
    carrier = kind[1]
    counts = Counter(carries=1)
    if flagged(play, "fumble") and play["fumbled_1_player_id"] == carrier and play["fumbled_1_team"] == play["posteam"]:
        counts["first_fumbles"] += 1
        if named(play["forced_fumble_player_1_player_id"]):
            counts["named_forcing_defender"] += 1
        if flagged(play, "fumble_not_forced"):
            counts["explicitly_unforced"] += 1
        if flagged(play, "fumble_out_of_bounds"):
            counts["out_of_bounds"] += 1
        team = play["fumble_recovery_1_team"]
        recoverer = play["fumble_recovery_1_player_id"]
        side = "own" if team == play["posteam"] else "opponent" if team == play["defteam"] else "unknown"
        counts[f"recovering_team/{side}"] += 1
        if named(recoverer):
            counts[f"first_recoverer/{side}/{roster.get(recoverer) or 'unknown'}"] += 1
            if recoverer == carrier:
                counts["carrier_recovered"] += 1
            if recoverer == play["forced_fumble_player_1_player_id"]:
                counts["forcer_recovered"] += 1
    return roster.get(carrier) or "unknown", "aborted" if flagged(play, "aborted_play") else "ordinary", counts


def benchmark(directory=None):
    output = defaultdict(lambda: defaultdict(Counter))
    for year in range(2021, 2026):
        roster_release = "https://github.com/nflverse/nflverse-data/releases/download/rosters"
        with stream(directory, f"roster_{year}.csv", roster_release) as raw, io.TextIOWrapper(raw, encoding="utf-8-sig") as text:
            roster = {p["gsis_id"]: p["position"] for p in csv.DictReader(text) if named(p["gsis_id"])}
        with stream(directory, f"play_by_play_{year}.csv.gz", RELEASE) as raw, gzip.GzipFile(fileobj=raw) as gz, io.TextIOWrapper(gz, encoding="utf-8-sig") as text:
            reader = csv.DictReader(text)
            if "aborted_play" not in reader.fieldnames:
                raise ValueError(f"Missing aborted_play in {year}")
            for play in reader:
                result = classify(play, roster)
                if result is None:
                    continue
                carrier, snap, counts = result
                for seasons in ("all", "2021–23" if year <= 2023 else "2024–25"):
                    for group in ("all", snap, snap + "/" + carrier):
                        output[seasons][group].update(counts)
    return output


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data-dir", type=Path, help="Local nflverse play_by_play_YYYY.csv.gz and roster_YYYY.csv files")
    print(json.dumps(benchmark(parser.parse_args().data_dir), indent=2, sort_keys=True))
