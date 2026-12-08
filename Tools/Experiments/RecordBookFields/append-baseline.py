"""Add the two released readers under distinct names in a disposable test checkout."""
from pathlib import Path
import sys

original, target = map(Path, sys.argv[1:])
text = original.read_text()
helper_start = text.index("    private func forEachSeasonLine(")
helper_end = text.index("    /// League or club leaders", helper_start)
baseline_start = text.index("    internal func seasonAndCareerRecords(")
baseline_end = text.index("    /// Decode each eligible game's counts", baseline_start)
baseline = (text[helper_start:helper_end] + text[baseline_start:baseline_end]).rstrip()
baseline = baseline.replace("forEachSeasonLine(", "baselineForEachSeasonLine(")
baseline = baseline.replace("func seasonAndCareerRecords(", "func baselineSeasonAndCareerRecords(")
with target.open("a") as output:
    output.write("\nextension Career {\n" + baseline + "\n}\n")
