import XCTest
@testable import PersonnelCore

final class ReceiverDevelopmentWorkTests: XCTestCase {
    private func line(sweeps: Int, other: Int = 0, blocks: Int) -> PlayerLine {
        var line = PlayerLine()
        line.snaps = 117
        line.specialSnaps = 101
        var film = FilmCounts(), duties = ProAssignments()
        duties.blocks = blocks
        duties.carries = sweeps + other
        film.assignments = duties
        line.film = film
        var usage = RushUsage()
        var play = PlayEvent(id: 1, quarter: 3, seconds: 30, offenseID: 1, down: 2, toGo: 6,
                             spot: 36, kind: .run, yards: 8)
        for _ in 0..<other { usage.recordCarry(.handoff, play: play) }
        play.receiverMotion = ReceiverMotion(receiverID: 413, edgeID: 5, handoff: true, edgeFollowed: false)
        for _ in 0..<sweeps { usage.recordCarry(.handoff, play: play) }
        line.rushUsage = usage
        line.rushes = sweeps + other
        return line
    }

    func testRecordedReceiverJobsStayDistinctFromTargetsReturnsAndUnchartedCarries() throws {
        let review = DevelopmentReview(club: 1, coach: "I. Bridges", role: "Possession receiver",
            practiceSquad: false, recovering: false, gain: nil, loss: nil, clubReps: 16)
        var used = line(sweeps: 1, other: 1, blocks: 1)
        used.film?.firstReads = 2
        used.targets = 1
        used.returns = 4
        XCTAssertEqual(DevelopmentWork.assignment(.wr, used).count, 5)
        let season = PlayerSeason(year: 2026, club: 1, line: used, position: .wr, development: review)
        let notes = season.developmentNotes(at: .wr, observer: 1)
        XCTAssertTrue(notes.contains("Season film · 2 first-read routes · 1 jet handoff · 1 additional handoff · 1 run block"))
        XCTAssertFalse(notes.contains { $0.contains("designed carries") || $0.contains("run-blocking snaps") })
        let onlyBlock = PlayerSeason(year: 2026, club: 1, line: line(sweeps: 0, blocks: 1),
                                     position: .wr, development: review)
        XCTAssertEqual(review.findings(for: onlyBlock, at: .wr, observer: 12), ["Season film · 1 run block"])
        var old = PlayerLine()
        old.rushes = 1
        old.returns = 11
        XCTAssertEqual(DevelopmentWork.assignment(.wr, old).count, 0)
        let archived = PlayerSeason(year: 2026, club: 1, line: old, position: .wr, development: review)
        XCTAssertFalse(archived.developmentNotes(at: .wr, observer: 1).contains { $0.contains("handoff") })
    }

    func testHandlingAndBlockingAreIndependentOfRouteDrillsAndVeteransCanDecline() throws {
        let club = Career(seed: 91837).clubs[4]
        var original = try XCTUnwrap(club.depth(at: .wr).first)
        original.age = 35
        original.skills = Skills(power: 72, speed: 72, technique: 72, awareness: 72, hands: 72, stamina: 72)
        // Age lowers the ceiling and practice cannot hold a veteran above it (#250), so leave him room for work to matter.
        original.ceiling = Skills(power: 80, speed: 80, technique: 80, awareness: 80, hands: 80, stamina: 80)
        func spring(_ work: PlayerLine, plan: StaffPlan) -> Skills {
            var player = original, random = RandomSource(seed: 74)
            DevelopmentWork.train(&player, season: work, local: work, plan: plan, coach: nil,
                                  shareAway: 0, recovering: false, random: &random)
            return player.skills
        }
        for scheme in [Attack.quick, .spread] {
            let plan = StaffPlan(offense: scheme, defense: .quarters)
            let base = spring(line(sweeps: 0, blocks: 0), plan: plan)
            let runner = spring(line(sweeps: 12, blocks: 0), plan: plan)
            let blocker = spring(line(sweeps: 0, blocks: 12), plan: plan)
            XCTAssertGreaterThan(runner.hands, base.hands)
            XCTAssertEqual(blocker.hands, base.hands)
            XCTAssertGreaterThan(blocker.power, base.power)
            XCTAssertEqual(runner.power, base.power)
            XCTAssertEqual(blocker.technique, base.technique)
            XCTAssertEqual(runner.speed, base.speed)
            XCTAssertLessThan(blocker.power, original.skills.power)
            var handling = line(sweeps: 0, blocks: 0), handledAnother = line(sweeps: 1, blocks: 0)
            handling.targets = 70
            handledAnother.targets = 70
            XCTAssertEqual(spring(handling, plan: plan).hands, spring(handledAnother, plan: plan).hands)
        }
    }
}
