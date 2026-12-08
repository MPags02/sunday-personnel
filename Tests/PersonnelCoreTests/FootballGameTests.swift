import XCTest
@testable import PersonnelCore

final class FootballGameTests: XCTestCase {
    private func clubs() -> (GameClub, GameClub) {
        var source = RandomSource(seed: 12)
        let home = RosterFactory.club(id: 0, name: "Lake City", firstPlayerID: 1, random: &source)
        let away = RosterFactory.club(id: 1, name: "Copper Bay", firstPlayerID: 101, random: &source)
        return (home, away)
    }

    func testTacklesMirrorWideSpeedWhileTightPowerAndInsideSetsStillNeedAnAnchor() throws {
        let (home, away) = clubs()
        let offensive = try AvailableRoster(home)
        for left in [true, false] {
            func formation(speed: Double, power: Double, width: Double, rushSpeed: Double) throws -> Formation {
                var rival = away
                for index in rival.players.indices where rival.players[index].position == .edge {
                    rival.players[index].style.vertical = width
                    rival.players[index].skills.speed = rushSpeed
                    rival.players[index].skills.power = 75
                }
                var unit = offensive.offensiveUnit(twoEnds: false, wear: [:])
                let side = left ? 2 : 6
                unit[side].skills.speed = speed
                unit[side].skills.power = power
                return try Formation(attackers: offensive, defenders: AvailableRoster(rival), nickel: true, heavy: false,
                                     targetDraw: 0.2, leftEdge: left, offensiveWear: [:], defensiveWear: [:], selectedOffense: unit)
            }
            let slow = try formation(speed: 40, power: 75, width: 0.9, rushSpeed: 91)
            let quick = try formation(speed: 75, power: 75, width: 0.9, rushSpeed: 91)
            let tight = try formation(speed: 40, power: 75, width: 0.1, rushSpeed: 60)
            let tightQuick = try formation(speed: 75, power: 75, width: 0.1, rushSpeed: 60)
            let tightWeak = try formation(speed: 75, power: 45, width: 0.1, rushSpeed: 60)
            XCTAssertEqual(slow.edgeMatchup.blocker.id, slow.offense[left ? 2 : 6].id)
            XCTAssertEqual(slow.edgeMatchup.rusher.id, slow.defense[left ? 3 : 0].id)
            XCTAssertGreaterThan(quick.edgeMatchup.protection - slow.edgeMatchup.protection, 7)
            XCTAssertLessThan(tightQuick.edgeMatchup.protection - tight.edgeMatchup.protection, 1)
            XCTAssertGreaterThan(tightQuick.edgeMatchup.protection - tightWeak.edgeMatchup.protection, 9)
            XCTAssertEqual(slow.interiorMatchup(overCenter: false).protection, quick.interiorMatchup(overCenter: false).protection)
        }
    }

    func testCoachRespondsToTheOffensesOwnDropbacksAcrossPossessions() throws {
        var (home, away) = clubs()
        home.plan.offense = .spread
        away.plan.offense = .protected
        home.plan.adaptation = 1
        away.plan.adaptation = 1
        home.plan.extraProtection = 0.10
        away.plan.extraProtection = 0.15
        var afterLongDrive = 0
        var emptyResponses = 0
        var responses: Set<String> = []
        for seed in 1...48 {
            var match = try FootballGame(home: home, away: away, seed: UInt64(seed))
            var history = [Int: [PlayEvent]]()
            for event in match.finish().events {
                guard event.pass != nil else {
                    XCTAssertNil(event.pressureResponse)
                    continue
                }
                let recent = history[event.offenseID, default: []]
                let pressures = recent.filter { $0.pass?.pressured == true && $0.pass?.screen == nil }
                XCTAssertEqual(event.pressureResponse != nil, pressures.count >= ReceivingPlay.pressuresBeforeAnswer)
                if let call = event.pressureResponse {
                    responses.insert(call.rawValue)
                    XCTAssertEqual(event.extraBlocker, call != .quickRelease)
                    if event.emptyBackfield {
                        emptyResponses += 1
                        XCTAssertEqual(call, .quickRelease)
                    }
                    if call == .quickRelease {
                        XCTAssertEqual(event.attack, .quick)
                    } else if let pass = event.pass {
                        let protected: RushLane = call == .protectInside ? .interior : .edge
                        // A twist after the snap carries the repeated rusher into the other lane (#310).
                        let lane: RushLane = pass.stunt == nil ? protected : (protected == .interior ? .edge : .interior)
                        let firstFrontRusher = pass.blitz?.arrivedFirst == true ? pass.blitz?.displaced?.rusherID : event.rusherID
                        let leadingEdge = pass.rushLane == .interior ? pass.otherRush?.rusherID : firstFrontRusher
                        let insideRusher = pass.rushLane == .interior ? firstFrontRusher : pass.otherRush?.rusherID
                        // The call answers the near edge, who stays near even when the far edge got home first.
                        let nearEdge = pass.farEdgeLed == true ? pass.oppositeEdge?.rusherID : leadingEdge
                        // The inside call answers the near defensive tackle, who trails when the second got home first (#430).
                        let nearInside = pass.secondInteriorLed == true ? pass.oppositeInterior?.rusherID : insideRusher
                        let repeatedRusher = try XCTUnwrap(lane == .interior ? nearInside : nearEdge)
                        XCTAssertTrue(event.defensiveUnit.contains(repeatedRusher))
                        let previousLosses = pressures.filter {
                            $0.rusherID == repeatedRusher && $0.pickupOpponentID != repeatedRusher && $0.pass?.blitz?.arrivedFirst != true
                        }
                        XCTAssertGreaterThanOrEqual(previousLosses.count, 2)
                    }
                    if let previous = recent.last, event.id - previous.id > 14 { afterLongDrive += 1 }
                    let film = event.film(name: String.init)
                    XCTAssertTrue(film.chart.contains(FilmFact(label: "Protection adjustment", value: call.rawValue)))
                }
                history[event.offenseID] = Array((recent + [event]).suffix(5))
            }
        }
        XCTAssertEqual(responses, Set([PressureResponse.quickRelease, .protectInside, .protectEdge].map(\.rawValue)))
        XCTAssertGreaterThan(afterLongDrive, 0)
        XCTAssertGreaterThan(emptyResponses, 0)
    }

    func testProtectionShareRespectsCoachPreferencesAndLegacySchemeDefaults() {
        var plan = clubs().0.plan
        plan.offense = .protected
        plan.extraProtection = nil
        XCTAssertEqual(plan.baseProtectionShare, 0.77)
        XCTAssertEqual(plan.protectionShare(for: .quick), 0.20)
        plan.extraProtection = 0.13
        XCTAssertEqual(plan.baseProtectionShare, 0.13)
        XCTAssertEqual(plan.protectionShare(for: .quick), 0.13)
    }

    func testRecordedChipContactDoesNotTurnLegacyCallsIntoConfirmedHelp() throws {
        var old = ProAssignments()
        old.soloSets = 9; old.aidedSets = 4
        let data = try JSONEncoder().encode(old)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("chipContact"))
        var mixed = try JSONDecoder().decode(ProAssignments.self, from: data)
        XCTAssertEqual(mixed.passSetHelp, "9/13 sets with no chip assigned · contact uncharted")
        var new = ProAssignments()
        new.soloSets = 6; new.aidedSets = 2
        new.chipContact = ChipContact()
        new.chipContact?.record(true); new.chipContact?.record(false)
        XCTAssertEqual(new.passSetHelp, "7/8 charted pass sets without chip contact · 1 missed chip")
        mixed.add(new)
        XCTAssertEqual(mixed.passSetHelp, "16/17 charted pass sets without chip contact · 1 missed chip · 4 other chips uncharted")
        XCTAssertEqual(try JSONDecoder().decode(ProAssignments.self, from: JSONEncoder().encode(mixed)), mixed)
    }

    func testTheChipAndFirstPressureCanHaveDifferentOpponents() throws {
        var (home, away) = clubs()
        home.plan.extraProtection = 0.90
        let inactive = try XCTUnwrap(away.players.firstIndex { $0.position == .dt })
        away.players[inactive].weeksOut = 3
        let players = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
        var insideWins = 0, splitPickups = 0, savedInsideFirst = 0, interiorPickups = 0, missedChips = 0
        for seed in 1...12 {
            var match = try FootballGame(home: home, away: away, seed: UInt64(seed))
            let game = match.finish()
            var pressures: [Int: Int] = [:], sets: [Int: Int] = [:], helped: [Int: Int] = [:], contacts: [Int: Int] = [:]
            for play in game.events {
                guard let pass = play.pass else { continue }
                let other = try XCTUnwrap(pass.otherRush)
                let rusher = try XCTUnwrap(play.rusherID)
                let insideFirst = pass.rushLane == .interior
                let front: RushAssignment
                if let displaced = pass.blitz?.displaced { front = displaced }
                else { front = RushAssignment(blockerID: try XCTUnwrap(play.blockerID), rusherID: rusher) }
                let leading = insideFirst ? other : front
                let leadingInside = insideFirst ? front : other
                // Both defensive tackles' duels are charted (#430). The back's inside help goes to the near one.
                let insides = [leadingInside] + (pass.oppositeInterior.map { [$0] } ?? [])
                let inside = pass.secondInteriorLed == true ? try XCTUnwrap(pass.oppositeInterior) : leadingInside
                // Blockers keep their lanes. A twist sends the near end inside and the tackle outside after the snap (#310).
                let ends = [play.defensiveUnit[0], play.defensiveUnit[3]], tackles = Array(play.defensiveUnit[1...2])
                // Both tackle-edge duels are charted. The back's help goes to the near edge.
                let edges = [leading] + (pass.oppositeEdge.map { [$0] } ?? [])
                let edge = pass.farEdgeLed == true ? try XCTUnwrap(pass.oppositeEdge) : leading
                if pass.screen == nil { XCTAssertEqual(edges.count, 2) }
                for duel in edges {
                    XCTAssertTrue([play.offensiveUnit[2],play.offensiveUnit[6]].contains(duel.blockerID))
                    let twisted = pass.stunt != nil && duel.rusherID == edge.rusherID
                    XCTAssertTrue((twisted ? tackles : ends).contains(duel.rusherID))
                    sets[duel.blockerID, default: 0] += 1
                }
                for duel in insides {
                    XCTAssertTrue(play.offensiveUnit[3...5].contains(duel.blockerID))
                    let twisted = pass.stunt != nil && duel.rusherID == inside.rusherID
                    XCTAssertTrue((twisted ? ends : tackles).contains(duel.rusherID))
                    XCTAssertNotEqual(duel.rusherID, away.players[inactive].id)
                    sets[duel.blockerID, default: 0] += 1
                }
                if let blocker = pass.blitz?.blockerID { sets[blocker, default: 0] += 1 }
                if let first = play.chartedPressureRusherID { pressures[first, default: 0] += 1 }
                for additional in play.additionalPressureParticipants { pressures[additional.rusherID, default: 0] += 1 }
                if insideFirst && pass.pressured { insideWins += 1 }
                if let chip = pass.pickup, pass.blitz?.helperPicksUp != true {
                    let assigned = chip.lane == .interior ? inside : edge
                    if chip.lane == .interior {
                        XCTAssertEqual(players[chip.playerID]?.position, .rb)
                        interiorPickups += 1
                    }
                    helped[assigned.blockerID, default: 0] += 1
                    if chip.madeContact { contacts[assigned.blockerID, default: 0] += 1 } else { missedChips += 1 }
                    XCTAssertEqual(play.pickupOpponentID, assigned.rusherID)
                    if assigned.rusherID != rusher && play.chartedPressureRusherID == rusher && chip.madeContact && pass.blitz?.arrivedFirst != true {
                        splitPickups += 1
                        let film = play.film(name: String.init, focus: .pickups)
                        XCTAssertTrue(film.credits.contains(FilmFact(label: "Pressure", value: String(rusher))))
                        // A rusher can reach the passer while still engaged after the chip bought the read its time.
                        let result = chip.boughtRelease ? "bought time" : "contact"
                        XCTAssertTrue(film.credits.contains(FilmFact(label: "Pickup", value: "\(chip.playerID) vs. \(assigned.rusherID) · \(result)")))
                    }
                    if chip.boughtRelease && insideFirst { savedInsideFirst += 1 }
                }
            }
            for (id, line) in game.players {
                XCTAssertEqual(line.pressures, pressures[id, default: 0])
                XCTAssertEqual(line.film?.passBlocks ?? 0, sets[id, default: 0])
                XCTAssertEqual(line.film?.assignments?.aidedSets ?? 0, helped[id, default: 0])
                XCTAssertEqual(line.film?.assignments?.chipContact?.made ?? 0, contacts[id, default: 0])
                XCTAssertEqual(line.film?.assignments?.chipContact?.missed ?? 0, helped[id, default: 0] - contacts[id, default: 0])
            }
        }
        XCTAssertGreaterThan(insideWins, 0)
        XCTAssertGreaterThan(splitPickups, 0)
        XCTAssertGreaterThan(missedChips, 0)
        XCTAssertGreaterThan(interiorPickups, 0)
        XCTAssertGreaterThan(savedInsideFirst, 0)
    }

    func testArchivedEdgePickupRetainsItsOriginalCreditWithoutInteriorAssignments() throws {
        let (home, away) = clubs()
        var game = try FootballGame(home: home, away: away, seed: 504)
        let play = try XCTUnwrap(game.finish().events.first { $0.pass?.pickup?.lane == .edge && $0.pass?.rushLane == .edge && $0.pass?.blitz == nil })
        var archive = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(play)) as? [String: Any])
        var evidence = try XCTUnwrap(archive["pass"] as? [String: Any])
        evidence.removeValue(forKey: "rushLane")
        evidence.removeValue(forKey: "otherRush")
        for key in ["farEdge", "farEdgeLed", "oppositeEdge", "secondInterior", "secondInteriorLed", "oppositeInterior"] {
            evidence.removeValue(forKey: key)
        }
        var pickup = try XCTUnwrap(evidence["pickup"] as? [String: Any])
        pickup.removeValue(forKey: "lane")
        pickup.removeValue(forKey: "opponentID")
        evidence["pickup"] = pickup
        archive["pass"] = evidence
        let restored = try JSONDecoder().decode(PlayEvent.self, from: JSONSerialization.data(withJSONObject: archive))
        XCTAssertNil(restored.pass?.rushLane)
        XCTAssertEqual(restored.pickupOpponentID, play.rusherID)
        var record = GameRecord(homeID: home.id, awayID: away.id)
        record.append(restored)
        XCTAssertEqual(record.players.values.reduce(0) { $0 + ($1.film?.passBlocks ?? 0) }, 1)
        XCTAssertEqual(record.players.values.reduce(0) { $0 + ($1.film?.rushOpportunities ?? 0) }, 1)
    }

    func testOrdinaryRunTimingIsCountedOnceForEveryBlockingLook() throws {
        let team = clubs().0
        var back = try XCTUnwrap(team.depth(at: .rb).first)
        back.style.patience = 0.5
        back.skills.awareness = 65
        for zone in [false, true] {
            for space in [0.10, 0.40, 0.90] {
                var sum = 0.0
                for i in 0..<1000 {
                    let read = RunRead(space: space, zone: zone, back: back, draw: (Double(i) + 0.5) / 1000)
                    let gain = read.timingYards(zone: zone)
                    XCTAssertEqual(gain > 0, read.pressed == (read.lane == .developing))
                    sum += gain
                }
                XCTAssertEqual(sum / 1000, 0, accuracy: 0.001)
            }
        }
    }

    func testAssignmentsReconcileToLivePlaysWithAcceptedPenaltiesExcluded() throws {
        var (home, away) = clubs()
        home.plan.offense = .zone
        away.plan.offense = .protected
        var fouls = 0, checkdownThrows = 0, deepSafetyReads = 0
        var tackleOutcomes = Set<Bool>()
        for seed in 1...12 {
            var match = try FootballGame(home: home, away: away, seed: UInt64(seed))
            let game = match.finish()
            let runs = game.events.filter { $0.kind == .run || ($0.kind == .fumble && $0.passerID == nil) }
            let receiverHandoffs = runs.filter { $0.receiverMotion?.handoff == true }
            XCTAssertTrue(receiverHandoffs.allSatisfy { $0.rushingType == .handoff && $0.runRead == nil })
            let backfieldHandoffs = runs.filter {
                $0.receiverMotion?.handoff != true && ($0.rushingType == .handoff || $0.rushingType == .optionGive)
            }
            let quarterbackCarries = runs.filter { $0.rushingType == .optionKeep || $0.rushingType == .sneak }
            XCTAssertEqual(backfieldHandoffs.count + quarterbackCarries.count + receiverHandoffs.count, runs.count)
            XCTAssertEqual(backfieldHandoffs.count, game.events.filter { $0.runRead != nil }.count)
            for run in backfieldHandoffs {
                let read = try XCTUnwrap(run.runRead)
                let concept = try XCTUnwrap(run.handoffConcept)
                let facts = run.film(name: { String($0) }).chart
                XCTAssertTrue(facts.contains(FilmFact(label: "Blocking", value: concept.rawValue + " · " + read.lane.label)))
                XCTAssertTrue(facts.contains(FilmFact(label: "Runner's read", value: read.decision)))
                if let contact = read.firstContact {
                    XCTAssertTrue(run.defensiveUnit.contains(contact.defenderID))
                    let result: String
                    if run.carriedTackleAcrossGoal { result = "through contact for TD" }
                    else if contact.escaped { result = "tackle broken" }
                    else if run.runRead?.openStop?.forcedOut == true && run.runRead?.openStop?.defenderID == contact.defenderID { result = "forced out" }
                    else if run.ranOutOfBounds == true { result = "contact before exit" }
                    else if run.kind == .fumble { result = "contact before fumble" }
                    else if run.points > 0 { result = "contact before score" }
                    else if run.readOption?.slid == true { result = "contact before slide" }
                    else if let helper = run.tackle?.assistID {
                        XCTAssertNotEqual(helper, contact.defenderID)
                        XCTAssertTrue(run.defensiveUnit.contains(helper))
                        result = (run.tackle?.shared == true ? "shared with " : "assisted by ") + String(helper)
                    } else { result = "tackle made" }
                    let cut = run.runRead?.openStop?.redirectedBy == contact.defenderID ? "forced the cut · " : ""
                    let gain = contact.yardsFromLine.map { " · \(run.yards - $0) yd after" } ?? ""
                    let block = contact.block.map { " vs \($0.blockerID)" } ?? ""
                    if let id = contact.block?.blockerID { XCTAssertTrue(run.offensiveUnit.contains(id)) }
                    XCTAssertTrue(facts.contains(FilmFact(label: "First contact", value: "\(contact.defenderID)\(block) · \(cut)\(result)\(gain)")))
                    tackleOutcomes.insert(contact.escaped)
                } else {
                    XCTAssertFalse(facts.contains { $0.label == "First contact" })
                }
            }
            let passes = game.events.filter { $0.pass != nil }
            let held = passes.filter { $0.extraBlocker == true }
            let helpers = Set(held.compactMap { $0.pass?.pickup?.playerID })
            let people = home.players + away.players
            let outlets = passes.filter { $0.pass?.target == .outlet }
            let deepSafeties = passes.filter { $0.pass?.deepSafetyID != nil }
            checkdownThrows += outlets.count
            deepSafetyReads += deepSafeties.count
            let checkdowns = game.players.values.compactMap { $0.film?.assignments?.checkdowns }
            XCTAssertEqual(checkdowns.reduce(0) { $0 + $1.targets }, outlets.count)
            let references = game.players.values.compactMap { $0.film?.assignments?.coverageReference }
            XCTAssertEqual(references.reduce(0) { $0 + $1.reads }, passes.count)
            XCTAssertEqual(references.reduce(0) { $0 + $1.expectedHundredths },
                           passes.reduce(0) { $0 + ($1.pass?.expectedFirstReadHundredths ?? 0) })
            XCTAssertEqual(checkdowns.reduce(0) { $0 + $1.catches }, outlets.filter { $0.kind == .completion }.count)
            XCTAssertEqual(checkdowns.reduce(0) { $0 + $1.picks }, outlets.filter { $0.kind == .interception }.count)
            for play in outlets {
                let defender = try XCTUnwrap(play.pass?.outletCoverage?.defenderID)
                XCTAssertNotEqual(defender, play.coverID)
                XCTAssertTrue(play.defensiveUnit.contains(defender))
                XCTAssertTrue(play.detail.contains(try XCTUnwrap(people.first { $0.id == defender }).name))
                if play.kind == .interception {
                    // A safety bracketing the checkdown receiver can reach the ball first and take it.
                    let bracketSafety = play.pass?.bracket?.safetyID
                    let bracketPick = bracketSafety != nil && play.pass?.catchPointDefenderID == bracketSafety
                    XCTAssertEqual(play.defenderID, bracketPick ? bracketSafety : defender)
                }
                XCTAssertNil(BoxStat.checkdowns.contribution(play, for: play.offenseID))
                XCTAssertEqual(BoxStat.checkdowns.contribution(play, for: play.offenseID == home.id ? away.id : home.id), 1)
            }
            for play in deepSafeties {
                XCTAssertNotEqual(play.pass?.deepSafetyID, play.runSupportID)
                XCTAssertEqual(play.pass?.deepSafetyID, play.coverID)
                XCTAssertEqual(people.first { $0.id == play.coverID }?.position, .s)
            }
            let backsAndEnds = people.filter { helpers.contains($0.id) && $0.position != .wr }
            XCTAssertEqual(Set(backsAndEnds.map(\.position)), [.rb, .te])
            for player in people where helpers.contains(player.id) {
                let snaps = held.filter { $0.pass?.pickup?.playerID == player.id }
                let chart = try XCTUnwrap(game.players[player.id]?.film?.assignments?.pickups)
                XCTAssertEqual(chart.sets, snaps.count)
                XCTAssertEqual(chart.contacts, snaps.filter { $0.pass?.pickup?.madeContact == true }.count)
                XCTAssertEqual(chart.releases, snaps.filter { $0.pass?.pickup?.boughtRelease == true }.count)
                for snap in snaps {
                    XCTAssertNotEqual(snap.firstReadID, player.id)
                    if player.position == .wr {
                        let personnel = try XCTUnwrap(snap.personnel)
                        let slot = try XCTUnwrap(snap.offensiveUnit.firstIndex(of: player.id))
                        if personnel.offenseSlots[slot] == .wr {
                            // A receiver aligned wide helps only when every eligible back or end is on the first read.
                            XCTAssertTrue(personnel.routeEligible(at: slot))
                            let available = snap.offensiveUnit.enumerated().compactMap { index, id in
                                (index == 1 || personnel.routeEligible(at: index)) && id != snap.firstReadID ? id : nil
                            }
                            XCTAssertFalse(people.contains {
                                available.contains($0.id) && ($0.position == .rb || $0.position == .te)
                            })
                        } else {
                            XCTAssertTrue([.rb, .te].contains(personnel.offenseSlots[slot]))
                        }
                    }
                    // He is thrown to only after a chip he made, once he has released (#246).
                    if snap.targetID == player.id {
                        XCTAssertEqual(snap.pass?.pickup?.madeContact, true)
                        XCTAssertEqual(snap.pass?.target, .outlet)
                    }
                    if snap.blockerID == player.id {
                        let blitz = try XCTUnwrap(snap.pass?.blitz)
                        XCTAssertTrue(blitz.arrivedFirst && blitz.helperPicksUp)
                        XCTAssertEqual(blitz.blockerID, player.id)
                        XCTAssertEqual(blitz.rusherID, snap.rusherID)
                    }
                }
                XCTAssertTrue(snaps.allSatisfy { $0.offensiveUnit.contains(player.id) && $0.detail.contains(player.name) })
                var two = PlayerLine()
                two.add(game.players[player.id]!); two.add(game.players[player.id]!)
                XCTAssertEqual(two.film?.assignments?.pickups?.sets, 2 * chart.sets)
                XCTAssertEqual(try JSONDecoder().decode(PlayerLine.self, from: JSONEncoder().encode(two)), two)
            }
            XCTAssertEqual(game.events.filter { BoxStat.pickups.contribution($0, for: $0.offenseID) == 1 }.count, held.count)
            XCTAssertTrue(held.allSatisfy { $0.pass?.pickup != nil })
            fouls += game.events.filter { $0.kind == .offensivePenalty || $0.kind == .defensivePenalty }.count
            let work = game.players.values.compactMap { $0.film?.assignments }
            XCTAssertEqual(work.reduce(0) { $0 + $1.carries }, runs.count)
            XCTAssertEqual(work.reduce(0) { $0 + $1.blocks }, runs.count * 5 + receiverHandoffs.count)
            XCTAssertEqual(work.reduce(0) { $0 + $1.runsFaced }, runs.count * 11)
            let wideZoneHandoffs = backfieldHandoffs.filter { $0.handoffConcept == .wideZone }
            XCTAssertEqual(work.reduce(0) { $0 + $1.wideZone }, wideZoneHandoffs.count * 17)
            let blockedBlitzes = passes.filter { $0.pass?.blitz?.blockerID != nil }.count
            let aided = passes.filter { $0.extraBlocker == true && $0.pass?.blitz?.helperPicksUp != true }.count
            let farDuels = passes.filter { $0.pass?.oppositeEdge != nil }.count
            // The second defensive tackle's duel (#430); his guard is never helped.
            let secondDuels = passes.filter { $0.pass?.oppositeInterior != nil }.count
            XCTAssertEqual(work.reduce(0) { $0 + $1.soloSets }, 2 * passes.count + farDuels + secondDuels + blockedBlitzes - aided)
            XCTAssertEqual(work.reduce(0) { $0 + $1.aidedSets }, aided)
            XCTAssertEqual(work.reduce(0) { $0 + $1.manReads }, passes.filter { $0.coverage == .press }.count)
            XCTAssertEqual(work.reduce(0) { $0 + $1.zoneReads }, passes.filter { $0.coverage != .press }.count)
            let blocking = game.players.values.compactMap { $0.film?.blockingReference }
            let rushing = game.players.values.compactMap { $0.film?.rushingReference }
            let blitzes = passes.compactMap { $0.pass?.blitz }
            XCTAssertEqual(blocking.reduce(0) { $0 + $1.sets }, 2 * passes.count + farDuels + secondDuels + blockedBlitzes)
            XCTAssertEqual(rushing.reduce(0) { $0 + $1.sets }, 2 * passes.count + farDuels + secondDuels + blitzes.count)
            let pressuredDropbacks = passes.filter { $0.pass?.chartedPressure == true }.count
            XCTAssertEqual(rushing.reduce(0) { $0 + $1.pressures }, pressuredDropbacks)
            let additionalPressures = passes.reduce(0) { $0 + $1.additionalPressureParticipants.count }
            XCTAssertEqual(game.players.values.reduce(0) { $0 + $1.pressures }, pressuredDropbacks + additionalPressures)
            let freeRush = passes.reduce(0.0) { sum, snap in
                guard let pass = snap.pass, let blitz = pass.blitz, blitz.blockerID == nil else { return sum }
                let reference = PressureReference(deep: pass.lookedDeep, helped: false, manPressure: true,
                                                  pressured: snap.chartedPressureRusherID == blitz.rusherID, lane: blitz.lane, unblocked: true,
                                                  threeStep: PressureReference.threeStep(snap, pass))
                return sum + reference.expected
            }
            XCTAssertEqual(blocking.reduce(0) { $0 + $1.expected } + freeRush, rushing.reduce(0) { $0 + $1.expected }, accuracy: 0.001)
            let id = try XCTUnwrap(runs.first?.defensiveUnit.first)
            let line = try XCTUnwrap(game.players[id])
            let defended = runs.filter { $0.defensiveUnit.contains(id) }.count
            XCTAssertEqual(line.film?.assignments?.runsFaced, defended)
            var season = PlayerLine()
            season.add(line)
            season.add(line)
            XCTAssertEqual(season.film?.assignments?.runsFaced, defended * 2)
            XCTAssertEqual(try JSONDecoder().decode(PlayerLine.self, from: JSONEncoder().encode(season)), season)
        }
        XCTAssertGreaterThan(fouls, 0)
        XCTAssertEqual(tackleOutcomes, [true, false])
        XCTAssertGreaterThan(checkdownThrows, 0)
        XCTAssertGreaterThan(deepSafetyReads, 0)
    }

    func testGamePaceAndBackfieldRotationAcrossGames() throws {
        var (home, away) = clubs()
        home.plan.offense = .zone
        away.plan.offense = .spread
        let backs = home.depth(at: .rb)
        var scrimmage = 0, starterCarries = 0, reserveCarries = 0, runs = 0, breakaways = 0
        for seed in 1...64 {
            var match = try FootballGame(home: home, away: away, seed: UInt64(seed))
            let result = match.finish()
            scrimmage += result.players.values.reduce(0) { $0 + $1.attempts + $1.sacksTaken + $1.rushes }
            starterCarries += result.players[backs[0].id]?.rushes ?? 0
            reserveCarries += backs.dropFirst().reduce(0) { $0 + (result.players[$1.id]?.rushes ?? 0) }
            for play in result.events where play.kind == .run {
                runs += 1
                if play.yards >= 40 { breakaways += 1 }
            }
        }
        let pace = Double(scrimmage) / 128
        XCTAssertTrue((55...68).contains(pace), "Offensive plays per team per game: \(pace)")
        XCTAssertGreaterThan(starterCarries, reserveCarries)
        XCTAssertGreaterThan(reserveCarries * 4, starterCarries)
        XCTAssertGreaterThan(breakaways, 0)
        XCTAssertLessThan(breakaways * 50, runs)

        let roster = try AvailableRoster(home)
        var tired = Dictionary(uniqueKeysWithValues: backs.map { ($0.id, 1.10) })
        tired[backs[1].id] = 0.91
        XCTAssertEqual(roster.unit([.rb], wear: tired)[0].id, backs[1].id)
        XCTAssertEqual(roster.unit([.rb], wear: [:])[0].id, backs[0].id)
        var shared = home
        for i in shared.players.indices where shared.players[i].position == .rb {
            shared.players[i].skills = backs[0].skills
        }
        let equalDepth = try AvailableRoster(shared)
        XCTAssertEqual(equalDepth.unit([.rb], wear: [backs[0].id: 0.90])[0].id, backs[1].id)
        for i in shared.players.indices where shared.players[i].position == .rb && shared.players[i].id != backs[0].id {
            shared.players[i].skills = Skills(power: 35, speed: 35, technique: 35, awareness: 35, hands: 35, stamina: 35)
        }
        let weakDepth = try AvailableRoster(shared)
        XCTAssertEqual(weakDepth.unit([.rb], wear: [backs[0].id: 0.90])[0].id, backs[0].id)
        for i in home.players.indices where home.players[i].position == .rb && home.players[i].id != backs[0].id {
            home.players[i].weeksOut = 3
        }
        let thin = try AvailableRoster(home)
        XCTAssertEqual(thin.unit([.rb], wear: tired)[0].id, backs[0].id)
    }

    func testDefensiveCoachChoosesRunSupportBeforeThePlayCall() throws {
        var (home, away) = clubs()
        home.plan.offense = .zone
        away.plan.defense = .press
        for adjustment in [0.0, 1.0] {
            away.plan.defensiveAdaptation = adjustment
            var supportedRuns = 0, supportedPasses = 0
            for seed in 1...32 {
                var match = try FootballGame(home: home, away: away, seed: UInt64(seed))
                var rushes = 0
                for play in match.finish().events where play.offenseID == home.id {
                    if let support = play.runSupportID {
                        XCTAssertGreaterThanOrEqual(rushes, 3)
                        XCTAssertTrue(play.defensiveUnit.contains(support))
                        XCTAssertEqual(BoxStat.runSupport.contribution(play, for: home.id), 1)
                        XCTAssertNil(BoxStat.runSupport.contribution(play, for: away.id))
                        if play.pass != nil { supportedPasses += 1 }
                        else { supportedRuns += 1 }
                    }
                    if play.kind == .run || play.kind == .fumble { rushes += 1 }
                }
            }
            if adjustment == 0 { XCTAssertEqual(supportedRuns + supportedPasses, 0) }
            else { XCTAssertGreaterThan(supportedRuns, 0); XCTAssertGreaterThan(supportedPasses, 0) }
        }
    }

    func testWeeklyCoverageAdjustmentsBelongToTheDefensiveCoordinator() throws {
        var game = Career(seed: 786)
        let home = game.openings[0], away = (home + 1) % 32
        try game.acceptJob(home)
        let index = try XCTUnwrap(game.staffOffice?.staffs[home].firstIndex { $0.role == .defense })
        let qb = try XCTUnwrap(game.clubs[away].players.firstIndex { $0.position == .qb })
        game.clubs[away].players[qb].style.vertical = 1
        game.clubs[home].plan.defense = .quarters
        game.clubs[home].plan.nickelRate = 0.5
        game.staffOffice?.staffs[home][index].adaptation = 90
        game.clubs[home].plan.adaptation = 0.1
        let first = game.weeklyPlan(for: home, against: away).team.plan
        game.clubs[home].plan.adaptation = 0.95
        XCTAssertEqual(first.nickelRate, game.weeklyPlan(for: home, against: away).team.plan.nickelRate)
        game.staffOffice?.staffs[home][index].adaptation = 10
        let last = game.weeklyPlan(for: home, against: away).team.plan
        XCTAssertLessThan(try XCTUnwrap(last.nickelRate), try XCTUnwrap(first.nickelRate))
        XCTAssertEqual(last.defensiveAdaptation, 0.1)
    }

    func testWatchingAndFastSimPlayTheSameGame() throws {
        let (home, away) = clubs()
        var watch = try FootballGame(home: home, away: away, seed: 193)
        var fast = watch
        var watched: [PlayEvent] = []
        while let event = watch.advance() { watched.append(event) }
        let result = fast.finish()
        XCTAssertTrue(result.final)
        XCTAssertEqual(watched, result.events)
        XCTAssertEqual(result, watch.record)
        XCTAssertNil(fast.advance())
        XCTAssertEqual(watched.map(\.id), Array(watched.indices))
    }

    func testFullGameAccountingAndClockAcrossSeasons() throws {
        let (home, away) = clubs()
        var gamesInOvertime = 0
        var points = 0
        var totalSnaps = 0
        var observed: Set<PlayKind> = []
        // A designed carry that loses the ball stays a run, so loose balls are counted separately.
        var looseCarries = 0
        var fairCatches = 0, coverageStops = 0
        for seed in 0..<160 {
            var game = try FootballGame(home: home, away: away, seed: UInt64(seed), playoff: true)
            let result = game.finish()
            XCTAssertNotEqual(result.homePoints, result.awayPoints)
            let plays = result.events
            let stops = plays.compactMap(\.puntStopID)
            let punts = plays.filter { $0.kind == .punt }
            XCTAssertEqual(punts.count, result.players.values.reduce(0) { $0 + ($1.punting?.punts ?? 0) })
            XCTAssertEqual(punts.reduce(0) { $0 + $1.yards }, result.players.values.reduce(0) { $0 + ($1.punting?.yards ?? 0) })
            XCTAssertEqual(stops.count, result.players.values.reduce(0) { $0 + ($1.puntStops ?? 0) })
            coverageStops += stops.count
            for punt in plays where punt.kind == .punt {
                if let stop = punt.puntStopID {
                    XCTAssertTrue(punt.offensiveUnit.contains(stop))
                    XCTAssertTrue(punt.defensiveUnit.contains(try XCTUnwrap(punt.returnerID)))
                    XCTAssertLessThan(try XCTUnwrap(punt.returnYards), 10)
                }
                if punt.detail.contains("fair catch") {
                    fairCatches += 1
                    let fairCatch = try XCTUnwrap(punt.puntFairCatch)
                    XCTAssertTrue(punt.defensiveUnit.contains(fairCatch.receiverID))
                    XCTAssertTrue(punt.offensiveUnit.contains(fairCatch.gunnerID))
                    XCTAssertNil(punt.puntStopID)
                    XCTAssertNil(punt.returnerID)
                    XCTAssertNil(punt.returnYards)
                }
            }
            if plays.contains(where: { $0.quarter >= 5 }) { gamesInOvertime += 1 }
            XCTAssertEqual(result.homePoints, plays.reduce(0) { $0 + $1.points(for: home.id) })
            XCTAssertEqual(result.awayPoints, plays.reduce(0) { $0 + $1.points(for: away.id) })
            let passingYards = plays.filter { $0.kind == .completion }.reduce(0) { $0 + $1.yards }
            XCTAssertEqual(passingYards, result.players.values.reduce(0) { $0 + $1.passYards })
            XCTAssertEqual(passingYards, result.players.values.reduce(0) { $0 + $1.receivingYards })
            for club in [home, away] {
                let lines = club.players.compactMap { result.players[$0.id] }
                func total(_ stat: BoxStat) -> Int {
                    plays.compactMap { stat.contribution($0, for: club.id) }.reduce(0, +)
                }
                XCTAssertEqual(total(.points), club.id == home.id ? result.homePoints : result.awayPoints)
                XCTAssertEqual(total(.rushing), lines.reduce(0) { $0 + $1.rushYards })
                XCTAssertEqual(total(.passing), lines.reduce(0) { $0 + $1.passYards })
                XCTAssertEqual(total(.sacks), lines.reduce(0) { $0 + $1.sacksTaken })
                XCTAssertEqual(total(.deep), lines.reduce(0) { $0 + ($1.film?.deepAttempts ?? 0) })
            }
            for snap in plays {
                observed.insert(snap.kind)
                if snap.kind == .run, snap.contactFumble != nil { looseCarries += 1 }
                XCTAssertTrue((1...4).contains(snap.down))
                if let kick = snap.kickoffPlacement, kick.finish == .returned {
                    XCTAssertEqual(snap.kind, .kickoff)
                    XCTAssertEqual(snap.spot, kick.fieldedAt)
                    XCTAssertTrue((-9...20).contains(snap.spot))
                    XCTAssertNotNil(snap.returnerID)
                } else {
                    XCTAssertTrue((1...99).contains(snap.spot))
                }
                XCTAssertGreaterThan(snap.toGo, 0)
                XCTAssertLessThanOrEqual(snap.spot + snap.toGo, 100)
                if !snap.offensiveUnit.isEmpty {
                    XCTAssertEqual(Set(snap.offensiveUnit + snap.defensiveUnit).count, 22)
                }
            }
            for (prior, next) in zip(plays, plays.dropFirst()) where prior.quarter == next.quarter {
                if let kick = prior.kickoffPlacement, kick.finish == .returned, prior.points == 0 {
                    let gain = try XCTUnwrap(prior.returnYards)
                    XCTAssertEqual(next.spot, prior.kickReturnFoul?.enforcedSpot ?? prior.spot + gain)
                    XCTAssertEqual(next.offenseID, prior.offenseID)
                }
                if prior.kind == .kickoff && prior.returnerID == nil && prior.onside == nil
                    || prior.kickSnapFoul != nil && prior.extraPointKickerID == nil {
                    XCTAssertEqual(next.seconds, prior.seconds)
                }
                else { XCTAssertLessThan(next.seconds, prior.seconds) }
            }
            points += result.homePoints + result.awayPoints
            totalSnaps += plays.count
        }
        print("160 playoff fixtures: \(gamesInOvertime) overtime, \(Double(points) / 320) points/team, \(Double(totalSnaps) / 160) events/game")
        XCTAssertGreaterThan(gamesInOvertime, 0)
        XCTAssertGreaterThan(coverageStops, 0)
        XCTAssertGreaterThan(fairCatches, 0)
        XCTAssertGreaterThan(looseCarries, 0)
        XCTAssertTrue(observed.isSuperset(of: [.punt, .fieldGoal, .missedKick, .interception,
                                               .defensivePenalty, .offensivePenalty, .scramble, .kneel, .sack]))
    }

    func testGMDepthOrderAndInjurySubstitution() throws {
        var (home, away) = clubs()
        let starterID = home.depth(at: .qb)[1].id
        home.move(starterID, to: 0)
        func checkStarter(_ expected: Int, for club: GameClub) throws {
            var game = try FootballGame(home: club, away: away, seed: 170)
            var active = expected
            var withdrawn = false
            var played = false
            for event in game.finish().events where event.offenseID == club.id {
                if let change = event.quarterbackChange {
                    XCTAssertEqual(change.outgoingID, active)
                    XCTAssertTrue(club.depth(at: .qb).contains { $0.id == change.incomingID && $0.weeksOut == 0 })
                    active = change.incomingID
                }
                if let passer = event.passerID {
                    if withdrawn { XCTAssertNotEqual(passer, expected) }
                    else {
                        XCTAssertEqual(passer, active)
                        if passer == expected { played = true }
                    }
                }
                if event.injuredID == expected { withdrawn = true }
            }
            XCTAssertTrue(played || withdrawn)
        }
        try checkStarter(starterID, for: home)
        let index = try XCTUnwrap(home.players.firstIndex { $0.id == starterID })
        home.players[index].weeksOut = 1
        try checkStarter(home.depth(at: .qb)[1].id, for: home)
        home.players[index].weeksOut = 0
        try checkStarter(starterID, for: home)
    }
}
