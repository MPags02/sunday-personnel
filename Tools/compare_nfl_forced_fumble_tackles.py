"""Find the tackle role recorded for the defender who forced a fumble."""
import argparse
from collections import Counter, defaultdict
import csv
import gzip
import io
import json
from pathlib import Path

from compare_nfl_contact_fumbles import RELEASE, flagged, named, opportunity
from compare_nfl_strip_sack_recoverers import stream


def tackle_role(play):
    result = opportunity(play)
    if result is None or not flagged(play, "fumble") or flagged(play, "aborted_play"):
        return None
    group, carrier = result
    if (play.get("fumbled_1_player_id") != carrier or play.get("fumbled_1_team") != play.get("posteam")
            or named(play.get("fumbled_2_player_id")) or named(play.get("forced_fumble_player_2_player_id"))):
        return None
    player = play.get("forced_fumble_player_1_player_id")
    defense = play.get("defteam")
    if not named(player) or not named(defense) or play.get("forced_fumble_player_1_team") != defense:
        return None
    roles = []
    for prefix, label, slots in (("solo_tackle", "solo", 2), ("tackle_with_assist", "primary_with_help", 2),
                                 ("assist_tackle", "assist", 4)):
        if any(play.get(f"{prefix}_{i}_player_id") == player and play.get(f"{prefix}_{i}_team") == defense
               for i in range(1, slots + 1)):
            roles.append(label)
    return group, (roles[0] if len(roles) == 1 else "multiple_roles" if roles else "unlisted")


def benchmark(directory=None):
    result = defaultdict(lambda: defaultdict(Counter))
    for year in range(2021, 2026):
        name = f"play_by_play_{year}.csv.gz"
        with stream(directory, name, RELEASE) as data, gzip.GzipFile(fileobj=data) as compressed:
            with io.TextIOWrapper(compressed, encoding="utf-8-sig") as text:
                for play in csv.DictReader(text):
                    event = tackle_role(play)
                    if event is None:
                        continue
                    group, role = event
                    for years in ("all_seasons", "2021–23" if year <= 2023 else "2024–25"):
                        result[years][group][role] += 1
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data-dir", type=Path, help="Local seasonal nflverse play-by-play CSV archives")
    print(json.dumps(benchmark(parser.parse_args().data_dir), indent=2, sort_keys=True))
