"""Time mentoring inside a matched, pre-retention career replay."""

from math import isfinite
from pathlib import Path
from statistics import median
import sys


def instrument(potential, driver):
    source = potential.read_text()
    signatures = [line for line in source.splitlines() if line.startswith("    func mentoring(on club:")]
    if len(signatures) != 1:
        raise ValueError("Expected one mentorship entry point")
    body = r'''
        let measuredStart = MentorHistoryTiming.enabled ? DispatchTime.now().uptimeNanoseconds : nil
        defer {
            if let measuredStart {
                MentorHistoryTiming.elapsed += DispatchTime.now().uptimeNanoseconds - measuredStart
                MentorHistoryTiming.calls += 1
            }
        }
'''
    source = source.replace(signatures[0] + "\n", signatures[0] + "\n" + body, 1)
    potential.write_text(source + '''
enum MentorHistoryTiming {
    static var enabled = false
    static var elapsed: UInt64 = 0
    static var calls = 0
}
''')
    main = driver.read_text()
    anchor = '    precondition(career.seasonEnded && career.market?.phase == .review)\n'
    end = '    print("RETENTION,\\(seconds)")\n'
    if main.count(anchor) != 1 or main.count(end) != 1:
        raise ValueError("Expected one retention timer")
    main = main.replace(anchor, anchor + "    MentorHistoryTiming.enabled = true\n", 1)
    main = main.replace(end, end + r'''    print("MENTORS,\(Double(MentorHistoryTiming.elapsed) / 1e9),\(MentorHistoryTiming.calls)")''' + "\n", 1)
    driver.write_text(main)


def summarize(directory):
    lines = [
        "# Mentorship history during opening retention",
        "",
        "Four alternating pairs used the same saved career at each age. Each complete post-retention career matched.",
        "",
        "| Season | Action | Current (s) | Shared grades (s) | Median paired change (s) | Pair changes (s) |",
        "| ---: | --- | ---: | ---: | ---: | --- |",
    ]
    for age in (1, 30):
        cases = {}
        counts = set()
        for pair in range(1, 5):
            parity = directory / f"{age}-{pair}-parity.txt"
            assert parity.read_text().strip() == "Complete post-retention careers matched.", parity
            for arm in ("baseline", "candidate"):
                path = directory / f"{age}-{pair}-{arm}.txt"
                rows = [line.split(",") for line in path.read_text().splitlines()]
                assert len(rows) == 2, path
                measurements = {fields[0]: fields[1:] for fields in rows}
                retention, = measurements["RETENTION"]
                mentor, calls = measurements["MENTORS"]
                retention, mentor, calls = float(retention), float(mentor), int(calls)
                assert isfinite(retention) and 0 < mentor <= retention and calls >= 32, path
                counts.add(calls)
                cases[pair, arm] = (mentor, retention)
        assert len(counts) == 1, f"Expected the same mentor queries for season {age}"
        for index, action in enumerate((f"Mentor reads ({counts.pop()} calls)", "Open retention")):
            baseline = [cases[pair, "baseline"][index] for pair in range(1, 5)]
            candidate = [cases[pair, "candidate"][index] for pair in range(1, 5)]
            changes = [new - old for old, new in zip(baseline, candidate, strict=True)]
            samples = ", ".join(f"{value:+.4f}" for value in changes)
            lines.append(f"| {age} | {action} | {median(baseline):.4f} | {median(candidate):.4f} | "
                         f"{median(changes):+.4f} | {samples} |")
    return "\n".join(lines)


if __name__ == "__main__":
    command, *arguments = sys.argv[1:]
    if command == "instrument":
        instrument(*(Path(name) for name in arguments))
    elif command == "summarize":
        print(summarize(Path(arguments[0])))
    else:
        raise ValueError(command)
