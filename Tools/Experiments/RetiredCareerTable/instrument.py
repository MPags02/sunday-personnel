"""Keep the original released row reader beside the product in hosted scratch."""

from pathlib import Path
import sys

path, previous = map(Path, sys.argv[1:])
source = path.read_text()
old = previous.read_text()
start = old.index("    func retiredCareers(checkingCancellation:")
end = old.index("    internal static func careerCategory", start)
baseline = old[start:end].replace("func retiredCareers(", "func scoredRetiredCareers(", 1)
anchor = "    internal static func careerCategory"
assert source.count(anchor) == 1
combined = source.replace(anchor, baseline + anchor, 1)
assert combined.replace(baseline, "", 1) == source
path.write_text(combined)
