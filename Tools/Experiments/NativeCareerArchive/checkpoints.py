from pathlib import Path
import sys

path = Path(sys.argv[1])
scenario = path.read_text()
anchor = "    FileHandle.standardOutput.write(try encoder.encode(sample))"
assert scenario.count(anchor) == 1
scenario = scenario.replace(anchor, """    if [1, 5, 10, 15].contains(season) {
        let folder = URL(fileURLWithPath: arguments[3], isDirectory: true)
            .appendingPathComponent(String(season), isDirectory: true)
        try CareerDisk(directory: folder).save(career)
    }
""" + anchor)
final = "try encoder.encode(career).write(to: URL(fileURLWithPath: arguments[3]))"
assert scenario.count(final) == 1
path.write_text(scenario.replace(final, "").rstrip() + "\n")
