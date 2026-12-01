"""Export the four real opening-day participants for the controlled two-opponent comparison."""
import argparse
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[3]))
from replay_tight_end_careers import read_career, save_json

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("career_directory", type=Path, help="Output of replay_interior_run_scouting.py")
parser.add_argument("output", type=Path)
args = parser.parse_args()
base = read_career(args.career_directory / "draft-Ross" / "opening-day.career", include_history=False)
players = []
for arm, player_id in [("draft-Ross", 3027155), ("draft-Lewis", 3027087), ("retain", 1935), ("sign", 332)]:
    game = read_career(args.career_directory / arm / "opening-day.career", include_history=False)
    team = game["clubs"][game["userClub"]]
    players.append(next(p for p in team["players"] if p["id"] == player_id))
save_json(args.output, {"opponents": [base["clubs"][i] for i in (18, 16)],
                        "defense": base["clubs"][base["userClub"]], "players": players})
