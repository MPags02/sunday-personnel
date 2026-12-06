import XCTest
@testable import PersonnelCore

final class ReceiverMotionTests: XCTestCase {
    private func group(seed: UInt64 = 3012, heavy: Bool = false) throws -> Formation {
        let teams = Career(seed: seed).clubs
        return Formation(attackers: try AvailableRoster(teams[4]), defenders: try AvailableRoster(teams[10]),
            nickel: true, heavy: heavy, targetDraw: 0.2, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
    }

    func testCallerSelectsOnlyAvailableReceiversAndARealDestinationBlocker() throws {
        let three = try group(), heavy = try group(heavy: true)
        var eager = StaffPlan(offense: .zone, defense: .quarters), sparse = eager
        eager.receiverMotionPreference = 0.95
        sparse.receiverMotionPreference = 0.05
        var many = 0, few = 0, runners = Set<Int>()
        for seed in UInt64(0)..<9_000 {
            var a = RandomSource(seed: seed), b = a, c = a
            if let motion = JetSweep.call(in: three, plan: eager, down: 2, toGo: 8, wear: [:], random: &a) {
                if motion.handoff { many += 1; runners.insert(motion.receiver.id) }
                XCTAssertEqual(motion.receiver.position, .wr)
                XCTAssertTrue(three.offense.contains { $0.id == motion.receiver.id })
                XCTAssertNotEqual(motion.receiver.id, motion.lead.id)
                XCTAssertNotEqual(motion.edge.id, motion.force.id)
            }
            if JetSweep.call(in: three, plan: sparse, down: 2, toGo: 8, wear: [:], random: &b)?.handoff == true {
                few += 1
            }
            if let motion = JetSweep.call(in: heavy, plan: eager, down: 2, toGo: 8, wear: [:], random: &c) {
                XCTAssertEqual(motion.receiver.id, heavy.offense[7].id)
                XCTAssertNotEqual(motion.receiver.id, heavy.offense[10].id)
            }
        }
        XCTAssertGreaterThan(many, few * 3)
        XCTAssertEqual(runners.count, 2)
    }

    func testTheOutsideBlockAndTheForcePlayerChangeNetYards() throws {
        let formation = try group()
        var draw = RandomSource(seed: 44)
        let plan = StaffPlan(offense: .zone, defense: .quarters)
        let motion = try XCTUnwrap((0..<2_000).lazy.compactMap { _ in
            JetSweep.call(in: formation, plan: plan, down: 1, toGo: 10, wear: [:], random: &draw)
        }.first(where: \.handoff))
        func sweep(blocker: Double, force: Double) -> JetSweep {
            var lead = motion.lead, contain = motion.force
            lead.skills.technique = blocker; lead.skills.power = blocker
            contain.skills.technique = force; contain.skills.power = force
            return JetSweep(receiver: motion.receiver, lead: lead, force: contain, edge: motion.edge,
                            tackle: motion.tackle, support: motion.support, backside: motion.backside,
                            insideFit: motion.insideFit, farSafety: motion.farSafety,
                            handoff: true, follows: motion.follows, left: motion.left)
        }
        let won = sweep(blocker: 95,force: 45), lost = sweep(blocker: 45,force: 95)
        var heldBlocks = 0, lostBlocks = 0, goodYards = 0, badYards = 0
        for seed in UInt64(0)..<1_000 {
            var a = RandomSource(seed: seed), b = a
            let good = won.carry(underCenter: true, safetyDown: false, shell: .quarters, yardsToGoal: 75, random: &a)
            let bad = lost.carry(underCenter: true, safetyDown: false, shell: .quarters, yardsToGoal: 75, random: &b)
            heldBlocks += good.chart.sealed == true ? 1 : 0
            lostBlocks += bad.chart.sealed == true ? 1 : 0
            goodYards += good.yards
            badYards += bad.yards
            XCTAssertEqual(good.chart.blockerID, won.lead.id)
            XCTAssertEqual(good.chart.forceID, won.force.id)
            if let id = good.chart.finisherID { XCTAssertTrue(formation.defense.contains { $0.id == id }) }
        }
        XCTAssertGreaterThan(heldBlocks, lostBlocks)
        XCTAssertGreaterThan(goodYards, badYards)
    }

    func testInjuredReceiverLeavesTheMotionPackageAndOldFilmHasNoNewAssignment() throws {
        let league = Career(seed: 3012)
        var offense = league.clubs[4]
        let original = try group(heavy: true).offense[7]
        let index = try XCTUnwrap(offense.players.firstIndex { $0.id == original.id })
        offense.players[index].weeksOut = 4
        let replacements = Formation(attackers: try AvailableRoster(offense), defenders: try AvailableRoster(league.clubs[10]),
            nickel: true, heavy: true, targetDraw: 0.2, leftEdge: true, offensiveWear: [:], defensiveWear: [:])
        let relief = replacements.offense[7]
        XCTAssertNotEqual(relief.id, original.id)
        var staff = StaffPlan(offense: .zone, defense: .quarters)
        staff.receiverMotionPreference = 0.99
        var random = RandomSource(seed: 913)
        let call = try XCTUnwrap((0..<2_000).lazy.compactMap { _ in
            JetSweep.call(in: replacements, plan: staff, down: 2, toGo: 8, wear: [:], random: &random)
        }.first(where: \.handoff))
        XCTAssertEqual(call.receiver.id, relief.id)
        let result = call.carry(underCenter: false, safetyDown: false, shell: .press, yardsToGoal: 45, random: &random)
        let encoded = try JSONEncoder().encode(result.chart)
        XCTAssertEqual(try JSONDecoder().decode(ReceiverMotion.self, from: encoded), result.chart)
        var game = try FootballGame(home: offense, away: league.clubs[10], seed: 827)
        let event = try XCTUnwrap(game.finish().events.first)
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(event)) as? [String:Any])
        old.removeValue(forKey: "receiverMotion")
        let restored = try JSONDecoder().decode(PlayEvent.self, from: JSONSerialization.data(withJSONObject: old))
        XCTAssertNil(restored.receiverMotion)
    }

    func testLostReceiverHandoffSurvivesReopeningAndChangesPossessionAtTheBall() throws {
        // Take the first opening-season game in which a receiver loses a motion handoff. It is rare, so look
        // through more than one league if needed.
        // The next snap has to come in the same half, so possession can change at the ball rather than at a kickoff.
        let lost: (GameRecord) -> Int? = { book in
            book.events.indices.first { i in
                let play = book.events[i]
                // A fumble returned for a score is followed by a kickoff, not a snap by the recovering club.
                guard play.receiverMotion?.handoff == true, play.contactFumble?.lost == true, play.points == 0,
                      i + 1 < book.events.count else { return false }
                return (play.quarter <= 2) == (book.events[i + 1].quarter <= 2)
            }
        }
        var found: GameRecord?
        for seed: UInt64 in [962003, 168817, 507301, 640239, 42607, 318211, 775129, 204857, 591043, 771553, 309427, 884129, 215681, 590347] where found == nil {
            var career = Career(seed: seed)
            try career.acceptJob(career.openings[0])
            for date in career.schedule where date.week <= 18 && found == nil {
                let home = career.weeklyPlan(for: date.home, against: date.away).team
                let away = career.weeklyPlan(for: date.away, against: date.home).team
                var game = try FootballGame(home: home, away: away, seed: seed * 5141 + UInt64(date.id))
                let book = game.finish()
                if lost(book) != nil { found = book }
            }
        }
        let book = try XCTUnwrap(found)
        let stored = try JSONEncoder().encode(book)
        let box = try JSONDecoder().decode(GameRecord.self, from: stored)
        let index = try XCTUnwrap(lost(box))
        let play = box.events[index]
        let runner = try XCTUnwrap(play.carrierID)
        let motion = try XCTUnwrap(play.receiverMotion)
        let loose = try XCTUnwrap(play.contactFumble)
        // The carry keeps its yards, and the defender who finished it forced the fumble and keeps the tackle.
        XCTAssertEqual(play.kind, .run)
        XCTAssertEqual(motion.receiverID, runner)
        XCTAssertEqual(loose.carrierID, runner)
        XCTAssertNotNil(motion.finisherID)
        XCTAssertEqual(loose.forcedBy, motion.finisherID)
        XCTAssertEqual(play.tackle?.playerID, motion.finisherID)
        XCTAssertNil(play.passerID)
        XCTAssertNil(play.targetID)
        let next = box.events[index+1]
        XCTAssertNotEqual(play.offenseID, next.offenseID)
        switch try XCTUnwrap(loose.restart(fumbledAt: play.spot + play.yards, fourthDownOrLate: false)) {
        case let .defense(line): XCTAssertEqual(next.spot, 100 - line)
        case .touchback: XCTAssertEqual(next.spot, 20)
        default: XCTAssertGreaterThanOrEqual(play.points, 6)
        }
        let runs = box.events.filter { $0.receiverMotion?.handoff == true && $0.carrierID == runner }
        XCTAssertEqual(box.players[runner]?.rushUsage?.receiverSweeps?.carries, runs.count)
        XCTAssertEqual(box.players[runner]?.rushUsage?.receiverSweeps?.yards, runs.reduce(0) { $0 + $1.yards })
        XCTAssertTrue(play.film(name: String.init).result.contains("fumble"))
        XCTAssertFalse(box.events.filter { $0.kind == .offensivePenalty }.contains { $0.receiverMotion != nil })
    }

    func testSnapCreditsTheActualPerimeterBlockerEvenWhenForceStaysOutside() throws {
        var league = Career(seed: 962003)
        try league.acceptJob(league.openings[0])
        var won = 0, lost = 0, fakes = 0
        for fixture in league.schedule.prefix(24) {
            let home = league.weeklyPlan(for: fixture.home, against: fixture.away).team
            let away = league.weeklyPlan(for: fixture.away, against: fixture.home).team
            var game = try FootballGame(home: home, away: away, seed: 962003 * 5141 + UInt64(fixture.id))
            let book = game.finish()
            var counts = [Int: Int]()
            for play in book.events where play.kind == .run || play.kind == .fumble {
                guard play.attack != nil, play.pass == nil, play.carrierID != nil, play.offensiveUnit.count == 11 else { continue }
                for blocker in play.offensiveUnit[2...6] { counts[blocker, default: 0] += 1 }
                guard let motion = play.receiverMotion else { continue }
                if !motion.handoff { fakes += 1; continue }
                let lead = try XCTUnwrap(motion.blockerID)
                XCTAssertTrue(play.offensiveUnit[7...10].contains(lead))
                counts[lead, default: 0] += 1
                if try XCTUnwrap(motion.sealed) { won += 1 } else { lost += 1 }
            }
            for (id, line) in book.players {
                XCTAssertEqual(line.film?.assignments?.blocks ?? 0, counts[id, default: 0])
            }
        }
        XCTAssertGreaterThan(won, 0)
        XCTAssertGreaterThan(lost, 0)
        XCTAssertGreaterThan(fakes, 0)
    }
}
