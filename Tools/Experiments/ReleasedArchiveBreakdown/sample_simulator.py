#!/usr/bin/env python3
"""Sample resident memory of the iOS Simulator app during a hosted walkthrough."""
import json
import tempfile
import subprocess
import sys
import time
from pathlib import Path


def app_processes(snapshot):
    for row in snapshot.splitlines():
        fields = row.split(maxsplit=2)
        if len(fields) != 3:
            continue
        pid, rss, command = fields
        if command == "SundayPersonnel" or command.endswith("/SundayPersonnel.app/SundayPersonnel"):
            if int(rss) > 0:
                yield int(pid), int(rss)


PHASES = (
    "launch_and_import", "film_after_import", "advance_and_save",
    "launch_saved_shelf", "reopen_save", "film_after_reopen",
)


def phase_times(age, result_bundle):
    with tempfile.TemporaryDirectory(prefix="archive-phase-markers-", dir=result_bundle.parent) as temp:
        subprocess.run(("xcrun", "xcresulttool", "export", "attachments", "--path", result_bundle,
                        "--output-path", temp), check=True)
        markers = []
        for path in Path(temp).iterdir():
            if not path.is_file() or path.stat().st_size > 65_536:
                continue
            try:
                data = json.loads(path.read_text())
            except (UnicodeError, json.JSONDecodeError):
                continue
            if isinstance(data, dict) and "archiveMemoryPhaseTimes" in data:
                if data["age"] != age:
                    raise RuntimeError("Archive test recorded a different career age")
                markers.append(data["archiveMemoryPhaseTimes"])
    if len(markers) != 1 or set(markers[0]) != set(PHASES):
        raise RuntimeError(f"Expected one complete phase attachment, found {markers}")
    return markers[0]


def summarize(samples, markers):
    result = {}
    pids_by_launch = [set(), set()]
    previous_end = 0
    for index, phase in enumerate(PHASES):
        start, end = markers[phase]
        if not previous_end <= start < end:
            raise RuntimeError(f"Invalid clock range for {phase}: {start}, {end}")
        previous_end = end
        window = [(pid, rss) for timestamp, pid, rss in samples if start <= timestamp < end]
        if len(window) < 2:
            raise RuntimeError(f"Insufficient app RSS samples during {phase}: {len(window)}")
        pids_by_launch[index // 3].update(pid for pid, _ in window)
        result[phase] = {
            "seconds": round(end - start, 3),
            "samples": len(window),
            "peak_rss_kib": max(rss for _, rss in window),
        }
    if any(len(pids) != 1 for pids in pids_by_launch) or pids_by_launch[0] == pids_by_launch[1]:
        raise RuntimeError(f"Expected one app process per launch, found {pids_by_launch}")
    return result


def measure(age, summary_file, result_bundle, command):
    samples = []
    with subprocess.Popen(command) as test:
        while test.poll() is None:
            snapshot = subprocess.check_output(("ps", "-ax", "-o", "pid=,rss=,comm="), text=True)
            timestamp = time.time()
            samples.extend((timestamp, pid, rss) for pid, rss in app_processes(snapshot))
            time.sleep(0.25)
    if test.returncode != 0:
        return test.returncode
    phases = summarize(samples, phase_times(age, Path(result_bundle)))
    result = {"age": age, "sample_interval_seconds": 0.25, "phases": phases}
    summary = "Simulator app RSS by phase (KiB): " + json.dumps(result, sort_keys=True)
    print(summary, flush=True)
    with Path(summary_file).open("a") as report:
        print(summary, file=report)
    return 0


if __name__ == "__main__":
    sys.exit(measure(int(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4:]))
