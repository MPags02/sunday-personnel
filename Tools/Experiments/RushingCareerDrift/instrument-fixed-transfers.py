"""Install the fixed-transfer skill observer in ephemeral sources from the exact released engine."""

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

        func replay(skills: Skills?) -> (PlayEvent, UInt64) {
            var copy = initial
            var play = called
            var copyBlock = block
            copy.resolveStudyRun(group, safetyDown: safetyDown, frontBlock: &copyBlock, event: &play,
                                 replacement: skills)
            precondition(play.carrierID == event.carrierID && play.handoffConcept == event.handoffConcept)
            return (play, copy.random.state)
        }

        let repeated = replay(skills: nil)
        precondition(repeated.0 == event && repeated.1 == random.state, "The duplicate handoff control changed")
        let incoming = group.back.skills
        let outgoing = replacement
        let names = [
            "outgoing", "outgoingWithIncomingPower", "speed-2", "speed-3",
            "speed-4", "speed-5", "incomingWithOutgoingPower", "incoming"
        ]
        var profiles = ["incoming": event]
        for mask in 0..<7 {
            // Bits select incoming power, incoming speed and incoming remaining ratings.
            var skills = mask & 4 != 0 ? incoming : outgoing
            skills.power = mask & 1 != 0 ? incoming.power : outgoing.power
            skills.speed = mask & 2 != 0 ? incoming.speed : outgoing.speed
            profiles[names[mask]] = replay(skills: skills).0
        }
        for (name, full) in [("incomingMinusFiveSpeed", incoming), ("outgoingMinusFiveSpeed", outgoing)] {
            var slower = full
            slower.speed -= 5
            precondition(slower.speed > 0, "Five points would put a tested back outside the speed scale")
            profiles[name] = replay(skills: slower).0
        }
        TransferRunAudit.stage(id: event.id, profiles: profiles, at: start)
    }

    private mutating func resolveStudyRun(_ group: Formation, safetyDown: Bool, frontBlock: inout RushAssignment?,
                                          event: inout PlayEvent, replacement: Skills? = nil) {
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
    ))
    game.write_text(source[:start] + run + source[end:])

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
