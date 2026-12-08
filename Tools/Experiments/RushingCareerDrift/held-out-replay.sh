#!/usr/bin/env bash
set -euo pipefail

if ! command -v python3 >/dev/null; then
    apt-get update -qq
    apt-get install -y -qq --no-install-recommends python3
fi
work="$(mktemp -d "$RUNNER_TEMP/wrap-holdout.XXXXXX")"
trap 'rm -rf -- "$work"' EXIT
study="Tools/Experiments/RushingCareerDrift"
reader="$study/compare-held-out-wrap.py"
plan="$(python3 -B "$reader" plan "$ARM" "$COHORT")"
read -r -a inputs <<< "$plan"
revision="${inputs[0]}"
seeds=("${inputs[@]:1}")
test "${#seeds[@]}" -eq 4

git -c safe.directory="$GITHUB_WORKSPACE" fetch --no-tags --depth=1 origin "$revision"
git -c safe.directory="$GITHUB_WORKSPACE" archive "$revision" Sources/PersonnelCore | tar -x -C "$work"
career="$work/Sources/PersonnelCore/League/Career.swift"
awk '
    /game.playedFixture = .scheduled\(year: year, week: fixture.week, fixture: fixture.id\)/ {
        print
        print "            if week <= 18 { RushingCareerAudit.record(game, home: home.team, away: away.team) }"
        found++
        next
    }
    { print }
    END { if (found != 1) exit 1 }
' "$career" > "$career.audit"
mv "$career.audit" "$career"
swiftc -O -whole-module-optimization -swift-version 5 \
    -Xfrontend -solver-expression-time-threshold=120 -Xfrontend -solver-scope-threshold=20000000 \
    "$work/Sources/PersonnelCore/"{Football,League}/*.swift \
    "$study/"{main,backfield,lead-back-ledger}.swift -o "$work/audit"

export TRANSFER_LEDGER="$work/$COHORT-lead.jsonl"
touch "$TRANSFER_LEDGER"
"$work/audit" "${seeds[@]}" > "$work/$COHORT.jsonl"
test "$(wc -l < "$work/$COHORT.jsonl")" -eq 24
python3 -B "$reader" check "$COHORT" "$work/$COHORT.jsonl" "$TRANSFER_LEDGER"
if [[ "$ARM" == released-474 && "$COHORT" == first-four ]]; then
    export TRANSFER_LEDGER="$work/repeat-lead.jsonl"
    touch "$TRANSFER_LEDGER"
    "$work/audit" "${seeds[0]}" > "$work/repeat.jsonl"
    head -n 6 "$work/$COHORT.jsonl" | diff -u - "$work/repeat.jsonl"
    head -n 6 "$work/$COHORT-lead.jsonl" | diff -u - "$TRANSFER_LEDGER"
fi

bundle="$RUNNER_TEMP/lead-back-$ARM-$COHORT.tar.gz"
tar -czf "$bundle" -C "$work" "$COHORT.jsonl" "$COHORT-lead.jsonl"
printf '%s\n' "$COHORT.jsonl" "$COHORT-lead.jsonl" | diff -u - <(tar -tzf "$bundle")
