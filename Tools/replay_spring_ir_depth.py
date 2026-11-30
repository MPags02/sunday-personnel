"""Compare the same GM's automatic spring roster expansion with a manual IR activation on the review."""
from argparse import ArgumentParser
from pathlib import Path
import hashlib
import json
import shutil

from audit_simulation import read_career
from replay_scouting_choices import session


CASES = (("1502", "QB", 3), ("1521", "OG", 9))


def digest(value):
    wire = json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    return hashlib.sha256(wire).hexdigest()


def archived_lines(history):
    # Swift encodes enum-keyed dictionaries as alternating keys and values.
    # Their wire order may differ between two saves of exactly the same film.
    for seasons in history.values():
        for season in seasons:
            lines = [season.get("line", {}), *season.get("splits", {}).values()]
            for line in lines:
                for container, field in ((line.get("rushUsage", {}), "runs"),
                                         (line.get("film", {}).get("receivingAlignment", {}), "locations")):
                    wire = container.get(field)
                    if isinstance(wire, list):
                        container[field] = dict(zip(wire[::2], wire[1::2], strict=True))
    return history


def measure(engine, saves, case, checkpoint, activate):
    key, position, _ = case
    starting = read_career(checkpoint, include_history=False)
    cid = starting["id"]
    save = saves / (cid + ".career")
    shutil.copyfile(checkpoint, save)
    club = starting["userClub"]
    with session(engine, saves, cid) as send:
        offer = send("view", screen="IR return/" + key)["actions"][0]["title"]
        if activate:
            send("activate", key=key)
        send("retention")
        page = send("view", screen=f"Club/{club}")
    state = read_career(save)
    return {
        "offered_activation": offer, "user_club": state.get("userClub"),
        "depth": [r["cells"][:2] for r in page["rows"] if r["cells"][1].rstrip("0123456789") == position],
        "salaries": state["market"]["contracts"].get(key, {}).get("salaries"),
        "random_state": state["random"]["state"],
        "individuals": digest({str(p["id"]): p for c in state["clubs"] for p in c["players"]}),
        "unsigned_players": digest({str(p["id"]): p for p in state["market"]["freeAgents"]}),
        "contracts": digest(state["market"]["contracts"]),
        "medical": digest(state.get("injuriesByPlayer")),
        "retirements": digest({str(r["athlete"]["id"]):r for r in state.get("retirees", [])}),
        "player_history": digest(archived_lines(state.get("playerHistory", {}))),
    }


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path, help="Windows game on the original calendar")
    parser.add_argument("output", type=Path, help="New folder to store the review checkpoints and findings")
    parser.add_argument("--compare-engine", type=Path, help="Optional second game to read the exact same review")
    args = parser.parse_args()
    if not args.engine.is_file() or args.output.exists() or (args.compare_engine and not args.compare_engine.is_file()):
        parser.error("Provide built engine(s) and a new output folder")
    folder = args.output.resolve()
    folder.mkdir()
    saves = folder / "saves"
    saves.mkdir()
    engines = {"original": args.engine.resolve()}
    if args.compare_engine:
        engines["comparison"] = args.compare_engine.resolve()
    report = {}
    for case in CASES:
        key, position, week = case
        with session(engines["original"], saves) as send:
            jobs = send("new", seed=90652)
            cid = jobs["careerID"]
            send("job", key=jobs["rows"][0]["key"])
            for _ in range(1, week):
                send("week")
            send("ir", key=key)
            send("seasonEnd")
        checkpoint = folder / (position + "-season-review.career")
        shutil.copyfile(saves / (cid + ".career"), checkpoint)
        report[position] = {}
        for name, engine in engines.items():
            report[position][name] = {path:measure(engine, saves, case, checkpoint, path=="manual")
                                      for path in ("automatic", "manual")}
            for path, result in report[position][name].items():
                print(position, name, path, result["depth"], result["salaries"], flush=True)
    (folder / "report.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
