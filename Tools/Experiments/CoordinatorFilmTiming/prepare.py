"""Capture ordinary pre-retention saves and time their staff review in scratch."""

from pathlib import Path
import sys


def replace_once(source, original, revised):
    if source.count(original) != 1:
        raise ValueError(f"Expected one anchor {original!r}")
    return source.replace(original, revised, 1)


def write_driver(path):
    source = path.read_text()
    season_finished = """        while !career.seasonEnded { try autoreleasepool { try career.advanceWeek() } }
"""
    source = replace_once(source, season_finished, season_finished + r"""        if age == 1 || age == 30 {
            let beforeRetention = root.appendingPathComponent("review-\(age)", isDirectory: true)
            try autoreleasepool { try CareerDisk(directory: beforeRetention).save(career) }
        }
""")
    compare = 'case "compare":\n'
    source = replace_once(source, compare, r"""case "measure-retention":
    precondition(arguments.count == 4)
    var career = try load(arguments[2])
    precondition(career.seasonEnded && career.market?.phase == .review)
    let started = DispatchTime.now().uptimeNanoseconds
    try autoreleasepool { try career.openRetention() }
    let seconds = Double(DispatchTime.now().uptimeNanoseconds - started) / 1e9
    precondition(career.market?.phase == .retention)
    print("RETENTION,\(seconds)")
    try autoreleasepool { try CareerDisk(directory: folder(arguments[3])).save(career) }

case "compare-retention":
    precondition(arguments.count == 4)
    let first = try load(arguments[2])
    let second = try load(arguments[3])
    precondition(first.market?.phase == .retention && first == second)
    print("Complete post-retention careers matched.")

""" + compare)
    path.write_text(source)


def instrument_review(path):
    source = path.read_text()
    original = "        reviewOffices()\n"
    replacement = r"""        if ProcessInfo.processInfo.environment["SUNDAY_MEASURE_RETENTION"] == "1" {
            let started = DispatchTime.now().uptimeNanoseconds
            reviewOffices()
            print("OFFICE,\(Double(DispatchTime.now().uptimeNanoseconds - started) / 1e9)")
        } else {
            reviewOffices()
        }
"""
    path.write_text(replace_once(source, original, replacement))


if __name__ == "__main__":
    mode, target = sys.argv[1:]
    if mode == "driver":
        write_driver(Path(target))
    elif mode == "review":
        instrument_review(Path(target))
    else:
        raise ValueError(mode)
