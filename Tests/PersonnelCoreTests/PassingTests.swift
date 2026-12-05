import XCTest
@testable import PersonnelCore

final class PassingTests: XCTestCase {
    private func matchup() -> PassMatchup {
        let skills = Skills(power: 72, speed: 67, technique: 73, awareness: 70, hands: 74, stamina: 79)
        let style = Tendencies(vertical: 0.88, risk: 0.54, patience: 0.67)
        let qb = Athlete(id: 1, name: "Eli Mercer", position: .qb, age: 22, skills: skills, style: style)
        let wr = Athlete(id: 2, name: "Felix Wynn", position: .wr, age: 24, skills: skills, style: style)
        let back = Athlete(id: 3, name: "Silas Price", position: .rb, age: 26, skills: skills, style: style)
        return PassMatchup(quarterback: qb, receiver: wr, outlet: back, protection: 70,
                           rush: 70, coverage: 70, attack: .spread, shell: .disguise)
    }

    private func series(_ matchup: PassMatchup, count: Int = 8_192) -> [PassEvidence] {
        (0..<count).map { Passing.resolve(matchup, seed: UInt64($0)) }
    }

    func testSecondRushCanCloseEscapeAndScrambleCanBeatTheFirstTenYards() throws {
        var pass = matchup()
        pass.quarterback.skills.speed = 92
        let trapped = QuarterbackEscape(interiorFirst: false, edge: 2.1, inside: 2.21, extra: .infinity,
            pressure: 2.1, matchup: pass, firstRusher: nil)
        let open = QuarterbackEscape(interiorFirst: false, edge: 2.1, inside: 3.6, extra: .infinity,
            pressure: 2.1, matchup: pass, firstRusher: nil)
        XCTAssertFalse(trapped.clearsRush(qb: pass.quarterback, sawPressure: true, draw: 0))
        XCTAssertTrue(open.clearsRush(qb: pass.quarterback, sawPressure: true, draw: 0))
        pass.interiorRush = (64, 78)
        let runs = series(pass).filter { $0.result == .scrambled }
        XCTAssertTrue(runs.contains { $0.yards >= 20 })
        XCTAssertTrue(runs.contains { $0.yards <= 4 })
        for play in runs {
            XCTAssertTrue(play.pressured)
            XCTAssertGreaterThan(play.actionTime, play.pressureTime)
            XCTAssertNil(play.target)
            XCTAssertEqual(play.scrambleLane, play.rushLane == .edge ? .interior : .edge)
        }
        var play = try XCTUnwrap(runs.first)
        XCTAssertEqual(try PropertyListDecoder().decode(PassEvidence.self, from: PropertyListEncoder().encode(play)), play)
        play.scrambleLane = nil
        let old = try PropertyListDecoder().decode(PassEvidence.self, from: PropertyListEncoder().encode(play))
        XCTAssertNil(old.scrambleLane)
        pass.yardsToGoal = 3
        XCTAssertTrue(series(pass).filter { $0.result == .scrambled }.allSatisfy { $0.yards <= 3 })
    }

    func testScrambleFilmCreditsAnOnFieldSafetyAndKeepsThePressureOnTheRusher() throws {
        let league = Career(seed: 64511)
        let names = league.filmNameLookup()
        var stops = 0
        for fixture in league.schedule.prefix(96) {
            var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away], seed: UInt64(614_000 + fixture.id))
            for event in game.finish().events {
                guard let passer = event.passerID, let pass = event.pass, pass.pressured, let tackler = pass.scrambleTacklerID else { continue }
                XCTAssertEqual(event.kind, .scramble)
                XCTAssertEqual(event.carrierID, passer)
                XCTAssertTrue(pass.pressured)
                XCTAssertEqual(event.defenderID, event.rusherID)
                XCTAssertTrue(event.defensiveUnit.suffix(2).contains(tackler))
                XCTAssertNotEqual(tackler, event.rusherID)
                XCTAssertLessThan(event.yards, 100 - event.spot)
                let restored = try PropertyListDecoder().decode(PlayEvent.self, from: PropertyListEncoder().encode(event))
                let film = restored.film(name: names)
                XCTAssertTrue(film.chart.contains(FilmFact(label: "Pursuit tackle", value: names(tackler))))
                XCTAssertTrue(film.chart.contains(FilmFact(label: "Escape lane", value: try XCTUnwrap(pass.scrambleLane).rawValue)))
                stops += 1
            }
        }
        XCTAssertGreaterThan(stops, 0)
    }

    func testHighSafetyCanEndAScrambleOnlyBeforeTheGoalLine() {
        let pass = matchup()
        let path = QuarterbackEscape(interiorFirst: true, edge: 4.0, inside: 2.2, extra: .infinity, pressure: 2.2,
                                    matchup: pass, firstRusher: nil)
        let safety = Career(seed: 64511).clubs[0].depth(at: .s)[0]
        var stops = 0
        for seed in UInt64(0)..<2048 {
            let open = path.gain(qb: pass.quarterback, cover: nil, safety: nil, shell: .quarters, distanceToGoal: 90, seed: seed)
            let covered = path.gain(qb: pass.quarterback, cover: nil, safety: safety, shell: .quarters, distanceToGoal: 90, seed: seed)
            XCTAssertLessThanOrEqual(covered.yards, open.yards)
            if let id = covered.tackler {
                XCTAssertEqual(id, safety.id)
                XCTAssertLessThan(covered.yards, open.yards)
                stops += 1
            }
            let goal = path.gain(qb: pass.quarterback, cover: nil, safety: safety, shell: .quarters, distanceToGoal: 4, seed: seed)
            XCTAssertLessThanOrEqual(goal.yards, 4)
            XCTAssertNil(goal.tackler)
        }
        XCTAssertGreaterThan(stops, 0)
    }

    func testVerticalQuarterbackTradesSacksForBigPlaysAndBenefitsFromPassProtection() {
        func outcomes(vertical: Double, protection: Double) -> (sacks: Int, explosives: Int) {
            var play = matchup()
            play.quarterback.style.vertical = vertical
            play.protection = protection
            play.rush = 78
            play.interiorRush = (protection, 78)
            play.holdsOutlet = false
            let dropbacks = series(play)
            return (dropbacks.filter { $0.result == .sacked }.count,
                    dropbacks.filter { $0.result == .caught && $0.yards >= 20 }.count)
        }

        let quick = outcomes(vertical: 0.18, protection: 58)
        let vertical = outcomes(vertical: 0.86, protection: 58)
        let protectedQuick = outcomes(vertical: 0.18, protection: 83)
        let protectedVertical = outcomes(vertical: 0.86, protection: 83)
        XCTAssertGreaterThan(vertical.sacks, quick.sacks)
        XCTAssertGreaterThan(vertical.explosives, quick.explosives)
        XCTAssertLessThan(protectedVertical.sacks, vertical.sacks)
        XCTAssertGreaterThan(protectedVertical.explosives, vertical.explosives)
        XCTAssertLessThan(protectedQuick.sacks, quick.sacks)
        XCTAssertGreaterThan(protectedVertical.explosives, protectedQuick.explosives)
    }

    func testAThreatShowingInsideCanStillLoseTheRaceToTheQuarterback() {
        var call = matchup()
        call.interiorRush = (70, 70)
        call.holdsOutlet = false
        call.interiorShade = true
        let showingInside = series(call).filter { $0.rushLane == .interior }.count
        call.interiorShade = false
        let showingEdge = series(call).filter { $0.rushLane == .interior }.count
        XCTAssertGreaterThan(showingInside, showingEdge)
        XCTAssertLessThan(showingInside, 8_192)
        XCTAssertGreaterThan(showingEdge, 0)
    }

    func testHelpingOnePassRushLaneLeavesTheOtherExposed() {
        for weakLane in [RushLane.interior, .edge] {
            var call = matchup()
            call.holdsOutlet = true
            call.protection = weakLane == .edge ? 52 : 85
            call.interiorRush = (weakLane == .interior ? 52 : 85, 78)
            call.rush = 78
            call.frontHelpLane = weakLane
            // Against a weak interior the difference in sacks is small, so read a wide sample (#246).
            let matched = series(call, count: 65_536)
            call.frontHelpLane = weakLane == .edge ? .interior : .edge
            let opposite = series(call, count: 65_536)
            XCTAssertLessThan(matched.filter(\.pressured).count, opposite.filter(\.pressured).count)
            XCTAssertLessThan(matched.filter { $0.result == .sacked }.count, opposite.filter { $0.result == .sacked }.count)
            XCTAssertTrue(matched.contains { $0.pickup?.boughtRelease == true })
            call.holdsOutlet = false
            let withoutHelp = series(call)
            call.frontHelpLane = weakLane
            XCTAssertEqual(series(call), withoutHelp)
        }
    }

    func testAHelperWhoChipsHisRusherReleasesAsALateOutlet() {
        var call = matchup()
        call.holdsOutlet = true
        call.rush = 80
        let plays = series(call)
        let outlets = plays.filter { $0.target == .outlet }
        // Only a helper who made contact gets out, and only once the chip is done.
        XCTAssertFalse(outlets.isEmpty)
        XCTAssertTrue(outlets.allSatisfy { $0.pickup?.madeContact == true && $0.actionTime >= 1.47 })
        XCTAssertTrue(plays.contains { $0.pickup?.madeContact == false && $0.result == .thrownAway })
        XCTAssertFalse(plays.contains { $0.pickup?.madeContact == false && $0.target == .outlet })
        // Without the helper the back is the usual checkdown, and the held-in call still throws it away more often.
        call.holdsOutlet = false
        let free = series(call)
        XCTAssertGreaterThan(free.filter { $0.target == .outlet }.count, outlets.count)
        XCTAssertGreaterThan(plays.filter { $0.result == .thrownAway }.count, free.filter { $0.result == .thrownAway }.count)
    }

    func testOnlyAnEdgeChipReleasesIntoARoute() {
        var edge = matchup()
        edge.holdsOutlet = true
        edge.rush = 80
        edge.interiorRush = (70, 80)
        edge.frontHelpLane = .edge
        let chips = series(edge)
        let released = chips.filter { $0.target == .outlet }
        XCTAssertFalse(released.isEmpty)
        for play in released {
            // He left the rusher only after the chip, and the film names the call.
            XCTAssertEqual(play.pickup?.madeContact, true)
            XCTAssertGreaterThanOrEqual(play.actionTime, play.pickup?.releasedAt ?? .infinity)
        }
        // A quick checkdown after the chip stays short of a full flat route (#3).
        let caughtEarly = released.filter { ($0.actionTime - ($0.pickup?.releasedAt ?? 0)) < 0.3 }
        XCTAssertFalse(caughtEarly.isEmpty)
        XCTAssertTrue(caughtEarly.allSatisfy { ($0.targetAirYards ?? 0) <= 4 })
    }

    func testABackHelpingInsideCheckReleasesOnlyWhenTheLinemanHasHisMan() {
        var call = matchup()
        call.holdsOutlet = true
        call.frontHelpLane = .interior
        // A guard who handles the tackle lets the back leave after his chip; one being beaten keeps him in (#300).
        call.interiorRush = (90, 62)
        let handled = series(call)
        call.interiorRush = (44, 92)
        let beaten = series(call)
        let handledReleases = handled.filter { $0.pickup?.releasedAt != nil }
        XCTAssertFalse(handledReleases.isEmpty)
        XCTAssertGreaterThan(handledReleases.count, beaten.filter { $0.pickup?.releasedAt != nil }.count)
        for play in handled.filter({ $0.target == .outlet }) {
            XCTAssertEqual(play.pickup?.madeContact, true)
            XCTAssertGreaterThanOrEqual(play.actionTime, play.pickup?.releasedAt ?? .infinity)
        }
        XCTAssertLessThan(handled.filter { $0.result == .thrownAway }.count, beaten.filter { $0.result == .thrownAway }.count)
        // A helper who never touched anyone still stays in.
        XCTAssertFalse(handled.contains { $0.pickup?.madeContact == false && $0.pickup?.releasedAt != nil })
    }

    func testAThreatCanArriveWhileTheQuarterbackIsFinishingHisThrow() {
        var pass = matchup()
        pass.interiorRush = (52, 91)
        let plays = series(pass)
        let releases = plays.filter { $0.releasedUnderPressure == true }
        XCTAssertFalse(releases.isEmpty)
        for play in releases {
            XCTAssertTrue(play.pressured)
            XCTAssertNotNil(play.target)
            XCTAssertGreaterThan(play.actionTime, play.pressureTime)
            XCTAssertNotEqual(play.result, .sacked)
        }
        let sacks = plays.filter { $0.result == .sacked }
        XCTAssertFalse(sacks.isEmpty)
        for play in sacks {
            XCTAssertGreaterThan(play.actionTime, play.pressureTime)
            XCTAssertEqual(play.decisionTime, play.pressureTime)
            XCTAssertNil(play.target)
        }
    }

    func testAnInsideRushCompetesWithTheQuarterbacksReleaseAndTheEdgeChip() {
        var weak = matchup()
        weak.interiorRush = (44, 92)
        weak.holdsOutlet = false
        var strong = weak
        strong.interiorRush = (91, 92)
        var quick = weak
        quick.quarterback.style.vertical = 0.08
        var help = weak
        help.holdsOutlet = true
        var insideWins = 0, strongWins = 0, quickWins = 0, insideThroughChip = 0
        for seed in UInt64(0)..<2048 {
            let base = Passing.resolve(weak, seed: seed), better = Passing.resolve(strong, seed: seed)
            let early = Passing.resolve(quick, seed: seed), chip = Passing.resolve(help, seed: seed)
            XCTAssertGreaterThanOrEqual(better.pressureTime, base.pressureTime)
            XCTAssertEqual(early.pressureTime, base.pressureTime)
            if base.pressured && base.rushLane == .interior {
                insideWins += 1
                XCTAssertEqual(chip.pressureTime, base.pressureTime)
                XCTAssertTrue(chip.pressured)
                if chip.pickup?.madeContact == true { insideThroughChip += 1 }
            }
            if better.pressured && better.rushLane == .interior { strongWins += 1 }
            if early.pressured && early.rushLane == .interior { quickWins += 1 }
        }
        XCTAssertGreaterThan(insideWins, strongWins)
        XCTAssertGreaterThan(insideWins, quickWins)
        XCTAssertGreaterThan(insideThroughChip, 0)
    }

    func testPickupCanSaveTheReadAndCostsTheOutletEvenWhenItMisses() {
        var weak = matchup()
        weak.holdsOutlet = true
        weak.outlet.skills.power = 41
        var strong = weak
        strong.outlet.skills.power = 91
        var released = strong
        released.holdsOutlet = false
        var weakReleased = released
        weakReleased.outlet.skills.power = 41
        var sacksSaved = 0, deepReadsSaved = 0, missedCheckdowns = 0
        for seed in UInt64(0)..<2_048 {
            let first = Passing.resolve(weak, seed: seed), second = Passing.resolve(strong, seed: seed)
            let outlet = Passing.resolve(released, seed: seed)
            XCTAssertEqual(outlet, Passing.resolve(weakReleased, seed: seed))
            XCTAssertNil(outlet.pickup)
            XCTAssertEqual(second.pickup?.playerID, strong.outlet.id)
            XCTAssertEqual(second.pickup?.boughtRelease, outlet.pressured && !second.pressured)
            // A helper leaves the pocket only after a chip he actually made (#246).
            if second.target == .outlet { XCTAssertTrue(second.pickup?.madeContact == true && second.actionTime >= 1.47) }
            XCTAssertGreaterThanOrEqual(second.pressureTime, first.pressureTime)
            if first.result == .sacked && second.result != .sacked { sacksSaved += 1 }
            if second.lookedDeep && second.pickup?.boughtRelease == true { deepReadsSaved += 1 }
            if second.pickup?.madeContact == false && outlet.target == .outlet { missedCheckdowns += 1 }
        }
        XCTAssertGreaterThan(sacksSaved, 0)
        XCTAssertGreaterThan(deepReadsSaved, 0)
        XCTAssertGreaterThan(missedCheckdowns, 0)
    }

    func testSteppingUpTheSafetyOpensDeepWindowsWithTheSameProtection() {
        let protected = matchup()
        var reducedHelp = protected
        reducedHelp.safetyInRunSupport = true
        var gained = 0
        for seed in 0..<2_048 {
            let covered = Passing.resolve(protected, seed: UInt64(seed))
            let exposed = Passing.resolve(reducedHelp, seed: UInt64(seed))
            XCTAssertEqual(covered.lookedDeep, exposed.lookedDeep)
            XCTAssertEqual(covered.pressureTime, exposed.pressureTime)
            if covered.lookedDeep && !covered.separated && exposed.separated {
                gained += 1
                XCTAssertTrue(exposed.matchupNote?.contains("opened behind the safety") == true)
            }
            if !covered.lookedDeep { XCTAssertEqual(covered.separated, exposed.separated) }
        }
        XCTAssertGreaterThan(gained, 0)
    }

    func testTheOutletAndDeepDefenderCanWinTheirOwnAssignments() {
        var base = matchup()
        base.holdsOutlet = false
        var primary = base.receiver, safety = base.receiver, underneath = base.outlet
        primary.position = .cb; primary.id = 4
        safety.position = .s; safety.id = 5
        underneath.position = .lb; underneath.id = 6
        base.duties = CoverageDuties(short: primary, deep: safety, outlet: underneath)
        var covered = base
        covered.duties?.outlet.skills.technique = 99
        covered.duties?.outlet.skills.awareness = 99
        covered.duties?.outlet.skills.speed = 99
        var deep = base
        deep.duties?.deep.skills.technique = 99
        deep.duties?.deep.skills.speed = 99
        var closed = 0, brokeUp = 0, downfield = 0, passedUp = 0
        for seed in UInt64(0)..<4_096 {
            let old = Passing.resolve(base, seed: seed), short = Passing.resolve(covered, seed: seed)
            let top = Passing.resolve(deep, seed: seed)
            XCTAssertEqual(old.pressureTime, short.pressureTime)
            XCTAssertEqual(old.pressureTime, top.pressureTime)
            if old.target == .outlet && short.target != .outlet {
                // A passer who stayed on a covered first read only checks down to an outlet he sees open.
                XCTAssertTrue(old.outletCoverage?.open == true)
                XCTAssertFalse(old.pressured)
                XCTAssertNil(old.secondRead)
                passedUp += 1
            } else if old.target == .outlet {
                XCTAssertEqual(short.outletCoverage?.defenderID, underneath.id)
                if old.outletCoverage?.open == true && short.outletCoverage?.open == false { closed += 1 }
                if old.result == .caught && short.result != .caught { brokeUp += 1 }
            } else { XCTAssertEqual(old, short) }
            if old.lookedDeep {
                XCTAssertEqual(top.deepSafetyID, safety.id)
                if old.separated && !top.separated { downfield += 1 }
            } else { XCTAssertEqual(old, top) }
        }
        XCTAssertGreaterThan(closed, 0)
        XCTAssertGreaterThan(brokeUp, 0)
        XCTAssertGreaterThan(downfield, 0)
        XCTAssertGreaterThan(passedUp, 0)
    }

    func testSameRushExposesDeepPreferenceAndRewardsProtection() {
        var weak = matchup()
        weak.protection = 49
        var strong = weak
        strong.protection = 88
        var quick = weak
        quick.quarterback.style.vertical = 0.10
        let weakResults = series(weak)
        let strongResults = series(strong)
        let quickResults = series(quick)
        let sacks = { (plays: [PassEvidence]) in plays.filter { $0.result == .sacked }.count }
        XCTAssertGreaterThan(sacks(weakResults), sacks(strongResults))
        XCTAssertGreaterThan(sacks(weakResults), sacks(quickResults))
        XCTAssertGreaterThan(sacks(quickResults), 0)
        XCTAssertGreaterThan(strongResults.filter { $0.yards >= 20 }.count, weakResults.filter { $0.yards >= 20 }.count)
        XCTAssertEqual(weakResults.map(\.lookedDeep), strongResults.map(\.lookedDeep))
        for snap in weakResults where snap.result == .sacked {
            XCTAssertTrue(snap.pressured)
            XCTAssertLessThanOrEqual(snap.pressureTime, snap.actionTime)
        }
    }

    func testAbilityAndSurroundingsChangeIndependentPartsOfThePlay() {
        let base = matchup()
        let control = series(base)
        var accurate = base
        accurate.quarterback.skills.technique += 14
        let placed = series(accurate)
        XCTAssertEqual(control.map(\.pressured), placed.map(\.pressured))
        XCTAssertGreaterThan(placed.filter { $0.result == .caught }.count, control.filter { $0.result == .caught }.count)

        var alert = base
        alert.quarterback.skills.awareness += 15
        XCTAssertLessThan(series(alert).filter { $0.result == .sacked }.count, control.filter { $0.result == .sacked }.count)

        var fast = base
        fast.receiver.skills.speed += 20
        XCTAssertGreaterThan(series(fast).filter(\.separated).count, control.filter(\.separated).count)

        var capped = base
        capped.shell = .quarters
        XCTAssertLessThan(series(capped).filter { $0.separated && $0.lookedDeep }.count,
                          control.filter { $0.separated && $0.lookedDeep }.count)
    }

    func testRosterSizeAndPersistentDepthOrder() throws {
        var random = RandomSource(seed: 17)
        var club = RosterFactory.club(id: 0, name: "Lake City", firstPlayerID: 1, random: &random)
        XCTAssertEqual(club.players.count, 53)
        XCTAssertEqual(Set(club.players.map(\.id)).count, 53)
        let backup = club.depth(at: .qb)[1]
        let others = club.depth(at: .wr)
        club.move(backup.id, to: 0)
        XCTAssertEqual(club.depth(at: .qb).first?.id, backup.id)
        XCTAssertEqual(club.depth(at: .wr), others)
        let stored = try JSONEncoder().encode(club)
        XCTAssertEqual(try JSONDecoder().decode(GameClub.self, from: stored), club)
    }

    func testAggressiveCoverageWinsEarlyAndCanLoseDownfield() {
        var patient = matchup()
        patient.cornerAggression = 0.12
        var aggressive = patient
        aggressive.cornerAggression = 0.9
        let cushion = series(patient)
        let jump = series(aggressive)
        XCTAssertEqual(jump.map(\.lookedDeep), cushion.map(\.lookedDeep))
        XCTAssertLessThan(jump.filter { !$0.lookedDeep && $0.separated }.count,
                          cushion.filter { !$0.lookedDeep && $0.separated }.count)
        XCTAssertGreaterThan(jump.filter { $0.lookedDeep && $0.separated }.count,
                             cushion.filter { $0.lookedDeep && $0.separated }.count)
        var containing = patient
        containing.edgeWidth = 0.1
        var wide = patient
        wide.edgeWidth = 0.9
        let tightRush = series(containing), wideRush = series(wide)
        XCTAssertGreaterThan(wideRush.filter(\.pressured).count, tightRush.filter(\.pressured).count)
        XCTAssertGreaterThan(wideRush.filter { $0.result == .scrambled }.count, tightRush.filter { $0.result == .scrambled }.count)
    }
}
