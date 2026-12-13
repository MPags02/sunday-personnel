"""Add the active-history probe to the pinned existing checkpoint driver."""
from pathlib import Path
import sys

path = Path(sys.argv[1])
source = path.read_text()
anchor = 'case "compare":\n'
if source.count(anchor) != 1:
    raise ValueError("Expected one command anchor in the checkpoint driver")

commands = '''case "stage-active-history":
    precondition(arguments.count == 5)
    let root = folder(arguments[2])
    let completed = Int(arguments[4])!
    let career = try load(arguments[2])
    precondition(career.history.count == completed)
    try ActivePlayerHistoryProbe.stage(checkpoint: root.appendingPathComponent(id.uuidString + ".career"),
                                       directory: folder(arguments[3]), completedSeasons: completed, year: career.year)

case "inspect-active-history":
    precondition(arguments.count == 5)
    try ActivePlayerHistoryProbe.inspect(arguments[2], directory: folder(arguments[3]), cutoff: Int(arguments[4])!)

'''
path.write_text(source.replace(anchor, commands + anchor, 1))
