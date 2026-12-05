from pathlib import Path
import sys


def replace(source, before, after):
    path = Path(sys.argv[1], "Sources/PersonnelCore/Football", source)
    original = path.read_text()
    if original.count(before) != 1:
        raise ValueError(f"Expected one observation point in {source}")
    path.write_text(original.replace(before, after))


replace("PersonnelGroup.swift",
        "+ receiver.skills.technique * (0.72 - speedWeight)",
        "+ TightEndStudy.callTechnique(receiver, attached: attached) * (0.72 - speedWeight)")
replace("PassPlay.swift",
        "let neutralSeparation = ordinaryRouteSeparation(receiver.skills, deep: deep)",
        "let neutralSeparation = ordinaryRouteSeparation(TightEndStudy.windowSkills(receiver), deep: deep)")
