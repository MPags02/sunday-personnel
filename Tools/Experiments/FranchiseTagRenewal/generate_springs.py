"""Generate each spring fixture by making the ordinary GM's default choices on the source game."""
import argparse
from pathlib import Path
import shutil

from replay import engine, read, play_spring


def generate(executable, output, last):
    output.mkdir(exist_ok=False)
    active = output / "playing"
    active.mkdir()
    with engine(executable, active) as send:
        page = send("new", seed=88367)
        career = active / (page["careerID"] + ".career")
        send("job", key=page["rows"][0]["key"])
        send("seasonEnd")
        def checkpoint(name):
            folder = output / name
            folder.mkdir()
            shutil.copyfile(career, folder / career.name)

        for spring in range(2027, last + 1):
            checkpoint(f"{spring-1}-review")
            page = send("retention")
            checkpoint(f"{spring-1}-retention")
            print(spring, flush=True)
            game = read(career, include_history=False)
            if not isinstance(game.get("userClub"), int):
                send("job", key=page["rows"][0]["key"])
            send("freeAgency")
            play_spring(send)
        checkpoint(f"{last}-review")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source_engine", type=Path)
    parser.add_argument("new_output_directory", type=Path)
    parser.add_argument("--last-spring", type=int, choices=range(2027,2038), default=2037)
    args = parser.parse_args()
    generate(args.source_engine, args.new_output_directory, args.last_spring)
