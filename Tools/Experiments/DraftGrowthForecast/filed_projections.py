"""Test two-year projections made from real draft-night scouting visits."""

import argparse
import json
import shutil
from collections import defaultdict
from pathlib import Path
from statistics import mean, median, quantiles
from tempfile import TemporaryDirectory

from compare import FAMILIES, HELD_OUT, SKILLS, TRAIN, change, cohort, groups
from record import engine


def public_targets(board):
    """Choose the first player in each public position family and draft-rank band."""
    targets = {}
    for row in board["rows"]:
        report = row.get("scouting")
        if not report or report["position"] in ("K", "P") or not report.get("rank"):
            continue
        rank = report["rank"]
        if rank > 224:
            continue
        end = next(boundary for boundary in (64, 128, 224) if rank <= boundary)
        key = FAMILIES[report["position"]], end
        if key not in targets or rank < targets[key][0]:
            targets[key] = (rank, row["key"])
    return [key for _, key in sorted(targets.values())]


def player_row(board, key):
    return next(row for row in board["rows"] if row["key"] == key)


def measure(executable, seed_dir, output):
    original, = (seed_dir / "predraft").glob("*.career")
    with TemporaryDirectory() as temp:
        saves = Path(temp)
        shutil.copyfile(original, saves / original.name)
        with engine(executable, saves) as send:
            send("load", key=original.stem)
            targets = public_targets(send("view", screen="Scouting"))

    samples = []
    for key in targets:
        with TemporaryDirectory() as temp:
            saves = Path(temp)
            shutil.copyfile(original, saves / original.name)
            with engine(executable, saves) as send:
                send("load", key=original.stem)
                selected = player_row(send("view", screen="Scouting"), key)
                report = selected["scouting"]
                role = next(r["name"] for r in report["roles"] if r["teamRole"])
                for action in ("film", "workout"):
                    choices = [a for a in selected["actions"] if a["code"] == action]
                    if action == "film":
                        choices = [a for a in choices if a.get("option") == role]
                    assert choices, (original, key, action, role)
                    fields = {"option": role} if action == "film" else {}
                    selected = player_row(send(action, screen="Scouting", key=key, **fields), key)
                filed = selected["scouting"]
                assert len(filed["visits"]) >= 2
                samples.append({
                    "name": filed["name"], "position": filed["position"], "age": filed["age"],
                    "publicRank": filed["rank"], "role": role, "ratings": filed["ratings"],
                    "visits": [{"method": v["method"], "source": v["source"]} for v in filed["visits"]],
                })
    output.write_text(json.dumps(samples, indent=2, ensure_ascii=False) + "\n", encoding="utf8")
    print(seed_dir.name, len(samples), "prospects with filed film and workouts", flush=True)


def reference_groups(training):
    comparisons = defaultdict(list)
    for prospect in training:
        for key in groups(prospect, "publicDraftInformation"):
            comparisons[key].append(prospect)
    references = {}
    for key, players in comparisons.items():
        if len(players) < 20:
            continue
        for skill in SKILLS:
            values = [change(p, skill) for p in players]
            bounds = quantiles(values, n=5, method="inclusive")
            references[key, skill] = bounds[0], median(values), bounds[-1]

    return references


def measurements(root, reports, seeds, references):
    notes, details, undrafted = [], [], []
    for seed in seeds:
        selection = json.loads((reports / f"{seed}.json").read_bytes())
        finishing = {(p["name"], p["publicRank"]): p for p in cohort(root, (seed,))[0]}
        for filed in selection:
            player = finishing.get((filed["name"], filed["publicRank"]))
            if player is None:
                undrafted.append({"seed": seed, "name": filed["name"], "rank": filed["publicRank"]})
                continue
            assert (player["position"], player["age"]) == (filed["position"], filed["age"])
            for read in filed["ratings"]:
                if read.get("low") is None or read.get("high") is None:
                    continue
                skill = SKILLS[read["id"]]
                low, high = read["low"], read["high"]
                center = (low + high) / 2
                gained = next(references[key, skill] for key in groups(filed, "publicDraftInformation")
                              if (key, skill) in references)
                after = player["springs"][1]["skills"][skill]
                lower, mid, upper = [min(99, max(0, v + shift)) for v, shift in zip((low, center, high), gained)]
                notes.append({
                    "seed": seed, "skill": skill, "position": filed["position"], "name": filed["name"],
                    "currentMidpointError": abs(after - center), "futureMidpointError": abs(after - mid),
                    "insideCurrent": low <= after <= high, "insideFuture": lower <= after <= upper,
                    "currentWidth": high - low, "futureWidth": upper - lower,
                    "low": low, "high": high, "center": center, "expected": mid,
                    "today": player["entrySkills"][skill], "after": after,
                })
                details.append({"seed": seed, "name": filed["name"], "publicRank": filed["publicRank"],
                                "skill": read["label"], "filed": [low, high], "forecast": [round(lower, 2), round(upper, 2)],
                                "actualSecondSpring": round(after, 2)})

    return notes, details, undrafted


def score(root, reports, destination):
    training, _ = cohort(root, TRAIN)
    notes, details, undrafted = measurements(root, reports, HELD_OUT, reference_groups(training))

    def summary(rows):
        return {"measurements": len(rows), **{
            key: round(mean(r[key] for r in rows), 3)
            for key in ("currentMidpointError", "futureMidpointError", "insideCurrent", "insideFuture", "currentWidth", "futureWidth")
        }}

    result = {
        "players": len({(r["seed"], r["name"]) for r in notes}), "notDraftedOrUnobserved": undrafted,
        "all": summary(notes), "byClass": {s: summary([r for r in notes if r["seed"] == s]) for s in HELD_OUT},
        "bySkill": {k: summary([r for r in notes if r["skill"] == k]) for k in SKILLS if any(r["skill"] == k for r in notes)},
        "individualResults": details,
    }
    destination.write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n", encoding="utf8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_subparsers(dest="mode", required=True)
    recording = modes.add_parser("record")
    recording.add_argument("executable", type=Path)
    recording.add_argument("seed_directory", type=Path)
    recording.add_argument("output", type=Path)
    scoring = modes.add_parser("score")
    scoring.add_argument("root", type=Path)
    scoring.add_argument("reports", type=Path)
    scoring.add_argument("destination", type=Path)
    args = parser.parse_args()
    if args.mode == "record":
        measure(args.executable, args.seed_directory, args.output)
    else:
        score(args.root, args.reports, args.destination)
