#!/bin/zsh
# Rebuild the frozen careers the iPhone UI tests start from.
# usage: Tools/CareerFixtures/generate.sh [fixture ...]   (no names rebuilds them all)
# Set FIXTURE_BUILD to keep the compiled driver somewhere other than a temporary folder.
set -euo pipefail
root=${0:A:h:h:h}
build=${FIXTURE_BUILD:-$(mktemp -d)}
mkdir -p "$build"
cd "$root"
# The same type-checker limits the Windows engine build uses for the game's longer expressions.
swiftc -O -swift-version 5 -Xfrontend -solver-expression-time-threshold=120 -Xfrontend -solver-scope-threshold=20000000 \
  -Xfrontend -solver-memory-threshold=4000000000 \
  Sources/PersonnelCore/{Football,League}/*.swift Tools/CareerFixtures/main.swift -o "$build/career-fixtures"
"$build/career-fixtures" "$root/UITests/Fixtures" "$@"
