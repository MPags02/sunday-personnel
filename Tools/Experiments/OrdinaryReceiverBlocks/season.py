"""Sign a fresh Windows job and reopen ordinary running-play film from both participants' boxes."""
import argparse
import json
import runpy
import sys
from pathlib import Path

root = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(root / "Tools"))
from audit_simulation import read_career

engine = runpy.run_path(str(root / "Windows/test-spring-bid-order.py"))["engine"]


def season(exe, folder, seed):
    folder.mkdir(parents=True)
    games, checks, wr_named = set(), 0, 0
    samples = []
    with engine(exe.resolve(), folder.resolve()) as send:
        offers = send("new", seed=seed)
        key = offers["careerID"]
        send("job", key=offers["rows"][0]["key"])
        for week in range(1, 19):
            send("week")
            career = read_career(folder / (key + ".career"), include_history=False)
            book = career.get("latestGame", {})
            scheduled = book.get("playedFixture", {}).get("scheduled", {})
            if scheduled.get("week") != week or scheduled["fixture"] in games:
                continue
            games.add(scheduled["fixture"])
            people = {p["id"]: p for t in career["clubs"] for p in t["players"]}
            by_team = {t["id"]: t["name"] for t in career["clubs"]}
            film = {r["key"]: r for r in send("view", screen="Film")["rows"]}
            for p in book["events"]:
                run = p.get("runRead", {})
                if (p["kind"] != "run" or p.get("readOption") or p.get("sneak")
                    or p.get("receiverMotion") or not run
                    or people[p["carrierID"]]["position"] != "RB"):
                    continue
                who = run.get("firstContact", {}).get("defenderID")
                slots = [i for i in (7, 8) if p["defensiveUnit"][i] == who]
                if not slots:
                    continue
                wide = p["offensiveUnit"][slots[0]]
                if people[wide]["position"] != "WR" or people[who]["position"] != "CB":
                    continue
                row = film[str(p["id"])]
                receiver, corner = people[wide]["name"], people[who]["name"]
                checks += 1
                fact_text = "\n".join(row["cells"] + [row.get("detail", "")] + row.get("snapChart", []))
                wr_named += receiver in fact_text
                if len(samples) < 6:
                    offense = p["offenseID"]
                    defense = book["awayID"] if offense == book["homeID"] else book["homeID"]
                    receiver_box = send("view", screen=f"Box/{offense}/player/{wide}")
                    corner_box = send("view", screen=f"Box/{defense}/player/{who}")
                    for box in (receiver_box, corner_box):
                        assert str(p["id"]) in {r["key"] for r in box["rows"]}
                    samples.append(dict(week=week, play=p["id"], clock=p["seconds"], quarter=p["quarter"],
                                        offense=by_team[offense], defense=by_team[defense],
                                        back=people[p["carrierID"]]["name"], receiver=receiver, corner=corner,
                                        gain=p["yards"], track=run.get("fitTrack"), film=fact_text,
                                        receiver_snap=next(r.get("snapChart", []) for r in receiver_box["rows"] if r["key"] == str(p["id"]))))
        assert len(games) == 17
        send("load", key=key)
    return dict(seed=seed, games=len(games), aligned_corner_contacts=checks, receiver_named_in_film=wr_named, samples=samples)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("fresh", type=Path)
    parser.add_argument("seed", type=int)
    args = parser.parse_args()
    print(json.dumps(season(args.engine, args.fresh, args.seed), indent=2))
