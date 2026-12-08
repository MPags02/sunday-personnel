#!/usr/bin/env python3
"""Sample resident memory of the iOS Simulator app during a hosted walkthrough."""
import json
import subprocess
import sys
import tempfile
import time
from pathlib import Path


def app_processes(snapshot, device):
    simulator_path = f"/coresimulator/devices/{device.lower()}/"
    for row in snapshot.splitlines():
        fields = row.split(maxsplit=2)
        if len(fields) != 3:
            continue
        pid, rss, command = fields
        if (simulator_path in command.lower() and
                command.endswith("/SundayPersonnel.app/SundayPersonnel")):
            if int(rss) > 0:
                yield int(pid), int(rss)


PHASES = (
    "launch_and_import", "film_after_import", "advance_and_save",
    "launch_saved_shelf", "reopen_save", "film_after_reopen",
)
INTERVAL_NS = 100_000_000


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
                if data["age"] != age or data.get("clock") != "CLOCK_UPTIME_RAW":
                    raise RuntimeError("Archive test recorded the wrong age or clock")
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
        if type(start) is not int or type(end) is not int or not previous_end <= start < end:
            raise RuntimeError(f"Invalid clock range for {phase}: {start}, {end}")
        previous_end = end
        window = [(pid, rss) for timestamp, pid, rss in samples if start <= timestamp < end]
        if len(window) < 2:
            raise RuntimeError(f"Insufficient app RSS samples during {phase}: {len(window)}")
        pids_by_launch[index // 3].update(pid for pid, _ in window)
        result[phase] = {
            "seconds": round((end - start) / 1e9, 3),
            "samples": len(window),
            "peak_rss_kib": max(rss for _, rss in window),
        }
    if any(len(pids) != 1 for pids in pids_by_launch) or pids_by_launch[0] == pids_by_launch[1]:
        raise RuntimeError(f"Expected one app process per launch, found {pids_by_launch}")
    return result


def uptime_ns():
    return time.clock_gettime_ns(time.CLOCK_UPTIME_RAW)


def measure(age, summary_file, result_bundle, device, trace_file, command):
    samples = []
    first_poll = uptime_ns()
    with subprocess.Popen(command) as test:
        while test.poll() is None:
            before = uptime_ns()
            snapshot = subprocess.check_output(("ps", "-axww", "-o", "pid=,rss=,comm="), text=True)
            after = uptime_ns()
            timestamp = (before + after) // 2
            samples.extend((timestamp, pid, rss) for pid, rss in app_processes(snapshot, device))
            remaining = INTERVAL_NS - (after - before)
            if remaining > 0:
                time.sleep(remaining / 1e9)
    last_poll = uptime_ns()
    markers = None
    try:
        if test.returncode != 0:
            return test.returncode
        markers = phase_times(age, Path(result_bundle))
        phases = summarize(samples, markers)
    finally:
        trace = {"age": age, "clock": "CLOCK_UPTIME_RAW", "first_poll_ns": first_poll, "last_poll_ns": last_poll,
                 "test_exit_code": test.returncode, "phases_ns": markers, "samples_ns_pid_rss_kib": samples}
        Path(trace_file).write_text(json.dumps(trace, separators=(",", ":")) + "\n")
    result = {"age": age, "target_sample_interval_seconds": INTERVAL_NS / 1e9, "phases": phases}
    summary = "Simulator app RSS by phase (KiB): " + json.dumps(result, sort_keys=True)
    print(summary, flush=True)
    with Path(summary_file).open("a") as report:
        print(summary, file=report)
    return 0


if __name__ == "__main__":
    sys.exit(measure(int(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5], sys.argv[6:]))
