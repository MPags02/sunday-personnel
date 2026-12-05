"""Install an observer and one optional catch-point comparison in the ephemeral Swift source."""
from pathlib import Path
import sys

root = Path(sys.argv[1]) / "Sources" / "PersonnelCore"

def replace(text, old, new):
    if text.count(old) != 1:
        raise ValueError(f"Expected one occurrence of {old!r}")
    return text.replace(old, new)

catch = root / "Football" / "FieldCatchPoint.swift"
text = catch.read_text()
text = replace(text, "bracket: ReceiverBracket? = nil) -> Arrival? {",
               "bracket: ReceiverBracket? = nil, chartShortEndZoneContests: Bool = false) -> Arrival? {")
text = replace(text, "guard bracketed || (air >= 6 && (receiver.position == .wr || receiver.position == .te)) else { return nil }",
               """let condensedEndZone = chartShortEndZoneContests && (1...10).contains(goal) && air >= goal
        guard bracketed || ((air >= 6 || condensedEndZone) && (receiver.position == .wr || receiver.position == .te)) else { return nil }""")
text = replace(text, "guard room < 2, bracketed || air >= 10 || nearest.id == support?.defender.id else { return nil }",
               "guard room < 2, bracketed || condensedEndZone || air >= 10 || nearest.id == support?.defender.id else { return nil }")
catch.write_text(text)

passing = root / "Football" / "PassPlay.swift"
text = passing.read_text()
text = replace(text, "onTackle: (TackleCredit) -> Void) -> PassEvidence {",
               "chartShortEndZoneContests: Bool = false, challengeFrontMarker: Bool = false, onTackle: (TackleCredit) -> Void) -> PassEvidence {")
text = replace(text, "travel: travel, seed: seed, bracket: targetBracket)",
               "travel: travel, seed: seed, bracket: targetBracket, chartShortEndZoneContests: chartShortEndZoneContests)")
text = replace(text, "if let arrival, arrival.defender.id == support?.defender.id,\n           let result = FieldCatchPoint.challenge",
               """let frontMarkerMayChallenge = challengeFrontMarker && (1...10).contains(matchup.yardsToGoal)
            && air >= matchup.yardsToGoal && matchup.screen == nil && !outlet
            && arrival?.defender.id == targetMarker?.id && (arrival?.position.forward ?? 0) > 0.30
        if let arrival, arrival.defender.id == support?.defender.id || frontMarkerMayChallenge,
           let result = FieldCatchPoint.challenge""")
passing.write_text(text)

career = root / "League" / "Career.swift"
text = career.read_text()
text = replace(text, "seed: random.next(), playoff: week > 18)\n            var game = match.finish()", """seed: random.next(), playoff: week > 18)
            if week <= 18 {
                match.observePass = { _, _, matchup, seed in GoalLineCatchTrials.observe(matchup, seed: seed) }
            }
            var game = match.finish()""")
career.write_text(text)
