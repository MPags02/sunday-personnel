#!/usr/bin/env bash
set -euo pipefail

repository() {
  git -c safe.directory="$GITHUB_WORKSPACE" "$@"
}

output="$1"
export GIT_INDEX_FILE="$output/engine.index"
repository read-tree b80c60f71a3d6cec01b13d63e0921da80a215462
for change in \
  2d1af5444fdaeacaf145e54cf756c1a704a84b88 \
  a19b714daf41591375abe05109c36e5a67473591 \
  03170846e91bf3bc31bcaf7c7b666fc7c6091379 \
  87b92f5ec0650c110d40b2ed036adc3525426294
do
  if ! repository cat-file -e "$change^" 2>/dev/null; then
    repository fetch --no-tags --depth=2 origin "$change" >&2
  fi
  repository diff --binary "$change^" "$change" | repository apply --cached --3way >&2
done

tree=$(repository write-tree)
test "$tree" = 92a9d964f8b2c212b0770ee6f5f4315dda0433cf
repository archive "$tree" Package.swift Sources/PersonnelCore Tests/PersonnelCoreTests | tar -x -C "$output"
