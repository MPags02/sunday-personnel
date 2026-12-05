"""Identify opening cost from full and deliberately reduced throwaway copies of one vault save."""

import json
import plistlib
from pathlib import Path
import subprocess
import sys
import tempfile

save, probe = map(Path, sys.argv[1:])
source = plistlib.loads(save.read_bytes())
assert source["version"] == 3
dynasty = source["dynasty"]
vault = plistlib.loads(dynasty["vault"])

vault_groups = {
    "without-game-film": ("film", "playoffBooks"),
    "without-league-game-logs": ("leagueGames",),
    "without-transaction-logs": ("transactions",),
    "without-injury-history": ("injuries",),
    "without-retirees-and-prospects": ("retirees", "draftClasses"),
}

def variants():
    yield "full", dynasty
    for name, keys in vault_groups.items():
        reduced = dict(vault)
        for key in keys:
            assert vault[key], (name, key)
            reduced[key] = type(vault[key])()
        yield name, {**dynasty, "vault": plistlib.dumps(reduced, fmt=plistlib.FMT_BINARY)}
    empty = plistlib.dumps({}, fmt=plistlib.FMT_BINARY)
    assert dynasty["players"] > 2_000
    yield "without-player-history-pages", {**dynasty, "pages": [empty] * len(dynasty["pages"]), "players": 0}

with tempfile.TemporaryDirectory(prefix="analysis-", dir=save.parent.parent) as scratch:
    folder = Path(scratch)
    for name, copy in variants():
        replay = folder / save.name
        if name == "full":
            payload = save.read_bytes()
        else:
            payload = plistlib.dumps({**source, "dynasty": copy}, fmt=plistlib.FMT_BINARY)
        replay.write_bytes(payload)
        for sample in range(1, 3):
            result = subprocess.check_output([str(probe), "open", str(folder)], text=True)
            row = json.loads(result)
            print(json.dumps(dict(row, variant=name, sample=sample, bytes=len(payload)), sort_keys=True), flush=True)
