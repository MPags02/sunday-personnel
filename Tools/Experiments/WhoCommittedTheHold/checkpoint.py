"""Create the week before a recorded flag using the normal first signed Windows job."""
import argparse
from pathlib import Path
from season import engine, read_career


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", type=Path)
    parser.add_argument("fresh", type=Path)
    parser.add_argument("seed", type=int)
    parser.add_argument("week", type=int, choices=range(1,19))
    args = parser.parse_args()
    args.fresh.mkdir(parents=True)
    with engine(args.binary.resolve(),args.fresh.resolve()) as send:
        opening = send("new",seed=args.seed)
        send("job",key=opening["rows"][0]["key"])
        for _ in range(1,args.week):
            send("week")
        save = args.fresh/(opening["careerID"]+".career")
        assert read_career(save,include_history=False)["week"] == args.week
        print(save)
