"""Apply observer-only component switches to an exported copy of the pinned revision."""
from pathlib import Path
import argparse

PATCHES = {
    "Football/FootballGame.swift": (
        (
            "    private func wastedTimeout(after event: PlayEvent, lateHalf: Bool, atWhistle: Int) -> Int? {\n",
            "    private func wastedTimeout(after event: PlayEvent, lateHalf: Bool, atWhistle: Int) -> Int? {\n"
            "        guard WeekOneRules.clock else { return nil }\n",
        ),
    ),
    "Football/Placekicking.swift": (
        (" - staff.fourthDownJudgment\n", " - (WeekOneRules.judgment ? staff.fourthDownJudgment : 0)\n"),
        (" / 0.34 * staff.decisionSharpness))", " / 0.34 * (WeekOneRules.judgment ? staff.decisionSharpness : 1)))"),
    ),
    "Football/ShortFourthDown.swift": (
        (
            "        return draw < max(0.01, min(0.98, decided(max(0.01, min(0.98, keep)))))",
            "        guard WeekOneRules.judgment else { return draw < max(0.01, min(0.98, keep)) }\n"
            "        return draw < max(0.01, min(0.98, decided(max(0.01, min(0.98, keep)))))",
        ),
    ),
    "Football/TryStrategy.swift": (
        (
            "        return advantage > caution * (1 - managementEdge * 1.6)",
            "        guard WeekOneRules.judgment else { return advantage > caution }\n"
            "        return advantage > caution * (1 - managementEdge * 1.6)",
        ),
    ),
    "League/Career.swift": (
        (
            "            let offensiveStep = staffOffice?.offensiveCaller(at: club)?.installStep ?? 0.07",
            "            let offensiveStep = WeekOneRules.installation\n"
            "                ? (staffOffice?.offensiveCaller(at: club)?.installStep ?? 0.07) : 0.07",
        ),
        (
            "            var game = match.finish()\n            if week <= 18 { game.fileSchemeFilm",
            "            var game = match.finish()\n            if week == 1 { WeekOneRules.record(game) }\n"
            "            if week <= 18 { game.fileSchemeFilm",
        ),
    ),
    "League/RivalCoordinatorSearch.swift": (
        (
            "            familiarity = CoordinatorOutlook.seasonFamiliarity(opening: opening, weeklyGain: coach.installStep)",
            "            familiarity = WeekOneRules.installation\n"
            "                ? CoordinatorOutlook.seasonFamiliarity(opening: opening, weeklyGain: coach.installStep)\n"
            "                : CoordinatorOutlook.seasonFamiliarity(opening: opening)",
        ),
    ),
}


def instrument(root, reverse):
    for source, replacements in PATCHES.items():
        file = root / source
        contents = file.read_text()
        if reverse:
            replacements = [(after, before) for before, after in reversed(replacements)]
        for before, after in replacements:
            if contents.count(before) != 1:
                raise ValueError(f"Expected a unique splice point in {source}: {before}")
            contents = contents.replace(before, after, 1)
        file.write_text(contents)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path)
    parser.add_argument("--reverse", action="store_true")
    args = parser.parse_args()
    instrument(args.root, args.reverse)
