"""Run a frozen protection study with SwiftPM and its fictional fixtures."""
import argparse
from contextlib import contextmanager
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from protection_fixtures import expand


@contextmanager
def build_folder():
    root = Path(tempfile.gettempdir()).resolve()
    package = Path(tempfile.mkdtemp(dir=root, prefix="sunday-protection-")).resolve()
    if package.parent != root:
        raise ValueError("Unexpected temporary build location")
    try:
        yield package
    finally:
        path = str(package)
        if os.name == "nt":
            # Swift module metadata can exceed Win32's ordinary path length.
            path = "\\\\?\\UNC\\" + path[2:] if path.startswith("\\\\") else "\\\\?\\" + path
        shutil.rmtree(path)


def main():
    here = Path(__file__).resolve().parent
    parser = argparse.ArgumentParser(description=__doc__)
    studies = {"help": "ExistingInteriorHelp.swift", "ledger": "ProtectionLedger.swift",
               "tackle-reference": "TacklePressureReference.swift", "tackle-years": "TackleReferenceCareers.swift",
               "edge-opportunities": "EdgePressureOpportunities.swift"}
    parser.add_argument("--study", choices=studies, default="help")
    parser.add_argument("--source", type=Path, default=here.parents[1],
                        help="repository root providing the PersonnelCore source")
    parser.add_argument("--fixture-directory", type=Path, help="override the frozen 272-game calendar")
    parser.add_argument("--calendar-index", type=int, default=0,
                        help="replay the same matchups with alternate game seeds")
    parser.add_argument("--career-seeds", type=int, nargs="+",
                        help="run whole opening seasons through the ordinary weekly career API")
    parser.add_argument("--years", type=int, default=1, help="years to follow in the edge-opportunities career study")
    args = parser.parse_args()
    if args.years < 1 or (args.years != 1 and not (args.career_seeds and args.study == "edge-opportunities")):
        parser.error("Use positive multi-year counts with an edge-opportunities career study")
    if args.career_seeds and args.study not in ("tackle-years", "edge-opportunities"):
        parser.error("Career seeds require a career study")
    if any(seed < 0 or seed >= 1 << 64 for seed in args.career_seeds or []):
        parser.error("Career seeds must fit an unsigned 64-bit integer")
    if (args.study == "tackle-years" or args.career_seeds) and (args.fixture_directory or args.calendar_index):
        parser.error("The career study generates its own weekly schedule")
    if args.calendar_index < 0 or (args.fixture_directory and args.calendar_index):
        parser.error("An alternate calendar requires the bundled fixtures and a nonnegative index")
    with build_folder() as package:
        fixtures = args.fixture_directory
        if args.study != "tackle-years" and not args.career_seeds and fixtures is None:
            fixtures = package / "fixtures"
            expand(here / "fictional_2027_protection_calendar.json.gz", fixtures, args.calendar_index)
        snapshot = package / "Sources"
        shutil.copytree(args.source / "Sources" / "PersonnelCore", snapshot / "PersonnelCore")
        (snapshot / "Observer").mkdir()
        observer = studies[args.study]
        shutil.copyfile(here / observer, snapshot / "Observer" / "main.swift")
        (package / "Package.swift").write_text("""// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "ProtectionStudy", targets: [
    .target(name: "PersonnelCore"),
    .executableTarget(name: "Observer", dependencies: ["PersonnelCore"]),
])
""", encoding="utf-8")
        subprocess.run(["swift", "build", "--package-path", str(package), "-c", "release",
                        "-Xswiftc", "-enable-testing", "--product", "Observer"], check=True, stdout=sys.stderr)
        name = "Observer.exe" if os.name == "nt" else "Observer"
        executable = next(p for p in (package / ".build").rglob(name) if p.is_file())
        if args.study == "tackle-years":
            seeds = args.career_seeds or [28113, 59217, 85969, 127303, 140325, 159091]
            arguments = [str(seed) for seed in seeds]
        elif args.study == "edge-opportunities":
            arguments = (["careers", str(args.years), *map(str, args.career_seeds)]
                         if args.career_seeds else ["fixtures", str(fixtures.resolve())])
        else:
            arguments = [str(fixtures.resolve())]
        subprocess.run([str(executable), *arguments], check=True)


if __name__ == "__main__":
    main()
