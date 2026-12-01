"""Follow a scouted player from a real draft pick to his reopened original college file."""
import argparse
import json
from pathlib import Path
import shutil
import sys
from tempfile import TemporaryDirectory

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import choose, pickable, read_career, session

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("engine", type=Path)
parser.add_argument("draft_day", type=Path)
parser.add_argument("prospect")
parser.add_argument("output", type=Path)
parser.add_argument("--keep-week-one", type=Path, help="Copy the new roster save for a desktop replay.")
args = parser.parse_args()
career = read_career(args.draft_day, include_history=False)["id"]
with TemporaryDirectory() as tmp:
    saves = Path(tmp)
    shutil.copyfile(args.draft_day, saves / (career + ".career"))
    with session(args.engine.resolve(), saves, career) as send:
        picks = send("view", screen="Scouting")
        player = next(r for r in pickable(picks) if r["key"] == args.prospect)
        ratings = player["scouting"]["ratings"]
        assert any(r.get("twoYearChange") for r in ratings)
        picks = send("pick", screen="Scouting", key=args.prospect)
        while picks.get("phase") == "Draft":
            next_pick = choose(pickable(picks), ("CB", "WR", "LB"))
            picks = send("pick", screen="Scouting", key=next_pick["key"])
        cut = send("finishPreseason")
        player_cut = next(p for p in cut["rows"] if p["key"] == args.prospect)
        if player_cut["cells"][2] == "Release":
            send("protect", screen="Cutdown", key=args.prospect)
        send("camp")
        send("next")
    with session(args.engine.resolve(), saves, career) as send:
        roster = send("view", screen="Roster")
        rookie = next(p for p in roster["rows"] if p["key"] == args.prospect)
        notes = rookie["reports"]["draft"]
        on_file = [r for r in ratings if r.get("twoYearChange")]
        def saved_line(r):
            return next((line for line in notes if r["label"] in line and
                         f'{r["low"]}–{r["high"]}' in line), "")
        result = dict(name=player["scouting"]["name"], draftDay=on_file, reopenedOriginalFile=notes,
                      currentRangesRecovered=sum(bool(saved_line(r)) for r in on_file),
                      growthRangesRecovered=sum(r["twoYearChange"] in saved_line(r) for r in on_file))
        args.output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf8")
        print(result["name"],len(on_file),"filed;",result["currentRangesRecovered"],"current and",
              result["growthRangesRecovered"],"growth ranges on the reopened rookie file")
    if args.keep_week_one:
        args.keep_week_one.mkdir()
        shutil.copyfile(saves / (career + ".career"), args.keep_week_one / (career + ".career"))
        shutil.copyfile(saves / (career + ".summary"), args.keep_week_one / (career + ".summary"))
