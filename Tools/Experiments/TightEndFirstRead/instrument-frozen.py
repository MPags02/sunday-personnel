from pathlib import Path
import sys

source = Path(sys.argv[1]) / "Sources/PersonnelCore/Football/PassPlay.swift"
text = source.read_text()
edits = (
    (
        "onOffensiveFoul: (OffensivePassFoul) -> Void = { _ in },",
        "onOffensiveFoul: (OffensivePassFoul) -> Void = { _ in }, firstWindowSkills: Skills? = nil,",
    ),
    (
        "let neutralSeparation = ordinaryRouteSeparation(receiver.skills, deep: deep)",
        "let neutralSeparation = ordinaryRouteSeparation(firstWindowSkills ?? receiver.skills, deep: deep)",
    ),
)
for before, after in edits:
    if text.count(before) != 1:
        raise ValueError(f"Expected one copy of the original resolver line: {before}")
    text = text.replace(before, after)
source.write_text(text)
