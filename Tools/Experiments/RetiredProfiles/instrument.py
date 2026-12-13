"""Add the retiree profile commands to the pinned checkpoint driver."""
from pathlib import Path
import sys

path = Path(sys.argv[1])
source = path.read_text()
anchor = 'case "compare":\n'
assert source.count(anchor) == 1
commands = '''case "stage-retired-profiles":
    precondition(arguments.count == 5)
    let career = try load(arguments[2])
    precondition(career.history.count == Int(arguments[4]))
    let checkpoint = folder(arguments[2]).appendingPathComponent(id.uuidString + ".career")
    try RetiredProfileProbe.stage(checkpoint: checkpoint, career: career, output: folder(arguments[3]))

case "inspect-retired-profiles":
    precondition(arguments.count == 4)
    try RetiredProfileProbe.inspect(arm: arguments[2], in: folder(arguments[3]))

'''
path.write_text(source.replace(anchor, commands + anchor, 1))
