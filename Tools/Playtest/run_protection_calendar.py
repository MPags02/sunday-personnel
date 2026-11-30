"""Run a frozen protection study with SwiftPM and its fictional fixtures."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from protection_fixtures import expand


def main():
    here = Path(__file__).resolve().parent
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--study", choices=("ledger", "edges"), default="edges")
    parser.add_argument("--source", type=Path, default=here.parents[1],
                        help="repository root providing the PersonnelCore source")
    parser.add_argument("--fixture-directory", type=Path, help="override the frozen 272-game calendar")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="sunday-protection-") as scratch:
        package = Path(scratch)
        fixtures = args.fixture_directory
        if fixtures is None:
            fixtures = package / "fixtures"
            expand(here / "fictional_2027_protection_calendar.json.gz", fixtures)
        snapshot = package / "Sources"
        shutil.copytree(args.source / "Sources" / "PersonnelCore", snapshot / "PersonnelCore")
        (snapshot / "Observer").mkdir()
        observer = "ProtectionLedger.swift" if args.study == "ledger" else "FourRusherCalendar.swift"
        shutil.copyfile(here / observer, snapshot / "Observer" / "main.swift")
        (package / "Package.swift").write_text("""// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "ProtectionStudy", targets: [
    .target(name: "PersonnelCore"),
    .executableTarget(name: "Observer", dependencies: ["PersonnelCore"]),
])
""", encoding="utf-8")
        subprocess.run(["swift", "run", "--package-path", str(package), "-c", "release",
                        "-Xswiftc", "-enable-testing", "Observer", str(fixtures.resolve())], check=True,
                       creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0) if os.name == "nt" else 0)


if __name__ == "__main__":
    main()
