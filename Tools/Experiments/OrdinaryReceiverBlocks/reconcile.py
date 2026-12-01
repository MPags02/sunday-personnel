"""Digest signed Windows gamebooks and season boxes, with and without optional receiver-block evidence."""
import argparse
import hashlib
import json
from pathlib import Path

from season import engine, read_career


def canonical(value, field=""):
    if isinstance(value, dict):
        return {k: canonical(v, k) for k, v in value.items()}
    if isinstance(value, list):
        if field in ("runs", "locations"):
            assert len(value) % 2 == 0 and len(set(value[::2])) == len(value) // 2
            return {k: canonical(v) for k, v in zip(value[::2], value[1::2])}
        return [canonical(v) for v in value]
    return value


def digest(value):
    return hashlib.sha256(json.dumps(canonical(value), sort_keys=True, separators=(",", ":")).encode()).hexdigest()


def play(exe, saves, seed):
    saves.mkdir(parents=True)
    games, observations = [], []
    with engine(exe, saves.resolve()) as send:
        openings = send("new", seed=seed)
        key = openings["careerID"]
        send("job", key=openings["rows"][0]["key"])
        for week in range(1, 19):
            send("week")
            career = read_career(saves / (key + ".career"), include_history=False)
            book = career.get("latestGame", {})
            fixture = book.get("playedFixture", {}).get("scheduled", {})
            if fixture.get("week") != week:
                continue
            people = {p["id"]: p for c in career["clubs"] for p in c["players"]}
            film = {r["key"]: r for r in send("view", screen="Film")["rows"]}
            for p in book["events"]:
                read = p.get("runRead", {})
                block = read.pop("receiverBlock", None)
                if block is None:
                    continue
                wr, corner = block["receiverID"], block["cornerID"]
                slot = p["offensiveUnit"].index(wr)
                assert slot in (7, 8) and p["defensiveUnit"][slot] == corner
                assert people[wr]["position"] == "WR" and people[corner]["position"] == "CB"
                row = film[str(p["id"])]
                chart = [f for f in row["snapChart"] if f.startswith("Perimeter block:")]
                assert len(chart) == 1 and all(people[i]["name"] in chart[0] for i in (wr, corner))
                assert all("Perimeter block" not in text for text in row["cells"] + [row["detail"]])
                if len(observations) < 4:
                    defense = book["awayID"] if p["offenseID"] == book["homeID"] else book["homeID"]
                    for club, who in ((p["offenseID"], wr), (defense, corner)):
                        box = send("view", screen=f"Box/{club}/player/{who}")
                        line = next(r for r in box["rows"] if r["key"] == str(p["id"]))
                        assert chart[0] in line["snapChart"]
                observations.append(dict(week=week, play=p["id"], phase=p["quarter"], clock=p["seconds"],
                                         result=row["cells"][2], runner=people[p["carrierID"]]["name"],
                                         first=people[read["firstContact"]["defenderID"]]["name"], evidence=chart[0]))
            games.append(dict(week=week, fixture=fixture["fixture"], book=digest(book), player_lines=len(book["players"])))
        send("load", key=key)
        saved = read_career(saves / (key + ".career"), include_history=False)
        season = {k: digest(saved.get(k)) for k in ("schedule", "statistics", "teamStatistics", "random", "injuriesByPlayer")}
        assert len(games) == 17
    return dict(seed=seed, games=games, reopened=season, blocks=observations)


if __name__ == "__main__":
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("engine", type=Path)
    args.add_argument("fresh", type=Path)
    args.add_argument("seed", type=int)
    p = args.parse_args()
    print(json.dumps(play(p.engine.resolve(), p.fresh, p.seed), indent=2))
