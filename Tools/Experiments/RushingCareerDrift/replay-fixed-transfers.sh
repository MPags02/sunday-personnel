#!/usr/bin/env bash
set -euo pipefail

if ! command -v python3 >/dev/null || ! command -v curl >/dev/null; then
    apt-get update -qq
    apt-get install -y -qq --no-install-recommends python3 curl
fi
work="$(mktemp -d "$RUNNER_TEMP/transfer-replay.XXXXXX")"
trap 'rm -rf -- "$work"' EXIT
study="Tools/Experiments/RushingCareerDrift"
reader="$study/compare-held-out-wrap.py"
revision=26b041c2f26ea7e7faf2d0eb7f3713ee159b0535

curl --silent --show-error --fail --location --retry 4 --retry-delay 2 --retry-max-time 60 \
    -H "Authorization: Bearer $GH_TOKEN" --output "$work/first-four.zip" \
    "$GITHUB_API_URL/repos/$GITHUB_REPOSITORY/actions/artifacts/16163764675/zip"
curl --silent --show-error --fail --location --retry 4 --retry-delay 2 --retry-max-time 60 \
    -H "Authorization: Bearer $GH_TOKEN" --output "$work/second-four.zip" \
    "$GITHUB_API_URL/repos/$GITHUB_REPOSITORY/actions/artifacts/16165300432/zip"
python3 -B "$study/fixed-transfer-report.py" prepare "$work"
plan="$(python3 -B "$reader" plan released-474 "$COHORT")"
read -r -a inputs <<< "$plan"
test "${inputs[0]}" = "$revision"
seeds=("${inputs[@]:1}")
test "${#seeds[@]}" -eq 4

git -c safe.directory="$GITHUB_WORKSPACE" fetch --no-tags --depth=1 origin "$revision"
git -c safe.directory="$GITHUB_WORKSPACE" archive "$revision" Sources/PersonnelCore | tar -x -C "$work"
cp "$study/main.swift" "$work/main.swift"
python3 -B "$study/instrument-fixed-transfers.py" "$work/Sources/PersonnelCore" "$work/main.swift"
swiftc -O -whole-module-optimization -swift-version 5 \
    -Xfrontend -solver-expression-time-threshold=120 -Xfrontend -solver-scope-threshold=20000000 \
    "$work/Sources/PersonnelCore/"{Football,League}/*.swift \
    "$work/main.swift" "$study/"{backfield,lead-back-ledger,fixed-transfer}.swift -o "$work/audit"

export TRANSFER_MOVE_PLAN="$work/transfer-moves.json"
export TRANSFER_LEDGER="$work/$COHORT-lead.jsonl"
export TRANSFER_REPLAY_LEDGER="$work/$COHORT-transfer-replay.jsonl"
touch "$TRANSFER_LEDGER" "$TRANSFER_REPLAY_LEDGER"
"$work/audit" "${seeds[@]}" > "$work/$COHORT.jsonl"
cmp "$work/$COHORT.jsonl" "$work/reference-$COHORT/$COHORT.jsonl"
cmp "$TRANSFER_LEDGER" "$work/reference-$COHORT/$COHORT-lead.jsonl"
test -s "$TRANSFER_REPLAY_LEDGER"

if [[ "$COHORT" == first-four ]]; then
    export TRANSFER_LEDGER="$work/repeat-lead.jsonl"
    export TRANSFER_REPLAY_LEDGER="$work/repeat-transfer.jsonl"
    touch "$TRANSFER_LEDGER" "$TRANSFER_REPLAY_LEDGER"
    "$work/audit" "${seeds[0]}" > "$work/repeat.jsonl"
    head -n 6 "$work/$COHORT.jsonl" | cmp - "$work/repeat.jsonl"
    head -n 6 "$work/$COHORT-lead.jsonl" | cmp - "$TRANSFER_LEDGER"
    python3 -B - "${seeds[0]}" "$work/$COHORT-transfer-replay.jsonl" "$TRANSFER_REPLAY_LEDGER" <<'PY'
import json
from pathlib import Path
import sys

seed, combined, repeated = sys.argv[1:]
lines = [line for line in Path(combined).read_bytes().splitlines() if json.loads(line)["move"]["seed"] == int(seed)]
assert lines and b"\n".join(lines) + b"\n" == Path(repeated).read_bytes()
PY
fi

cp "$work/$COHORT-transfer-replay.jsonl" "$RUNNER_TEMP/$COHORT-transfer-replay.jsonl"
