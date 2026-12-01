"""Compare the cutdown evidence against the recorded punt and the receiving team's next snap."""
import argparse
import json
from pathlib import Path
import shutil
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from replay_tight_end_careers import read_career, session


def cutdown(engine, case):
    saved = case / "before-cuts.career"
    career = read_career(saved, include_history=False)["id"]
    with tempfile.TemporaryDirectory(dir=case) as tmp:
        dest = Path(tmp)
        shutil.copyfile(saved, dest / (career + ".career"))
        with session(engine, dest, career) as send:
            return {r["key"]: r for r in send("view", screen="Cutdown")["rows"]}


def verify(original, candidate, case):
    raw = json.loads((case / "games.json").read_text(encoding="utf8"))
    old, new = cutdown(original, case), cutdown(candidate, case)
    assert old.keys() == new.keys()
    match = []
    for key, row in old.items():
        assert row["cells"] == new[key]["cells"]
        plays = []
        for game, box in enumerate(raw, 1):
            events = box["events"]
            for idx, event in enumerate(events):
                downed = event.get("puntChart", {}).get("bounce", {}).get("downedBy")
                if str(downed) == key:
                    following = events[idx + 1]
                    assert event["kind"] == "punt" and following["down"] == 1
                    assert following["offenseID"] != event["offenseID"]
                    plays.append([game, event["quarter"], event["seconds"], following["spot"]])
        if not plays:
            assert old[key]["detail"] == new[key]["detail"]
            continue
        count = sum(b["players"].get(key, {}).get("puntsDowned", 0) for b in raw)
        assert count == len(plays)
        phrase = f"{count} {'punt' if count == 1 else 'punts'} downed in coverage"
        assert phrase not in row["detail"] and new[key]["detail"].count(phrase) == 1
        assert new[key]["detail"].replace(" · " + phrase, "") == row["detail"]
        match.append({"player": row["cells"][0], "position": row["cells"][1],
                      "fact": phrase, "exhibitionQuarterClockAndNextSpot": plays})
    print(case.parent.name, json.dumps(match, ensure_ascii=False), flush=True)
    return len(match)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("original", type=Path)
    cli.add_argument("candidate", type=Path)
    cli.add_argument("leagues", type=Path)
    args = cli.parse_args()
    assert sum(verify(args.original.resolve(), args.candidate.resolve(), args.leagues / str(seed) / "challenge")
               for seed in (90581, 90588)) == 3
