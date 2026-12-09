"""Add read-only marks to resolveRun in a disposable copy of the engine."""
from pathlib import Path
import sys

file = Path(sys.argv[1]) / "Football" / "FootballGame.swift"
original = file.read_text()
start = original.index("    private mutating func resolveRun(")
end = original.index("\n    private func runContactFacts(", start)
section = original[start:end]
marks = {
    "        if read.lane == .penetration {\n": (
        '            ShortFieldSnapProbe.trace = RunTrace(path: "penetration")\n'
    ),
    "            let open = RunFrontContact.openField(back: back, safety: safety, stride: random.unit())\n": (
        '            ShortFieldSnapProbe.trace = RunTrace(path: "open")\n'
    ),
    "            let escaped = escapeDraw < fit.escapeChance(space: space, zone: zone, tired: tired)\n": (
        '            ShortFieldSnapProbe.trace = RunTrace(path: "fitted", fittedDepth: fittedDepth,\n'
        "                contactDepth: contactDepth, escaped: escaped, supportFirst: firstSupport != nil)\n"
    ),
    "        event.runRead = read\n": (
        "        ShortFieldSnapProbe.trace?.projected = yards\n"
        "        ShortFieldSnapProbe.trace?.jointFinish = jointFinish?.spot\n"
    ),
}
observed = section
for anchor, mark in marks.items():
    if observed.count(anchor) != 1:
        raise ValueError(f"Expected one occurrence within resolveRun: {anchor.strip()}")
    observed = observed.replace(anchor, anchor + mark, 1)
restored = observed
for anchor, mark in reversed(marks.items()):
    restored = restored.replace(anchor + mark, anchor, 1)
if restored != section:
    raise ValueError("Observing the play changed unrelated source")
call_anchor = "                resolveRun(group, safetyDown: safetyDown, frontBlock: &frontRunBlock, event: &event)\n"
call_observer = "                ShortFieldSnapProbe.call = SnapCall(event, safetyDown: safetyDown)\n"
if original[:start].count(call_anchor) != 1:
    raise ValueError("Expected a single record point after resolving the run call")
prefix = original[:start].replace(call_anchor, call_anchor + call_observer, 1)
if prefix.replace(call_anchor + call_observer, call_anchor, 1) != original[:start]:
    raise ValueError("Recording the run call changed unrelated source")
file.write_text(prefix + observed + original[end:])
