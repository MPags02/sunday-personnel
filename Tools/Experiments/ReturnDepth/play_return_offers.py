"""Open the two saved markets, ask the same price, and settle each through the Windows game."""
import argparse
from pathlib import Path
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import read_career, save_json, session


def replay(engine, pair, destination, player_id, annual):
    destination.mkdir(parents=True, exist_ok=False)
    for arm in ("actual", "paired"):
        folder = destination / arm
        folder.mkdir()
        seed = next((pair / arm).glob("*.career"))
        save = folder / seed.name
        shutil.copyfile(seed, save)
        with session(engine, folder, seed.stem) as send:
            page = send("view", screen="Free agents")
            row = next(row for row in page["rows"] if row["key"] == str(player_id))
            card = {k: row[k] for k in ("cells", "reports")}
            if annual:
                send("offer", screen="Free agents", key=str(player_id), years=2, annual=annual,
                     guaranteed=min(2 * annual, 2400), option="Even")
            for _ in range(6):
                send("resolve")
        with session(engine, folder, seed.stem) as send:
            send("view", screen="Free agents")
        ending = read_career(save, include_history=False)
        ledger = ending["market"]
        signing = ledger.get("signings", {}).get(str(player_id))
        result = {"arm": arm, "card": card, "signing": signing}
        if signing:
            result["signedClub"] = ending["clubs"][signing["club"]]["name"]
        print(arm, card["cells"], "signed", result.get("signedClub"), signing)
        save_json(folder / "return-offer.json", result)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("pair", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--player", type=int, default=1510)
    parser.add_argument("--annual", type=int, default=1650, help="salary in thousands, or zero for rival bids only")
    args = parser.parse_args()
    replay(args.engine.resolve(), args.pair.resolve(), args.output.resolve(), args.player, args.annual)
