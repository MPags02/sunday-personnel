"""Reopen a real spring and compare its WR assignment review with the already-filed season."""

import argparse
import json
from pathlib import Path
import shutil

from gm_replay import engine, read_career


def measured(line):
    film = line.get("film") or {}
    duties = film.get("assignments") or {}
    return {
        "first_reads": film.get("firstReads", 0),
        "second_reads": (duties.get("secondRoutes") or {}).get("reads", 0),
        "jet_handoffs": (line.get("rushUsage", {}).get("receiverSweeps") or {}).get(
            "carries", 0
        ),
        "run_blocks": duties.get("blocks", 0),
        "targets": line["targets"],
        "catches": line["catches"],
    }


def observe(binary, folder, seed, existing):
    folder.mkdir(parents=True)
    with engine(binary.resolve(), folder.resolve()) as send:
        if existing:
            save = folder / existing.name
            shutil.copyfile(existing, save)
            send("load", key=save.stem)
        else:
            jobs = send("new", seed=seed)
            save = folder / (jobs["careerID"] + ".career")
            send("job", key=jobs["rows"][0]["key"])
            send("seasonEnd")
        winter = read_career(save)
        winter_folder = folder / "pre-retention"
        winter_folder.mkdir()
        shutil.copyfile(save, winter_folder / save.name)
        people = {
            str(p["id"]): (p, t["id"]) for t in winter["clubs"] for p in t["players"]
        }
        candidates = []
        for player, line in winter["statistics"].items():
            if player not in people or people[player][0]["position"] != "WR":
                continue
            work = measured(line)
            if work["jet_handoffs"] or work["run_blocks"]:
                athlete, club = people[player]
                candidates.append(
                    {
                        "player": player,
                        "name": athlete["name"],
                        "club": club,
                        "age": athlete["age"],
                        **work,
                    }
                )
        candidates.sort(
            key=lambda r: (
                r["first_reads"] + r["second_reads"],
                r["targets"],
                -r["jet_handoffs"],
                r["name"],
            )
        )
        send("retention")
        send("load", key=save.stem)
        after = read_career(save)
        after_players = {str(p["id"]): p for t in after["clubs"] for p in t["players"]}
        after_players.update(
            {str(p["id"]): p for p in (after.get("market") or {}).get("freeAgents", [])}
        )
        clubs = {}
        local = [r for r in candidates if r["club"] == winter["userClub"]]
        rare = [r for r in candidates if r["targets"] == 0]
        carriers = [r for r in candidates if r["jet_handoffs"]]
        witnesses = {
            r["player"]: r for r in candidates[:3] + carriers[:4] + local[:3] + rare
        }
        for player, witness in witnesses.items():
            if witness["club"] not in clubs:
                room = (
                    "Roster"
                    if witness["club"] == after.get("userClub")
                    else "Club/" + str(witness["club"])
                )
                clubs[witness["club"]] = {
                    r["key"]: r for r in send("view", screen=room)["rows"]
                }
            row = clubs[witness["club"]].get(player, {})
            file = next(
                (
                    r
                    for r in after.get("playerHistory", {}).get(player, [])
                    if r["year"] == winter["year"]
                ),
                {},
            )
            witness["reopened"] = (row.get("reports") or {}).get("development") or []
            witness["official_rush"] = file.get("line", {}).get("rushes")
            if player in after_players:
                witness["skill_change"] = {
                    key: round(value - people[player][0]["skills"][key], 6)
                    for key, value in after_players[player]["skills"].items()
                }
        output = {
            "seed": seed,
            "year": winter["year"],
            "managed": winter["userClub"],
            "receivers_with_work": len(candidates),
            "no_routes": sum(
                r["first_reads"] + r["second_reads"] == 0 for r in candidates
            ),
            "no_targets": len(rare),
            "witnesses": list(witnesses.values()),
        }
        (folder / "spring-work.json").write_text(
            json.dumps(output, ensure_ascii=False, indent=2) + "\n", encoding="utf8"
        )
        print(json.dumps(output, ensure_ascii=True))


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("engine", type=Path)
    cli.add_argument("fresh", type=Path)
    cli.add_argument("--seed", type=int, default=91837)
    cli.add_argument("--review-save", type=Path)
    opts = cli.parse_args()
    observe(opts.engine, opts.fresh, opts.seed, opts.review_save)
