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
    parser.add_argument("study", choices=("grades", "shortlists", "roles"))
    parser.add_argument("career", type=Path, help="Exported .career file")
    parser.add_argument("output", type=Path, help="A new JSON file for the observations")
    parser.add_argument("--players", nargs="+", type=int, help="Free agent IDs for the spring shortlists study")
    parser.add_argument("--following-career", type=Path, help="Later export after the season played by the spring signings")
    args = parser.parse_args()
    if (args.study == "shortlists") != bool(args.players):
        parser.error("Use --players with the shortlists study.")
    if (args.study == "roles") != bool(args.following_career):
        parser.error("Use --following-career with the roles study.")
    if args.output.exists() or not args.output.parent.is_dir():
        parser.error("Choose a new output filename inside an existing folder.")
    game = read_career(args.career, include_history=False)
    market = game.get("market")
    if market is None:
        parser.error("Take a GM job before exporting the career.")
    if args.study == "shortlists" and (market.get("phase") != "Free agency" or market.get("round", 7) > 6):
        parser.error("The shortlists study starts during an unresolved spring bidding round.")
    product = {"grades": "FreeAgentGrades", "shortlists": "SpringShortlists", "roles": "FreeAgentRoles"}[args.study]
    tools = Path(__file__).resolve().parent
    with tempfile.TemporaryDirectory(prefix="sunday-market-study-") as scratch:
        root = Path(scratch)
        saves = root / "career"
        saves.mkdir()
        save_name = str(uuid.UUID(game["id"])).upper() + ".career"
        shutil.copyfile(args.career, saves / save_name)
        extra = [str(player) for player in args.players or []]
        if args.following_career:
            follow = read_career(args.following_career, include_history=False)
            if follow["id"] != game["id"] or market.get("phase") != "Free agency" or market.get("round") != 1:
                parser.error("The roles study needs round one and a later export of the same career.")
            later = root / "following"
            later.mkdir()
            shutil.copyfile(args.following_career, later / save_name)
            extra = [str(later)]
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
                        str(saves), str(result), *extra], check=True)
        with result.open("rb") as source, args.output.open("xb") as output:
            shutil.copyfileobj(source, output)


if __name__ == "__main__":
    main()
