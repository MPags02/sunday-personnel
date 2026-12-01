"""Compare original and candidate copies of both normal fourth-round decisions."""
import argparse
import json
from pathlib import Path


def read(path):
    return json.loads(path.read_text(encoding="utf8"))


def verify(original, candidate):
    old, new = (read(folder / "choices.json") for folder in (original, candidate))
    assert old["seed"] == new["seed"] and old["alternatives"] == new["alternatives"]
    rows = []
    for choice, player in enumerate(new["alternatives"]):
        before, after = (read(directory / f"choice-{choice}.json") for directory in (original, candidate))
        for field in ("player", "work", "pickups", "weekly"):
            assert before[field] == after[field], (player, field)
        report = new["reports"][player["id"]]
        role = next(r for r in report["roles"] if r["name"] == "Backfield protection")
        contacts, sets = after["pickups"]["contacts"], after["pickups"]["sets"]
        assert after["rookieRoleCheck"] == [
            "2027 draft · Backfield protection", report["brief"]["takeaway"],
            f"2027 regular season · Contact on {contacts}/{sets} assigned pickups",
        ]
        rows.append({"player": player, "preDraft": report["brief"], "role": role, "career": after["rookieRoleCheck"],
                     "proWork": after["work"], "proProtection": after["pickups"], "verifiedGamebooks": len(after["weekly"])})
    return {"seed": new["seed"], "club": new["club"], "draft": new["clock"], "reconciled": rows}


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    for field in ("original", "candidate", "output"):
        cli.add_argument(field, type=Path)
    args = cli.parse_args()
    args.output.write_text(json.dumps(verify(args.original, args.candidate), ensure_ascii=False, indent=2) + "\n", encoding="utf8")
