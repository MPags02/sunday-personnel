#!/bin/sh
set -eu

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
    printf '%s\n' 'Usage: sh build.sh EMPTY_SCRATCH_DIRECTORY [ENGINE_REVISION]' >&2
    exit 2
fi
study=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
repo=$(git -C "$study" rev-parse --show-toplevel)
mkdir -p "$1"
scratch=$(CDPATH= cd -- "$1" && pwd)
if [ -n "$(ls -A "$scratch")" ]; then
    printf '%s\n' 'Choose an empty scratch directory.' >&2
    exit 2
fi
if [ "$#" -eq 2 ]; then
    revision=$(git -C "$repo" rev-parse --verify --end-of-options "$2^{commit}")
    git -C "$repo" archive "$revision" Sources | tar -xf - -C "$scratch"
else
    cp -R "$repo/Sources" "$scratch/Sources"
fi
python3 - "$scratch/Sources/PersonnelCore/League/Career.swift" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
source = path.read_text()
changes = {
    '    private mutating func playWeek() throws {':
        '    mutating func playWeek(observe: ((GameRecord, Fixture, Int) -> Void)? = nil) throws {',
    '            fileGame(game, fixture: fixture)':
        '            fileGame(game, fixture: fixture)\n            observe?(game, fixture, year)',
}
for original, replacement in changes.items():
    if source.count(original) != 1:
        raise SystemExit(f'Career observer hook no longer matches: {original.strip()}')
    source = source.replace(original, replacement)
path.write_text(source)
PY
cat > "$scratch/Package.swift" <<'SWIFT'
// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "PuntWorkload", platforms: [.macOS(.v13)], targets: [.target(name: "PersonnelCore")])
SWIFT
swift build --package-path "$scratch" -c release --jobs 1 -Xswiftc -enable-testing
output=$(swift build --package-path "$scratch" -c release --show-bin-path)
swiftc -O -I "$output/Modules" "$study/main.swift" "$output"/PersonnelCore.build/*.swift.o -o "$scratch/punt-workload"
