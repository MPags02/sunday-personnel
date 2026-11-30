"""Pack or expand the fictional league rosters used by the protection replay."""
import argparse
import gzip
import json
from pathlib import Path


def representation(value):
    return json.dumps(value, ensure_ascii=False, separators=(",", ":"), sort_keys=True)


def pack(source, target):
    players, lookup, games = [], {}, []
    for path in sorted(source.glob("*-match-*.json")):
        game = json.loads(path.read_bytes())
        assert set(game) == {"seed", "fixture", "week", "home", "away"}
        for team in (game["home"], game["away"]):
            ids = []
            for player in team["players"]:
                key = representation(player)
                if key not in lookup:
                    lookup[key] = len(players)
                    players.append(player)
                ids.append(lookup[key])
            team["players"] = ids
        games.append((path.name, game))
    assert games
    target.write_bytes(gzip.compress(representation({"players": players, "games": games}).encode("utf-8"), mtime=0))


def expand(source, target, calendar_index=0):
    if calendar_index < 0:
        raise ValueError("Calendar index must be nonnegative")
    seed_mask = (calendar_index * 0x379DB8C6AB2F03B5) & ((1 << 64) - 1)
    bundle = json.loads(gzip.decompress(source.read_bytes()))
    target.mkdir(exist_ok=True, parents=True)
    for name, game in bundle["games"]:
        if Path(name).name != name or not name.endswith(".json"):
            raise ValueError("Invalid fixture filename")
        game["seed"] ^= seed_mask
        for team in (game["home"], game["away"]):
            team["players"] = [bundle["players"][i] for i in team["players"]]
        (target / name).write_text(representation(game), encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("pack", "expand"))
    parser.add_argument("source", type=Path)
    parser.add_argument("target", type=Path)
    args = parser.parse_args()
    {"pack": pack, "expand": expand}[args.action](args.source, args.target)
