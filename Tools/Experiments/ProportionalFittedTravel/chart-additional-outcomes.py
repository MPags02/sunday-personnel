from pathlib import Path
import sys


path = Path(sys.argv[1])
source = path.read_text()
for anchor, updated in (
    ("    var passAttempts = 0, sacksTaken = 0, chartedDropbacks = 0",
     "    var passAttempts = 0, sacksTaken = 0, chartedDropbacks = 0\n"
     "    var completedPasses = 0, interceptionsThrown = 0"),
    ("            report.passAttempts += line.attempts",
     "            report.passAttempts += line.attempts\n"
     "            report.completedPasses += line.completions\n"
     "            report.interceptionsThrown += line.interceptions"),
):
    if source.count(anchor) != 1:
        raise ValueError(f"Expected one observation point at {anchor}")
    source = source.replace(anchor, updated, 1)
path.write_text(source)
