"""Replay a full regular season against the gamebook, box score and next possession."""
import argparse
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
TOOLS = ROOT / "Tools" / "Experiments"

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="New folder for the JSON reports")
    parser.add_argument("--seed", type=int, default=64513)
    parser.add_argument("--fixtures", type=Path, help="Existing folder with 18 weekly input files")
    parser.add_argument("--calendar", help="Filename prefix with --fixtures (defaults to seed)")
    args = parser.parse_args()
    if not 0 <= args.seed < 2**64:
        parser.error("The seed must fit in an unsigned 64-bit integer")
    if args.calendar and (not args.fixtures or Path(args.calendar).name != args.calendar or args.calendar in (".", "..")):
        parser.error("--calendar requires an input folder and a filename prefix")
    output = args.output.resolve()
    if output.exists():
        parser.error("Choose a new output folder")
    fixtures = args.fixtures.resolve() if args.fixtures else output / "fixtures"
    calendar = args.calendar or str(args.seed)
    if args.fixtures and not all((fixtures / f"{calendar}-{week}.plist").is_file() for week in range(1, 19)):
        parser.error("All 18 weeks of fixtures must be present")
    output.mkdir(parents=True)
    with tempfile.TemporaryDirectory(prefix="personnel-fumbles-") as scratch:
        package = Path(scratch)
        source = package / "Sources"
        shutil.copytree(ROOT / "Sources" / "PersonnelCore", source / "PersonnelCore")
        products = ["CaptureFumbleFixtures", "ContactFumbleCohorts", "ForcedFumbleTackleCohorts"]
        for name in products:
            shutil.copytree(TOOLS / name, source / name)
        targets = ['.target(name: "PersonnelCore", swiftSettings: [.unsafeFlags(["-enable-testing"])])']
        targets.extend(f'.executableTarget(name: "{name}", dependencies: ["PersonnelCore"])' for name in products)
        (package / "Package.swift").write_text(
            "// swift-tools-version: 5.9\nimport PackageDescription\n"
            + 'let package = Package(name: "FootballReplay", platforms: [.macOS(.v13)], targets: [\n'
            + ",\n".join(targets) + "\n])\n", encoding="utf8")
        def run(name, *arguments):
            subprocess.run(["swift", "run", "-c", "release", "--package-path", str(package),
                            name, *map(str, arguments)], check=True)
        if not args.fixtures:
            fixtures.mkdir()
            run("CaptureFumbleFixtures", fixtures, args.seed)
        run("ContactFumbleCohorts", fixtures, output / "fumbles.json", calendar)
        run("ForcedFumbleTackleCohorts", fixtures, output / "tackle-credits.json", calendar)


if __name__ == "__main__":
    main()
