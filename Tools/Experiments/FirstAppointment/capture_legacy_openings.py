"""Capture the Windows opening scenarios from the published 50ee53d engine."""
import argparse
from pathlib import Path
import runpy
import tempfile
from zipfile import ZipFile, ZIP_DEFLATED


def capture(executable, destination):
    root = Path(__file__).resolve().parents[3]
    engine = runpy.run_path(str(root / "Windows/test-spring-bid-order.py"))["engine"]
    with tempfile.TemporaryDirectory() as temp, ZipFile(destination, "x", ZIP_DEFLATED, compresslevel=9) as archive:
        directory = Path(temp)
        with engine(executable, directory) as send:
            for seed in (31, 67304, 45173, 85391, *range(83801, 83807)):
                page = send("new", seed=seed)
                save = directory / (page["careerID"] + ".career")
                archive.write(save, f"{seed}/{save.name}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    capture(args.engine, args.output)
