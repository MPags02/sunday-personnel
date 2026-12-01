"""Open an ordinary Week 18, prove decided divisions, then play to the seeded field and reload."""
import argparse
import json
from pathlib import Path
import runpy
import shutil
import sys
import tempfile

from division import outcomes

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "Tools"))
from audit_simulation import read_career

engine = runpy.run_path(str(ROOT / "Windows/test-spring-bid-order.py"))["engine"]


def check(args, directory):
    with engine(args.engine, directory) as send:
        if args.fixture:
            state = read_career(args.fixture, include_history=False)
            key = state["id"]
            save = directory / (key+".career")
            shutil.copyfile(args.fixture, save)
            send("load", key=key)
        else:
            jobs = send("new",seed=args.seed)
            key = jobs["careerID"]
            save = directory / (key+".career")
            send("job",key=jobs["rows"][args.offer]["key"])
            for _ in range(17):
                send("week")
            state = read_career(save, include_history=False)
        assert state["week"] == 18
        def field():
            return [send("view",screen=f"Playoff picture/{conference}")["rows"] for conference in range(2)]
        before = field()
        send("week")
        seeded = field()
        send("load",key=key)
        assert field() == seeded
        results = []
        for start in range(0,32,4):
            possible = set().union(*outcomes(state["schedule"],list(range(start,start+4))))
            actual = next(r for r in seeded[start//16][:4] if int(r["key"])//4 == start//4)
            assert int(actual["key"]) in possible
            for r in before[start//16]:
                club = int(r["key"])
                if club//4 != start//4:
                    continue
                status = r["cells"][2]
                clinched = status.startswith(("Clinched division","Clinched #1"))
                if clinched: assert possible == {club}, (status,possible)
                if possible == {club}:
                    results.append(dict(club=club,team=r["cells"][0],record=r["cells"][1],
                                        status=status,credited=clinched,seed=actual["cells"][2]))
        return results


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine",type=Path)
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--seed",type=int)
    group.add_argument("--fixture",type=Path)
    parser.add_argument("--offer",type=int,default=0)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as folder:
        print(json.dumps(check(args, Path(folder)),indent=2,ensure_ascii=True))
