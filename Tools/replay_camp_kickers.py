"""Replay an existing training camp through the native Windows engine with staff and GM cut decisions."""
import argparse
from contextlib import contextmanager
import json
import os
import shutil
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory

from audit_simulation import read_career


@contextmanager
def session(executable, directory, career_id):
    with subprocess.Popen([str(executable)], stdin=subprocess.PIPE, stdout=subprocess.PIPE, encoding="utf8",
                          env={**os.environ, "SUNDAY_PERSONNEL_SAVES": str(directory)},
                          creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0)) as process:
        def send(action, **fields):
            process.stdin.write(json.dumps({"action": action, **fields}) + "\n")
            process.stdin.flush()
            reply = json.loads(process.stdout.readline())
            if reply.get("error"):
                raise ValueError(reply["error"])
            return reply
        try:
            send("load", key=career_id)
            yield send
        finally:
            process.stdin.close()


def replay(engine, checkpoint, protect):
    start = read_career(checkpoint, include_history=False)
    if start["market"]["phase"] != "Training camp":
        raise ValueError("Choose a saved training camp before the 53-man roster is approved.")
    cid = start["id"]
    with TemporaryDirectory() as temporary:
        directory = Path(temporary)
        save = directory / (cid + ".career")
        shutil.copyfile(checkpoint, save)
        with session(engine, directory, cid) as send:
            # An older checkpoint can already contain one or more actual exhibitions.
            page = send("finishPreseason")
            rows = [r for r in page["rows"] if r["card"]["position"] == "K"]
            comparison = {r["key"]: {"decision": r["cells"][2], "evidence": r["detail"]} for r in rows}
            if protect is not None:
                row = next(r for r in rows if r["key"] == str(protect))
                assert any(a["code"] == "protect" for a in row["actions"])
                page = send("protect", key=str(protect), screen="Cutdown")
                assert next(r for r in page["rows"] if r["key"] == str(protect))["cells"][2] == "Protected"
            send("camp")
            send("next")
        with session(engine, directory, cid) as send:
            opening = send("view", screen="Roster")
            retained = [r["key"] for r in opening["rows"] if r["key"] in comparison]
            if protect is not None:
                assert str(protect) in retained
            send("week")
        g = read_career(save, include_history=False)
        for key, row in comparison.items():
            owner = next((c["name"] for c in g["clubs"] if any(str(p["id"]) == key for p in c["players"])), None)
            line = g["statistics"].get(key, {})
            row.update(opened_on_roster=key in retained, week_one_club=owner,
                       field_goals=[line.get("fieldGoals", 0), line.get("fieldGoalAttempts", 0)])
        return comparison


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("camp", type=Path)
    parser.add_argument("--protect", type=int)
    args = parser.parse_args()
    print(json.dumps(replay(args.engine.resolve(), args.camp, args.protect), indent=2, ensure_ascii=False))
