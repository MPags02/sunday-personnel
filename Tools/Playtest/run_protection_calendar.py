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
    parser.add_argument("--study", choices=("help", "ledger"), default="help")
    parser.add_argument("--source", type=Path, default=here.parents[1],
                        help="repository root providing the PersonnelCore source")
    parser.add_argument("--fixture-directory", type=Path, help="override the frozen 272-game calendar")
    parser.add_argument("--calendar-index", type=int, default=0,
                        help="replay the same matchups with alternate game seeds")
    args = parser.parse_args()
    if args.calendar_index < 0 or (args.fixture_directory and args.calendar_index):
        parser.error("An alternate calendar requires the bundled fixtures and a nonnegative index")
    with build_folder() as package:
        fixtures = args.fixture_directory
        if fixtures is None:
            fixtures = package / "fixtures"
            expand(here / "fictional_2027_protection_calendar.json.gz", fixtures, args.calendar_index)
        snapshot = package / "Sources"
        shutil.copytree(args.source / "Sources" / "PersonnelCore", snapshot / "PersonnelCore")
        (snapshot / "Observer").mkdir()
        observer = {"help": "ExistingInteriorHelp.swift", "ledger": "ProtectionLedger.swift"}[args.study]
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
        subprocess.run([str(executable), str(fixtures.resolve())], check=True)


if __name__ == "__main__":
    main()
