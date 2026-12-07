#!/usr/bin/env python3
"""Sample resident memory of the iOS Simulator app during a hosted walkthrough."""
import json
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


def measure(age, summary_file, command):
    samples = {}
    with subprocess.Popen(command) as test:
        while test.poll() is None:
            snapshot = subprocess.check_output(("ps", "-ax", "-o", "pid=,rss=,comm="), text=True)
            for pid, rss in app_processes(snapshot):
                entry = samples.setdefault(pid, {"samples": 0, "peak_rss_kib": 0})
                entry["samples"] += 1
                entry["peak_rss_kib"] = max(entry["peak_rss_kib"], rss)
            time.sleep(0.25)
    if test.returncode != 0:
        return test.returncode
    if len(samples) != 2 or any(value["samples"] < 2 for value in samples.values()):
        raise RuntimeError(f"Expected sample coverage from the original and reopened app launches, got {samples}")
    first, reopened = samples.values()
    result = {"age": age, "sample_interval_seconds": 0.25,
              "import_browse_and_advance": first, "reopen_and_browse": reopened}
    summary = "Simulator app RSS (KiB, sampled): " + json.dumps(result, sort_keys=True)
    print(summary, flush=True)
    with Path(summary_file).open("a") as report:
        print(summary, file=report)
    return 0


if __name__ == "__main__":
    sys.exit(measure(int(sys.argv[1]), sys.argv[2], sys.argv[3:]))
