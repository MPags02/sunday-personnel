"""Install the fixed-transfer observer in ephemeral sources from the exact released engine."""

from pathlib import Path
import sys


SIGNATURE = """    private mutating func resolveRun(_ group: Formation, safetyDown: Bool, frontBlock: inout RushAssignment?,
                                     event: inout PlayEvent) {
"""
WRAPPER = """    private mutating func resolveRun(_ group: Formation, safetyDown: Bool, frontBlock: inout RushAssignment?,
                                     event: inout PlayEvent) {
        let offense = event.offenseID
        guard TransferRunAudit.enabled, group.back.position == .rb,
              let replacement = TransferRunAudit.replacement(for: offense, carrier: group.back.id) else {
            resolveStudyRun(group, safetyDown: safetyDown, frontBlock: &frontBlock, event: &event)
            return
        }

        let initial = self
        let called = event
        let block = frontBlock
        let start = spot
        resolveStudyRun(group, safetyDown: safetyDown, frontBlock: &frontBlock, event: &event)
        guard event.carrierID == group.back.id, event.handoffConcept != nil, event.scrimmageTry == nil else { return }

        func replay(_ rule: TransferWrapRule, skills: Skills?) -> (PlayEvent, UInt64) {
            var copy = initial
            var play = called
            var copyBlock = block
            copy.resolveStudyRun(group, safetyDown: safetyDown, frontBlock: &copyBlock, event: &play,
                                 replacement: skills, relief: rule)
            precondition(play.carrierID == event.carrierID && play.handoffConcept == event.handoffConcept)
            return (play, copy.random.state)
        }

        let repeated = replay(.released, skills: nil)
        precondition(repeated.0 == event && repeated.1 == random.state, "The duplicate handoff control changed")
        for rule in TransferWrapRule.allCases {
            let incoming = rule == .released ? event : replay(rule, skills: nil).0
            let outgoing = replay(rule, skills: replacement).0
            TransferRunAudit.stage(rule: rule, incoming: incoming, outgoing: outgoing, at: start)
        }
    }

    private mutating func resolveStudyRun(_ group: Formation, safetyDown: Bool, frontBlock: inout RushAssignment?,
                                          event: inout PlayEvent, replacement: Skills? = nil,
                                          relief: TransferWrapRule = .released) {
"""

def replace(source, changes):
    original = source
    for before, after in changes:
        if source.count(before) != 1:
            raise ValueError(f"Expected exactly one occurrence of {before!r}")
        source = source.replace(before, after, 1)
    restored = source
    for before, after in reversed(changes):
        if restored.count(after) != 1:
            raise ValueError(f"Unable to reverse patch {after!r}")
        restored = restored.replace(after, before, 1)
    assert restored == original
    return source


def instrument(source_root, command_line):
    football = source_root / "Football"
    game = football / "FootballGame.swift"
    source = game.read_text()
    start = source.index(SIGNATURE)
    end = source.index("    private func runContactFacts(", start)
    run = replace(source[start:end], (
        (SIGNATURE, WRAPPER),
        ("        let back = group.back\n", "        var back = group.back\n"),
        ("        let boxSafety = group.defense[9]", "        if let replacement { back.skills = replacement }\n        let boxSafety = group.defense[9]"),
        ("                                        tired: tired, wrap: wrap, random: &gapDraw)",
         "                                        tired: tired, wrap: wrap, relief: relief, random: &gapDraw)"),
        ("            let escaped = escapeDraw < fit.escapeChance(space: space, zone: zone, tired: tired)",
         """            let escaped = escapeDraw < fit.transferStudyFirstWrap(for: back, space: space, zone: zone, tired: tired, rule: relief)"""),
    ))
    game.write_text(source[:start] + run + source[end:])

    climbing = football / "ClimbingRunBlock.swift"
    climbing.write_text(replace(climbing.read_text(), (
        ("                tired: Double, wrap: Double, random: inout RandomSource) -> (yards: Double, escaped: Bool) {",
         """                tired: Double, wrap: Double, relief: TransferWrapRule = .released,
                random: inout RandomSource) -> (yards: Double, escaped: Bool) {"""),
        ("        let escaped = random.unit() < fit.escapeChance(space: 0, zone: zone, tired: tired)",
         "        let escaped = random.unit() < fit.transferStudyFirstWrap(for: runner, space: 0, zone: zone, tired: tired, rule: relief)"),
    )))

    career = source_root / "League/Career.swift"
    career.write_text(replace(career.read_text(), (
        ("            var game = match.finish()\n",
         """            TransferRunAudit.beginGame(regularSeason: week <= 18)
            var game = match.finish()
            TransferRunAudit.endGame()
"""),
        ("            game.playedFixture = .scheduled(year: year, week: fixture.week, fixture: fixture.id)\n",
         """            game.playedFixture = .scheduled(year: year, week: fixture.week, fixture: fixture.id)
            if week <= 18 { RushingCareerAudit.record(game, home: home.team, away: away.team) }
"""),
    )))

    command_line.write_text(replace(command_line.read_text(), (
        ("                    leadBacks.record(play, player: id)\n",
         """                    leadBacks.record(play, player: id)
                    TransferRunAudit.observeCarrier(runner, club: play.offenseID)
                    TransferRunAudit.confirm(play)
"""),
        ("    for season in 1...6 {\n",
         """    for season in 1...6 {
        TransferRunAudit.begin(seed: seed, age: season)
"""),
        ("        try leadOutput.write(contentsOf: Data([10]))\n",
         """        try leadOutput.write(contentsOf: Data([10]))
        try TransferRunAudit.emit(encoder: encoder)
"""),
    )))


if __name__ == "__main__":
    instrument(Path(sys.argv[1]), Path(sys.argv[2]))
