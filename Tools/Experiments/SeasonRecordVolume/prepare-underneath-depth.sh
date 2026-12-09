#!/usr/bin/env bash
set -euo pipefail

experiment="$1"
study=Tools/Experiments/SeasonRecordVolume
source=Sources/PersonnelCore/Football/ReceivingPlay.swift
if ! command -v python3 >/dev/null; then
  apt-get update -qq
  apt-get install -y -qq python3
fi
mkdir "$experiment/engine" "$experiment/reference"
git -c safe.directory="$GITHUB_WORKSPACE" fetch --no-tags --depth=1 origin "$ENGINE" "$DEPTH_REFERENCE"
git -c safe.directory="$GITHUB_WORKSPACE" archive "$ENGINE" Package.swift Sources/PersonnelCore Tests/PersonnelCoreTests   | tar -x -C "$experiment/engine"
git -c safe.directory="$GITHUB_WORKSPACE" archive "$DEPTH_REFERENCE" "$source"   | tar -x -C "$experiment/reference"
python3 -B "$study/restore-underneath-depth.py" "$experiment/engine" "$experiment/reference"
