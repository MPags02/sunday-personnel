"""Attach read-only observers to exact source locations in a scratch engine."""
from pathlib import Path
import sys

root = Path(sys.argv[1])
edits = {
    root / "League" / "Career.swift": {
        "            game.playedFixture = .scheduled(year: year, week: fixture.week, fixture: fixture.id)\n":
            "            if week <= 18 { ShortFieldRunReplay.record(game) }\n",
    },
    root / "Football" / "FootballGame.swift": {
        "                                       safetyDown: safetyDown, goalLine: racesSupport ? goalLineSupport : nil)\n":
            """            if racesSupport, let goalLineSupport {
                ShortFieldRunReplay.recordGoalLineSupport(toGoal: goalLineSupport,
                    supportFirst: firstSupport != nil, jointWrap: jointFinish != nil)
            }
""",
    },
    root / "Football" / "BreakawayPursuit.swift": {
        "        var clearedPrimary = false\n":
            """        var activationSteps = 0
        defer { ShortFieldRunReplay.recordRace(toGoal: toGoal, projectedGain: projectedGain, activationSteps: activationSteps) }
""",
        "            let distanceToEdge = min(right - point.across, point.across - left)\n":
            "            if clearedPrimary && point.downfield >= 4.5 { activationSteps += 1 }\n",
    },
}
for path, replacements in edits.items():
    original = path.read_text()
    observed = original
    for anchor, observer in replacements.items():
        if observed.count(anchor) != 1:
            raise ValueError(f"{path.name} does not contain exactly one expected anchor")
        observed = observed.replace(anchor, anchor + observer, 1)
    restored = observed
    for anchor, observer in reversed(replacements.items()):
        restored = restored.replace(anchor + observer, anchor, 1)
    if restored != original:
        raise ValueError(f"Applying the observer changed unrelated source in {path}")
    path.write_text(observed)
