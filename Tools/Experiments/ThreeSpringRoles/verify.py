"""Compare the whole league and the former team's actual private spring report on both packages."""

import argparse
import json
from pathlib import Path

from cohort import read_career


def read(folder, arm):
    result = json.loads((folder / (arm + ".json")).read_text(encoding="utf-8"))
    file = next((folder / arm).glob("*.career"))
    career = read_career(file)
    people = {p["id"]: p["skills"] for club in career["clubs"] for p in club["players"]}
    people.update({p["id"]: p["skills"] for p in career["market"]["freeAgents"]})
    retired = {r["athlete"]["id"]: r["athlete"]["skills"] for r in career.get("retirees", [])}
    people.update(retired)
    return result, people, set(retired)


def compare(public, candidate, checkpoint):
    report = {}
    file = read_career(checkpoint, include_history=False)
    instruction = file["seasonInstruction"]
    attendance = instruction["attendance"]
    by_profile = [s["club"] for s in instruction["profiles"]]
    for name, directory in (("public", public), ("candidate", candidate)):
        keep, one, retired = read(directory, "keep")
        cut, two, other_retired = read(directory, "release")
        assert keep["splits"] == cut["splits"] and keep["medical"] == cut["medical"]
        assert keep["status"] == "signed" and cut["status"] == "free"
        assert retired == other_retired
        assert one.keys() == two.keys()
        changed = sorted(pid for pid in one if one[pid] != two[pid])
        assert changed == ([37] if name == "public" else [])
        assert keep["review"]["coach"] == "Xavier Carter"
        assert cut["review"]["coach"] == ("Roman Owusu" if name == "public" else "Xavier Carter")
        assert any("Xavier Carter" in note for note in keep["careerNotes"])
        assert any("Xavier Carter" in note for note in cut["careerNotes"]) == (name == "candidate")
        if name == "candidate":
            assert keep["review"] == cut["review"]
        report[name] = {
            "people": len(one),
            "lateReleaseChangedSkills": changed,
            "retirementsChanged": 0,
            "keep": {k: keep[k] for k in ("skills", "review", "screen")},
            "release": {k: cut[k] for k in ("skills", "review", "screen")},
        }
    reference = read(public, "keep")[1]
    trial = read(candidate, "keep")[1]
    assert reference.keys() == trial.keys()
    changed = sorted(pid for pid in trial if reference[pid] != trial[pid])

    def teaching_clubs(pid):
        return sorted({by_profile[int(profile)] for profile in attendance.get(str(pid), {})})

    assert all(len(teaching_clubs(pid)) > 1 for pid in changed)
    assert 37 in changed
    report["productionComparison"] = {
        "sameSizeLeague": len(trial),
        "changedSkills": len(changed),
        "changesOutsidePlayersWithMultipleTeachingClubs": 0,
        "changed": [{"player": pid, "teachingClubs": teaching_clubs(pid)} for pid in changed],
    }
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("public", "candidate", "checkpoint", "output"):
        parser.add_argument(name, type=Path)
    args = parser.parse_args()
    args.output.write_text(
        json.dumps(compare(args.public, args.candidate, args.checkpoint), indent=2), encoding="utf-8"
    )
