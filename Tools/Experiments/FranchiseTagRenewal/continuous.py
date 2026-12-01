"""Play forward from the same retention save without restoring later springs."""
import argparse
import json
from pathlib import Path
import tempfile

from replay import engine, fixture, read, rights_after, play_spring


def follow(executable, seasons, directory):
    active = fixture("pacific-2029", directory)
    with engine(executable, directory) as send:
        page = send("load", key=active.stem)
        for offset in range(seasons):
            if offset:
                page = send("retention")
            before = read(active, include_history=False)
            if not isinstance(before.get("userClub"), int):
                send("job", key=page["rows"][0]["key"])
            send("freeAgency")
            settled = read(active, include_history=False)
            rights = rights_after(before, settled)
            play_spring(send)
            send("load", key=active.stem)
            end = read(active, include_history=False)
            employers = {p["id"]: club["id"] for club in end["clubs"] for p in club["players"]}
            tagged = []
            for player in rights:
                if player["tag"]:
                    pid = player["id"]
                    tagged.append(dict(**player, atYearEnd=employers.get(pid),
                                       snaps=end["statistics"].get(str(pid), {}).get("snaps", 0)))
            print(json.dumps(dict(year=before["year"] + 1, rights=len(rights),
                                  salary=sum(p["annual"] for p in rights), guarantees=sum(p["guaranteed"] for p in rights),
                                  tagged=tagged, positionTagTable=before["market"].get("frozenTagPrices"),
                                  austinRenewal=next((p for p in rights if p["id"] == 2953), None),
                                  austinEmployer=employers.get(2953),
                                  austinPunts=end["statistics"].get("2953", {}).get("punting", {}).get("punts", 0))),
                  flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("--seasons", type=int, default=5)
    options = parser.parse_args()
    with tempfile.TemporaryDirectory() as folder:
        follow(options.engine, options.seasons, Path(folder))
