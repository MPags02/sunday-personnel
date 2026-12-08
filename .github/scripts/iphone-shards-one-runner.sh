#!/usr/bin/env bash
set -euo pipefail

selector=.github/scripts/iphone-test-shard.py
source=UITests/CareerFlowTests.swift
reports="$RUNNER_TEMP/OneRunnerResults"
scratch="$(mktemp -d "$RUNNER_TEMP/iphone-shared-build.XXXXXX")"
first_device=''
second_device=''
started=$SECONDS

cleanup() {
    for device in "$first_device" "$second_device"; do
        if [[ -n "$device" ]]; then
            xcrun simctl delete "$device" || true
        fi
    done
    rm -rf -- "$scratch"
}
trap cleanup EXIT
mkdir -p "$reports"
for shard in first second; do
    python3 "$selector" "$shard" "$source" > "$reports/$shard-tests.txt"
done

xcodebuild -runFirstLaunch
sdk=$(xcrun --sdk iphonesimulator --show-sdk-version)
runtime="com.apple.CoreSimulator.SimRuntime.iOS-${sdk//./-}"
if ! xcrun simctl list runtimes -j | jq -e --arg runtime "$runtime" \
    'any(.runtimes[]; .identifier == $runtime and .isAvailable)' >/dev/null; then
    xcodebuild -downloadPlatform iOS -buildVersion "$sdk"
fi
model=com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro
first_device=$(xcrun simctl create "Sunday Personnel first shard" "$model" "$runtime")
second_device=$(xcrun simctl create "Sunday Personnel second shard" "$model" "$runtime")
xcrun simctl bootstatus "$first_device" -b &
first_boot=$!
xcrun simctl bootstatus "$second_device" -b &
second_boot=$!
boot_failed=0
wait "$first_boot" || boot_failed=1
wait "$second_boot" || boot_failed=1
(( boot_failed == 0 ))
printf 'Setup and both simulator boots: %s seconds\n' "$((SECONDS - started))" > "$reports/setup.txt"

build_started=$SECONDS
if ! xcodebuild build-for-testing -project SundayPersonnel.xcodeproj -scheme SundayPersonnel \
    -configuration Release -sdk iphonesimulator -destination "platform=iOS Simulator,id=$first_device" \
    -destination-timeout 180 -derivedDataPath "$scratch/Build" > "$scratch/build.log" 2>&1; then
    tail -n 160 "$scratch/build.log" | tee "$reports/build-failure.txt"
    exit 1
fi
printf 'Shared build: %s seconds\n' "$((SECONDS - build_started))" > "$reports/build.txt"
specifications=("$scratch"/Build/Build/Products/*.xctestrun)
if [[ ${#specifications[@]} -ne 1 || ! -f "${specifications[0]}" ]]; then
    echo "Expected one iPhone test-run specification after the shared build." >&2
    exit 1
fi
specification="${specifications[0]}"

run_shard() {
    local shard=$1
    local device=$2
    local manifest="$reports/$shard-tests.txt"
    local bundle="$scratch/$shard.xcresult"
    local log="$scratch/$shard.log"
    local result=0
    local test_started=$SECONDS
    local method
    local tests=()
    while IFS= read -r method; do
        tests+=("-only-testing:SundayPersonnelUITests/CareerFlowTests/$method")
    done < "$manifest"
    xcodebuild test-without-building -xctestrun "$specification" \
        -destination "platform=iOS Simulator,id=$device" -destination-timeout 180 \
        "${tests[@]}" -parallel-testing-enabled NO -resultBundlePath "$bundle" > "$log" 2>&1 || result=$?
    printf '%s shard test action: %s seconds, exit %s\n' "$shard" "$((SECONDS - test_started))" "$result" \
        > "$reports/$shard-timing.txt"
    if [[ -d "$bundle" ]]; then
        xcrun xcresulttool get test-results tests --schema-version 0.1.0 --path "$bundle" |
            python3 "$selector" verify "$manifest" > "$reports/$shard-coverage.txt" 2>&1 || result=1
    else
        result=1
    fi
    if (( result != 0 )); then
        tail -n 140 "$log" | tee "$reports/$shard-failure.txt"
    fi
    return "$result"
}

run_shard first "$first_device" &
first_test=$!
run_shard second "$second_device" &
second_test=$!
status=0
wait "$first_test" || status=1
wait "$second_test" || status=1
printf 'Total on one hosted runner: %s seconds\n' "$((SECONDS - started))" > "$reports/total.txt"
cat "$reports/setup.txt" "$reports/build.txt" "$reports/"*-timing.txt "$reports/total.txt" |
    tee -a "$GITHUB_STEP_SUMMARY"
exit "$status"
