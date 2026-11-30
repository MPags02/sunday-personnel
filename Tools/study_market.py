"""Study the pro scouting or rival contract decisions in a copy of an exported career."""
import argparse
from pathlib import Path
import shutil
import subprocess
import tempfile
import uuid

from audit_simulation import read_career


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("study", choices=("grades", "shortlists"))
    parser.add_argument("career", type=Path, help="Exported .career file")
    parser.add_argument("output", type=Path, help="A new JSON file for the observations")
    parser.add_argument("--players", nargs="+", type=int, help="Free agent IDs for the spring shortlists study")
    args = parser.parse_args()
    if (args.study == "shortlists") != bool(args.players):
        parser.error("The shortlists study requires --players; the grades study evaluates every available player.")
    if args.output.exists() or not args.output.parent.is_dir():
        parser.error("Choose a new output filename inside an existing folder.")
    game = read_career(args.career, include_history=False)
    market = game.get("market")
    if market is None:
        parser.error("Take a GM job before exporting the career.")
    if args.study == "shortlists" and (market.get("phase") != "Free agency" or market.get("round", 7) > 6):
        parser.error("The shortlists study starts during an unresolved spring bidding round.")
    product = "FreeAgentGrades" if args.study == "grades" else "SpringShortlists"
    tools = Path(__file__).resolve().parent
    with tempfile.TemporaryDirectory(prefix="sunday-market-study-") as scratch:
        root = Path(scratch)
        saves = root / "career"
        saves.mkdir()
        shutil.copyfile(args.career, saves / (str(uuid.UUID(game["id"])).upper() + ".career"))
        sources = root / "Sources"
        shutil.copytree(tools.parent / "Sources" / "PersonnelCore", sources / "PersonnelCore")
        shutil.copytree(tools / "Experiments" / product, sources / product)
        (root / "Package.swift").write_text(
            "// swift-tools-version: 5.9\nimport PackageDescription\n"
            'let package = Package(name: "MarketStudy", platforms: [.macOS(.v13)], targets: [\n'
            '    .target(name: "PersonnelCore", swiftSettings: [.unsafeFlags(["-enable-testing"])]),\n'
            f'    .executableTarget(name: "{product}", dependencies: ["PersonnelCore"])\n])\n',
            encoding="utf8")
        result = root / "observations.json"
        subprocess.run(["swift", "run", "-c", "release", "--package-path", str(root), product,
                        str(saves), str(result), *map(str, args.players or [])], check=True)
        with result.open("rb") as source, args.output.open("xb") as output:
            shutil.copyfileobj(source, output)


if __name__ == "__main__":
    main()
