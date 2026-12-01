"""Compare the actual saved draft file against recorded regular-season receiving depth."""

import argparse
import json
from pathlib import Path
import shutil
import tempfile

from replay_tight_end_careers import read_career, session


def rows(engine, saved, career):
    with tempfile.TemporaryDirectory(dir=saved.parent) as tmp:
        folder = Path(tmp)
        shutil.copyfile(saved, folder / (career + ".career"))
        with session(engine, folder, career) as send:
            return {r["key"]: r for r in send("view", screen="Roster")["rows"]}


def check(original, candidate, saved, ids):
    state = read_career(saved, include_history=False)
    before = rows(original, saved, state["id"])
    after = rows(candidate, saved, state["id"])
    for key in ids:
        old, new = before[key], after[key]
        assert old["cells"] == new["cells"]
        orig = old["reports"]["draftOverview"]
        revised = new["reports"]["draftOverview"]
        assert orig[:2] == revised[:2]
        line = state["statistics"][key]
        depth = line.get("film", {}).get("receivingDepth")
        role = state["draftArchive"][key]["selectionProjection"]["role"]
        if role in ("Field stretcher", "Possession receiver"):
            if line["targets"] == 0:
                teams = line.get("specialSnaps")
                if teams == line["snaps"]:
                    assert revised[-1].endswith(
                        f"No offensive snaps · {teams} on special teams"
                    )
                elif teams is None:
                    assert revised[-1].endswith(
                        f"No receiving targets · {line['snaps']} total snaps"
                    )
                else:
                    assert revised[-1].endswith(
                        f"No receiving targets on {line['snaps'] - teams} offensive snaps"
                    )
            else:
                targets = depth["deepTargets"]
                catches = depth["deepCatches"]
                if role == "Possession receiver":
                    targets = depth["targets"] - targets
                    catches = depth["catches"] - catches
                assert (
                    f"{catches} {'catch' if catches == 1 else 'catches'} on {targets} {'target' if targets == 1 else 'targets'}"
                    in revised[-1]
                )
        else:
            assert orig == revised
        print(old["cells"][0], "|", orig[-1], "|", revised[-1], flush=True)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("original", type=Path)
    cli.add_argument("candidate", type=Path)
    cli.add_argument("leagues", type=Path)
    cli.add_argument("--possession", action="store_true")
    args = cli.parse_args()
    for seed in [90615, 90619, 90625]:
        case = args.leagues / str(seed)
        ids = json.loads((case / "class.json").read_text(encoding="utf8"))["drafted"]
        check(
            args.original.resolve(),
            args.candidate.resolve(),
            case / "staff/season-1.career",
            ids,
        )
    if args.possession:
        case = args.leagues / "90625/possession"
        key = json.loads((case / "college.json").read_text(encoding="utf8"))["id"]
        check(
            args.original.resolve(),
            args.candidate.resolve(),
            case / "rookie.career",
            [key],
        )
