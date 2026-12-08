from pathlib import Path
import sys

baseline, revised, career_path = map(Path, sys.argv[1:])
source = baseline.read_text()
start = source.index("    private func practiceCandidate(at")
end = source.index("    internal mutating func placeRivalCutdownInjuries", start)
functions = source[start:end]
for name in ("practiceCandidate", "fillRivalPracticeSquads", "finishPracticeInvitations"):
    functions = functions.replace(name + "(", name + "Baseline(")
revised.write_text(revised.read_text() + "\nextension Career {\n" + functions + "}\n")

career = career_path.read_text()
recruit = "        let practice = openingPracticeRecruitment ? try fillRivalPracticeSquads() : []"
assert career.count(recruit) == 1
career = career.replace(recruit, '''        let practice = openingPracticeRecruitment
            ? try (OpeningPracticeAudit.useReleased ? fillRivalPracticeSquadsBaseline() : fillRivalPracticeSquads()) : []''')
finish = "        try finishPracticeInvitations(practice)"
assert career.count(finish) == 1
career = career.replace(finish, '''        if OpeningPracticeAudit.useReleased {
            try finishPracticeInvitationsBaseline(practice)
        } else {
            try finishPracticeInvitations(practice)
        }''')
career_path.write_text(career + "\nenum OpeningPracticeAudit { static var useReleased = false }\n")
