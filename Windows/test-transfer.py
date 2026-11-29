"""Exchange a synthetic scouted career with the native iPhone build."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("action", choices=["export", "verify"])
parser.add_argument("engine", type=Path)
parser.add_argument("exchange", type=Path)
args = parser.parse_args()
exchange = args.exchange.resolve()
exchange.mkdir(parents=True, exist_ok=True)
original = exchange / "Windows GM.career"
returned = exchange / "iPhone GM.career"
manifest = exchange / "checkpoint.json"

with tempfile.TemporaryDirectory() as saves, subprocess.Popen(
    [str(args.engine.resolve())], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
    env=dict(os.environ, SUNDAY_PERSONNEL_SAVES=saves), text=True, encoding="utf-8"
) as engine:
    def send(action, **fields):
        engine.stdin.write(json.dumps(dict(action=action, **fields)) + "\n")
        engine.stdin.flush()
        result = json.loads(engine.stdout.readline())
        assert "error" not in result, (action, result)
        return result

    try:
        if args.action == "export":
            page = send("new", seed=431)
            career = page["careerID"]
            send("job", key=page["rows"][0]["key"])
            row = next(r for r in send("view", screen="Scouting")["rows"] if r["scouting"]["position"] == "QB")
            row = next(r for r in send("film", screen="Scouting", key=row["key"], option="Vertical passer")["rows"] if r["key"] == row["key"])
            send("shelf")
            send("export", key=career, option=str(original))
            assert original.read_bytes() == (Path(saves) / (career + ".career")).read_bytes()
            manifest.write_text(json.dumps(dict(career=career, prospect=row["key"], portrait=row["card"]["portrait"],
                                                skills=row["scouting"]["ratings"])), encoding="utf-8")
        else:
            known = json.loads(manifest.read_text(encoding="utf-8"))
            for file in (original, returned):
                preview = send("import", option=str(file))
                assert len(preview["rows"]) == (1 if file == original else 2)
                page = send("installImport")
                assert page["careerID"] == known["career"] and ("Week 1" if file == original else "Week 2") in page["context"]
                assert (Path(saves) / (known["career"] + ".career")).read_bytes() == file.read_bytes()
            row = next(r for r in send("view", screen="Scouting")["rows"] if r["key"] == known["prospect"])
            assert row["card"]["portrait"] == known["portrait"] and row["scouting"]["ratings"] == known["skills"]
            assert "Week 3" in send("week")["context"]
            print("Windows resumed the iPhone checkpoint, retained the quarterback's portrait and individual scouting grades, and reached Week 3.")
    finally:
        engine.stdin.close()
        assert engine.wait(timeout=30) == 0
