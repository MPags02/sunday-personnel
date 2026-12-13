import Foundation

/// Step one snap for a live game, or drain this same state machine for a fast sim.
public struct FootballGame {
    private var rosters: [AvailableRoster]
    private var random: RandomSource
    private let playoff: Bool
    /// The home stadium's roof (#438). Nil plays in the league's average air, as scouting replays and older tests do.
    private let roof: StadiumRoof?
    private let openingReceiver: Int
    private var side: Int
    private var quarter = 1
    private var seconds = 900
    private var spot = 25
    private var down = 1
    private var lineToGain = 35
    private var timeouts = [3, 3]
    private var overtimePossessions: Set<Int> = []
    private enum Restart { case kickoff, safety }
    private var pendingKickoff: Restart? = .kickoff
    private var openingDriveSnap = true
    private var quarterbacks: [QuarterbackRotation]
    private var clockRunning = false
    private var overtimeDefensiveScore = false
    private var pendingTry: Double?
    /// The escort releasing on a called screen. He is in the area if the throw is intercepted.
    private var screenEscortID: Int?
    /// Where the last pass put the players near its contact. Only a fumble on that play uses it.
    private var contactFacts = PassContactFacts()
    /// The designed carrier lost the ball on this snap. Where it went is resolved after the play.
    private var carryFumbled = false
    /// The designed run's track for its runner, when the run worked one out. Only a fumble on that play uses it.
    private var runFacts: RunContactFacts?
    /// The run's own wrap decided whether a second defender reached the pile, so the box score adds no arrival.
    private var pileDecided = false
    private(set) var wear: [Int: Double] = [:]
    private var backfieldWork: [Int: BackfieldWorkload] = [:]
    private var seriesBackID: Int?
    /// A lead back his staff has sat down for the rest of a decided game, by side.
    private var restingBack: [Int?] = [nil, nil]
    /// Starters given this series off by the receivers coach (#358). Chosen at the first snap of each series.
    private var seriesRest: Set<Int>?
    private var recentRushes: [[Int?]] = [[], []]
    /// Each side's designed carries so far in this game, which its coordinator weighs when he calls the next play (#474).
    private var runGame = [RunForm(), RunForm()]
    private var recentDropbacks: [[PlayEvent]] = [[], []]
    /// Players each side sits down for the rest of the game once `restAfterQuarter` ends, home first (#561).
    /// A preseason game fills these with its starters. Every other game leaves them empty.
    var plannedRest: [Set<Int>] = [[], []]
    var restAfterQuarter = 2
    public private(set) var record: GameRecord
    /// Capture the staff's calls for a scouting exercise without consuming another random draw.
    var observePass: ((Int, Int, PassMatchup, UInt64) -> Void)?
    /// Tests turn this off to show that crediting the defender who arrives at the whistle changes no play.
    var creditsRunArrivals = true

    public init(home: GameClub, away: GameClub, seed: UInt64, playoff: Bool = false, roof: StadiumRoof? = nil) throws {
        rosters = try [AvailableRoster(home), AvailableRoster(away)]
        quarterbacks = rosters.map { QuarterbackRotation(starterID: $0.byPosition[.qb]?.first?.id) }
        var source = RandomSource(seed: seed)
        openingReceiver = source.integer(0...1)
        side = openingReceiver
        random = source
        self.playoff = playoff
        self.roof = roof
        record = GameRecord(homeID: home.id, awayID: away.id)
        record.chartsPassBreakups = true
        record.chartsSackProtection = true
        record.chartsLinePassSnaps = true
        record.chartsMultiplePressures = true
    }

    /// Start a fourth-quarter series with the home offense in possession.
    init(home: GameClub, away: GameClub, seed: UInt64, fourthQuarterSeconds: Int, homeDriveAt yard: Int,
         homeTimeouts: Int, homeDeficit: Int = 0, homeLead: Int = 0, homeDown: Int = 1, yardsToGo: Int? = nil,
         awayTimeouts: Int = 3) throws {
        try self.init(home: home, away: away, seed: seed, regulationQuarter: 4, seconds: fourthQuarterSeconds,
                      homeDriveAt: yard, homeTimeouts: homeTimeouts, homeDeficit: homeDeficit, homeLead: homeLead,
                      homeDown: homeDown, yardsToGo: yardsToGo, awayTimeouts: awayTimeouts)
    }

    /// Resume a home series at a known regulation situation before resolving the next real snap.
    init(home: GameClub, away: GameClub, seed: UInt64, regulationQuarter period: Int, seconds remaining: Int,
         homeDriveAt yard: Int, homeTimeouts: Int, homeDeficit: Int = 0, homeLead: Int = 0, homeDown: Int = 1,
         yardsToGo: Int? = nil, awayTimeouts: Int = 3) throws {
        try self.init(home: home, away: away, seed: seed)
        quarter = period
        seconds = remaining
        side = 0
        timeouts = [homeTimeouts, awayTimeouts]
        record.awayPoints = homeDeficit
        record.homePoints = homeLead
        pendingKickoff = nil
        resetSeries(at: yard)
        down = homeDown
        if let yardsToGo { lineToGain = min(100, yard + yardsToGo) }
    }

    public mutating func finish() -> GameRecord {
        while !record.final { _ = advance() }
        return record
    }

    @discardableResult public mutating func advance() -> PlayEvent? {
        guard !record.final else { return nil }
        if let pendingKickoff { return kickOff(afterSafety: pendingKickoff == .safety) }
        let attackers = rosters[side]
        let defenders = rosters[1 - side]
        let originalSide = side
        let distance = lineToGain - spot
        let margin = side == 0 ? record.homePoints - record.awayPoints : record.awayPoints - record.homePoints
        let late = quarter >= 4 && seconds <= 120
        let trailing = margin < 0
        let strength = attackers.club.plan
        var event = PlayEvent(id: record.events.count, quarter: quarter, seconds: seconds,
                              offenseID: attackers.club.id, down: down, toGo: distance, spot: spot,
                              kind: .run, yards: 0)
        let draw = random.unit()
        let kicker = attackers.placekicker
        let placekicking = Placekicking(kicker, roof: roof)
        let kickDistance = 117 - spot
        let kickRange = placekicking.range
        let withinRange = kickDistance <= kickRange
        let finalSnapKick = placekicking.finalSnapKick(distance: kickDistance, quarter: quarter, seconds: seconds,
                                                       margin: margin, playoff: playoff)
        let last = record.events.last
        let settingUpLateKick = withinRange && timeouts[side] == 0
            && (quarter == 2 || (quarter == 4 && (-3...0).contains(margin)))
        let hurriedOffense = quarter == 2 && settingUpLateKick && clockRunning && down < 4
        let spike = clockRunning && last?.offenseID == attackers.club.id && last?.injuredID == nil
            && last?.offensiveUnit.count == 11
            && Self.shouldSpike(quarter: quarter, seconds: seconds, margin: margin, down: down, spot: spot,
                                timeouts: timeouts[side], settingUpKick: settingUpLateKick,
                                reliableKick: settingUpLateKick && placekicking.accuracy(from: kickDistance) >= 0.75)
        let afterSpike = last?.spike == true && last?.offenseID == attackers.club.id
        let kickSetup = last?.kickSnapFoul == nil ? last : record.events.reversed().first { $0.kickSnapFoul == nil }
        let readyToKick = settingUpLateKick && kickSetup?.spike == true
            && kickSetup?.quarter == quarter && kickSetup?.offenseID == attackers.club.id
        clockRunning = false
        // A two-score team that spent a down to save its last seconds needs to try for the longer score first.
        let lastChanceTouchdown = afterSpike && margin < -3 && quarter == 4 && seconds <= 18
        let firstOfTwo = lastChanceTouchdown ? false
            : strength.kickBeforeLastPossession(quarter: quarter, seconds: seconds, margin: margin,
                down: down, toGo: distance, spot: spot, timeouts: timeouts[side], kicker: kicker, draw: draw)
        let mustScoreTD = strength.needsTouchdownOnThisDrive(quarter: quarter, seconds: seconds, margin: margin,
                                                            down: down, toGo: distance, timeouts: timeouts[side])
        // A punt or an insufficient field goal on the overtime reply ends the game.
        let replyNeedsOffense = quarter >= 5 && trailing && (!withinRange || margin < -3)
        let emergencyFourth = down == 4 && !withinRange && kicker.position != .k
            && placekicking.keepOffense(spot: spot, toGo: distance, punter: attackers.specialist(.p), staff: strength, draw: draw)
        let shortFourth = down == 4 && strength.keepShortDrive(spot: spot, distance: distance, margin: margin,
            quarter: quarter, seconds: seconds, timeouts: timeouts[side], opponentTimeouts: timeouts[1 - side], kicker: placekicking,
            offense: attackers, defense: defenders, draw: draw)
        let compareFieldPosition = down == 4 && (quarter == 1 || quarter == 3 ||
            (quarter == 2 && seconds > 8) || (quarter == 4 && seconds > 120))
        let longFourth = compareFieldPosition ? placekicking.longFourthDown(spot: spot, toGo: distance,
            quarter: quarter, seconds: seconds, scoreMargin: margin, timeouts: timeouts[side],
            offense: attackers, defense: defenders, staff: strength, draw: draw) : nil
        let chaseFourth = emergencyFourth || firstOfTwo == false || replyNeedsOffense || shortFourth || longFourth == .offense
            || (late && trailing && (!withinRange || mustScoreTD || margin < -8))
        let endOfHalfKick = (quarter == 2 || quarter >= 4) && seconds <= 8 && (withinRange || finalSnapKick)
            && !mustScoreTD && !hurriedOffense && (quarter == 2 || (margin <= 0 && margin >= -3))
        // A defense that has stopped chasing (#432) won't spend its timeouts, so the leader can kneel through them.
        let stoppingTimeouts = quarter == 4 && margin > 0
            && !Self.defenseStillChases(deficit: margin, atWhistle: seconds, down: down, aggression: defenders.club.plan.aggression)
            ? 0 : timeouts[1 - side]
        let kneel = (quarter == 4 && margin > 0 && down <= 3 && spot > 3
            && seconds <= max(0, (4 - down - stoppingTimeouts) * 39))
            || (quarter == 2 && down <= 3 && Self.runsOutHalf(seconds: seconds, spot: spot))
        let kick = firstOfTwo ?? (down == 4 && withinRange && longFourth != .punt && !chaseFourth)
        if spike, let last, let quarterbackID = last.offensiveUnit.first,
           let qb = attackers.healthy.first(where: { $0.id == quarterbackID }) {
            event.kind = .incompletion
            event.spike = true
            event.passerID = qb.id
            event.personnel = last.personnel
            event.personnel?.underCenter = nil
            event.offensiveUnit = last.offensiveUnit
            event.defensiveUnit = last.defensiveUnit
            event.detail = "\(qb.name) spiked the ball to stop the clock."
            down += 1
        } else if !kneel && (endOfHalfKick || kick || readyToKick) {
            let protection = attackers.specialTeams(.kickProtection, specialist: kicker)
            let rush = defenders.specialTeams(.kickRush, wear: wear)
            event.offensiveUnit = protection.map(\.id)
            event.defensiveUnit = rush.map(\.id)
            let accuracy = placekicking.accuracy(from: kickDistance)
            event.carrierID = kicker.id
            if let flag = KickSnapFoul.beforeKick(protection: protection, rush: rush, at: spot, seed: random.state) {
                event.kickSnapFoul = flag
                event.kind = flag.kind.calledOnKickingTeam ? .offensivePenalty : .defensivePenalty
                event.yards = flag.enforcedSpot - spot
                event.carrierID = nil
                let offender = (protection + rush).first { $0.id == flag.offenderID }
                let name = offender.map { " on \($0.name)" } ?? ""
                event.detail = "\(flag.kind.call)\(name) before the field goal attempt."
                spot = flag.enforcedSpot
                if spot >= lineToGain { firstDown(&event) }
            } else if random.unit() < accuracy {
                event.kind = .fieldGoal
                event.detail = "\(kicker.name) made a \(kickDistance)-yard field goal."
                score(3, for: side, event: &event)
                changePossession(at: 25)
                pendingKickoff = .kickoff
            } else {
                event.kind = .missedKick
                // The block is drawn from its own stream, so every other failed kick keeps the play sequence.
                var blockDraw = RandomSource(seed: random.state ^ 0x6a09e667bb67ae85)
                if let block = BlockedFieldGoal.resolve(kicker: placekicking, distance: kickDistance, accuracy: accuracy,
                        spot: spot, protection: protection, rush: rush, kickingClub: attackers.club.id,
                        defendingClub: defenders.club.id, draw: &blockDraw) {
                    settleBlockedFieldGoal(block, kicker: kicker, distance: kickDistance, event: &event, draw: &blockDraw)
                } else {
                    event.detail = "\(kicker.name) missed from \(kickDistance) yards."
                    changePossession(at: max(20, 107 - spot))
                }
            }
        } else if down == 4 && !chaseFourth {
            resolvePunt(&event)
        } else if !kneel, let foul = preSnapFoul(attackers: attackers, defenders: defenders, distance: distance) {
            event.kind = foul.offensive ? .offensivePenalty : .defensivePenalty
            event.yards = foul.offensive ? -min(5, max(0, spot / 2)) : min(5, max(0, (100 - spot) / 2))
            event.preSnapFoul = foul
            let offender = foul.playerID.flatMap { id in (attackers.healthy + defenders.healthy).first { $0.id == id }?.name }
            event.detail = foul.kind.rawValue + (offender.map { " on \($0)" } ?? "") + "."
                + (foul.offensive ? " Replay the down." : " Five yards or half the distance.")
            spot += event.yards
            if spot >= lineToGain { firstDown(&event) }
        } else {
            let defensivePlan = defenders.club.plan
            let nickelDraw = random.unit()
            let heavyShare = strength.twoTightEndRate(quarter: quarter, seconds: seconds, margin: margin,
                                                      down: down, distance: distance, spot: spot)
            let heavy = random.unit() < heavyShare
            let drive = openingDriveSnap
            let relief = quarterbacks[side].passer(in: attackers, openingDrive: openingDriveSnap, quarter: quarter,
                seconds: seconds, margin: margin, chasingTimeouts: timeouts[margin > 0 ? 1-side : side],
                seed: random.state, event: &event)
            openingDriveSnap = false
            if drive { restBackfield(attackers, margin: margin) }
            if seriesBackID == nil || !(attackers.byPosition[.rb] ?? []).contains(where: { $0.id == seriesBackID }) {
                var assignment = RandomSource(seed: random.state ^ 0xb5be8993b6147e6b)
                seriesBackID = attackers.backToStartSeries(wear: wear, work: backfieldWork, draw: assignment.unit(),
                                                           resting: restingBack[side], form: strength.backfieldForm)
            }
            let seriesLoad = seriesBackID.flatMap { backfieldWork[$0]?.floor } ?? 0
            if seriesRest == nil {
                var rotation = RandomSource(seed: random.state ^ 0x7f4a_7c15_9e37_79b9)
                // The GM's own lineup stays as he set it. Every other club rests its own players by true grade (#237).
                seriesRest = attackers.seriesRest(draw: &rotation, gmLineup: rosters[side].club.plan.gmLineup == true)
            }
            // A rested starter is chosen as if spent, so his usual relief takes his place for the series.
            let rested = seriesRest ?? []
            let rotationWear = rested.isEmpty ? wear : wear.merging(rested.map { ($0, 1.0) }) { max($0, $1) }
            let personnel = attackers.offensiveUnit(twoEnds: heavy, wear: rotationWear, quarterback: relief,
                                                    continuingBack: seriesBackID, sustainedWork: seriesLoad,
                                                    restingBack: restingBack[side])
            var look = RandomSource(seed: random.state ^ 0xe9846cf12a7b530d)
            let hurry = (quarter == 2 || quarter >= 4) && seconds <= 120 && margin <= 0
            let backfieldLean = strength.backfieldLean ?? 1
            let call = kneel ? nil : OffensivePackage.call(down: down, distance: distance, spot: spot,
                                                           hurry: hurry, draw: look.unit(), backfieldLean: backfieldLean)
            let alternate = call.flatMap {
                attackers.offensiveUnit(for: $0, using: personnel, wear: wear, heavyJumbo: heavy, restingBack: restingBack[side])
            }
            let offensivePackage = alternate == nil ? nil : call
            let offense = alternate ?? (heavy ? personnel
                : attackers.alignReceivers(personnel, against: defenders, seed: random.state))
            let canEmpty = !kneel && offense[1].position == .rb && (offensivePackage == nil || offensivePackage == .ten)
            let emptyShare = canEmpty ? OffensivePackage.emptyShare(down: down, distance: distance, spot: spot, hurry: hurry) : 0
            let empty = look.unit() < emptyShare
            let twoEnds = offensivePackage.map {
                $0 == .thirteen || $0 == .twentyTwo || ($0 == .jumbo && offense[8].position == .te)
            } ?? heavy
            let package = defensivePlan.package(against: offense, quarter: quarter, seconds: seconds, margin: margin,
                                                down: down, distance: distance, spot: spot, draw: nickelDraw,
                                                offensivePackage: offensivePackage, empty: empty)
            var dimeStream = RandomSource(seed: random.state ^ 0x3c6ef372fe94f82b)
            let passingFront = (down >= 3 && distance >= 5) ||
                ((quarter == 2 || quarter >= 4) && seconds <= 90 && margin <= 0 && distance >= 5)
            var group = Formation(attackers: attackers, defenders: defenders, nickel: package != .base, heavy: twoEnds,
                                  targetDraw: random.unit(), leftEdge: random.unit() < 0.5, offensiveWear: wear,
                                  defensiveWear: wear, selectedOffense: offense, requestDime: package == .dime,
                                  passingFront: passingFront, dimeDraw: dimeStream.unit(),
                                  frontLoad: FrontSnapPlan.recentLoad(defending: defenders.club.id,
                                                                      in: record.events.suffix(40)),
                                  frontDraw: dimeStream.unit(), nickelDraw: dimeStream.unit(), offensivePackage: offensivePackage, empty: empty)
            event.personnel = group.personnel
            event.offensiveUnit = group.offense.map(\.id)
            event.defensiveUnit = group.defense.map(\.id)
            var shortFront: ShortYardageFront?
            if !kneel, ShortYardageFront.applies(down: down, distance: distance, spot: spot) {
                var front = RandomSource(seed: random.state ^ 0x74d0b851932e61ac)
                shortFront = ShortYardageFront(yardsToGoal: 100 - spot, down: down, distance: distance,
                                               group: group, plan: defensivePlan,
                                               recent: record.events.suffix(55), offenseID: event.offenseID, draw: front.unit())
            }
            let safetyDown = !kneel && bringSafetyForward(against: originalSide, plan: defensivePlan, distance: distance)
            var lookDraw = RandomSource(seed: random.state ^ 0xa9c510d2ef13a647)
            var runDraw = RandomSource(seed: random.state ^ 0x8376ae0c0c5189f3)
            group.runConcept = HandoffConcept.call(for: strength, in: group, front: shortFront, draw: runDraw.unit())
            let shortCall = shortFront.flatMap {
                let hurry = ShortYardageCall.hurry(quarter: quarter, seconds: seconds, margin: margin,
                                                   timeouts: timeouts[side], withinKickRange: withinRange)
                return ShortYardageCall(group: group, staff: strength, front: $0, down: down, distance: distance,
                                        spot: spot, hurry: hurry, draw: lookDraw.unit())
            }
            event.personnel?.underCenter = shortCall?.underCenter
            let situationRate = strength.passCallRate(quarter: quarter, seconds: seconds, margin: margin,
                                                 down: down, distance: distance, trailingTimeouts: timeouts[trailing ? side : 1 - side],
                                                 shortCall: shortCall, withinKickRange: withinRange, spot: spot,
                                                 runForm: runGame[originalSide])
            // The coordinator calls the play and its personnel together. A short-yardage call already weighs the group.
            // Each group's pass odds carry the run tell of the men who replace 11's receivers (#420), and the caller's
            // mix of 11, 12, 21, 13 and 22 in this situation keeps the situation's pass rate. 10 and jumbo keep their
            // own leans, and a short-yardage call already weighs the group.
            let groupCall = PersonnelGroupCall(package: offensivePackage, twoEnds: heavy)
            let personnelRate: Double
            if shortCall == nil, offensivePackage != .ten, offensivePackage != .jumbo {
                let packageShares = Dictionary(uniqueKeysWithValues: OffensivePackage.shares(down: down, distance: distance,
                    spot: spot, hurry: hurry, backfieldLean: backfieldLean))
                let regular = max(0, 1 - packageShares.values.reduce(0, +))
                let shares: [PersonnelGroupCall: Double] = [
                    .eleven: regular * (1 - heavyShare), .twelve: regular * heavyShare,
                    .twentyOne: packageShares[.twentyOne] ?? 0, .thirteen: packageShares[.thirteen] ?? 0,
                    .twentyTwo: packageShares[.twentyTwo] ?? 0]
                personnelRate = strength.personnelPassRate(situationRate, group: groupCall, shares: shares,
                    tells: attackers.personnelTells(plan: strength, carrier: seriesBackID, resting: restingBack[side]))
            } else {
                personnelRate = offensivePackage?.passRate(from: situationRate) ?? situationRate
            }
            // Empty calls take their share from the coordinator's intended pass volume.
            let passRate = (personnelRate - emptyShare) / (1 - emptyShare)
            var frontRunBlock: RushAssignment?
            carryFumbled = false
            pileDecided = false
            var exchange: ExchangeFumble?
            runFacts = nil
            if kneel {
                event.kind = .kneel
                event.carrierID = group.passer.id
                event.yards = -1
                event.detail = "\(group.passer.name) took a knee."
            } else if (random.unit() < chance(passRate) || empty) &&
                        (empty || !checkToRun(group, shortFront: shortFront, safetyDown: safetyDown,
                                              margin: margin, staff: strength, event: &event)) {
                if empty || !chooseSneak(group, front: shortFront, inPlaceOfPass: true, event: &event) {
                    let pressures = recentDropbacks[originalSide].filter { $0.pass?.pressured == true && $0.pass?.screen == nil }
                    let adjusts = pressures.count >= ReceivingPlay.pressuresBeforeAnswer && random.unit() < (strength.adaptation ?? 0.5)
                    let response = adjusts ? group.protectionResponse(to: pressures, scheme: strength.offense) : nil
                    event.pressureResponse = response
                    // Backed up, the coordinator may call the quick game so the ball is out before the rush gets home.
                    var backedUpDraw = RandomSource(seed: random.state ^ 0x5be0cd19137e2179)
                    let backedUpQuick = response == nil && strength.offense != .quick
                        && backedUpDraw.unit() < BackedUpCall.quickGameShare(spot: spot, down: down, distance: distance)
                    let attack = response == .quickRelease || backedUpQuick ? Attack.quick : strength.offense
                    let lean = CoverageCall.situationLean(down: down, distance: distance)
                    let pressureRate = CoverageCall.leaned(defensivePlan.baseBlitzRate, by: lean.blitz)
                    let blitz = random.unit() < chance(pressureRate)
                    // The coverage is its own call behind the rush (#66), drawn from its own stream.
                    var coverageDraw = RandomSource(seed: random.state ^ 0x5f3a9c2e7d41b866)
                    let shell = CoverageCall.shell(scheme: defensivePlan.defense, fiveRushers: blitz, draw: coverageDraw.unit(),
                                                   lean: lean.man)
                    let usualHelp = random.unit() < strength.protectionShare(for: attack)
                    let help = !empty && (response.map { $0 != .quickRelease } ?? usualHelp)
                    let learning = 1 - (strength.offensiveFamiliarity ?? 1)
                    let defensiveLearning = 1 - (defensivePlan.defensiveFamiliarity ?? 1)
                    resolvePass(group, attack: attack, shell: shell, fiveRushers: blitz, help: help, learning: learning,
                                defensiveLearning: defensiveLearning, safetyDown: safetyDown,
                                quickCall: backedUpQuick, overloadShare: Blitz.overloadShare(staff: defensivePlan.defense),
                                event: &event)
                }
            } else {
                event.attack = strength.offense
                event.shortYardage = shortFront
                let exchangeSeed = random.state
                resolveRun(group, safetyDown: safetyDown, frontBlock: &frontRunBlock, event: &event)
                if let fumble = ExchangeFumble.resolve(event, group: group, spot: spot, seed: exchangeSeed,
                                                             rate: attackers.club.plan.fumbleRate) {
                    exchange = fumble
                    fumble.apply(to: &event, group: group)
                }
                if var check = event.runCheck {
                    check.trace(event, in: group)
                    event.runCheck = check
                    event.detail += check.misread ? " \(group.passer.name) misread the front and checked to the run."
                        : " \(group.passer.name) checked to the run against a light box."
                }
            }
            if exchange != nil || !enforceLiveFoul(group, frontRunBlock: frontRunBlock, event: &event) {
                if safetyDown {
                    event.runSupportID = group.defense[9].id
                    event.detail += " \(group.defense[9].name) stepped forward after repeated gains on the ground."
                }
                if exchange == nil {
                    event.contactFumble = ContactFumble.resolve(event, group: group, facts: contactFacts,
                                                                fumblerOnly: onlyFumblerAdvances(event), seed: random.state,
                                                                rate: attackers.club.plan.fumbleRate)
                }
                if exchange == nil, carryFumbled, let carrier = group.offense.first(where: { $0.id == event.carrierID }) {
                    event.contactFumble = ContactFumble.resolveCarry(event, group: group, carrier: carrier,
                        run: runContactFacts(event, group: group, carrier: carrier, safetyDown: safetyDown),
                        fumblerOnly: onlyFumblerAdvances(event), seed: random.state)
                }
                if exchange == nil, let loose = event.contactFumble {
                    func named(_ id: Int?) -> String? { (group.offense + group.defense).first { $0.id == id }?.name }
                    if let forcer = named(loose.forcedBy), let carrier = named(loose.carrierID) {
                        event.detail += " \(forcer) forced \(carrier) to fumble."
                    } else if let carrier = named(loose.carrierID) { event.detail += " \(carrier) fumbled." }
                    if let recoverer = named(loose.recoveredBy) { event.detail += " \(recoverer) recovered." }
                    else if loose.outOfBounds == true { event.detail += " The ball went out of bounds." }
                }
                handleBall(&event, group: group)
                if !kneel {
                    let run = event.kind == .run || (event.kind == .fumble && event.passerID == nil)
                    if run { runGame[originalSide].record(event.yards) }
                    if safetyDown && event.kind == .completion && event.pass?.target == .downfield && event.yards >= 15 {
                        recentRushes[originalSide].removeAll(keepingCapacity: true)
                    } else {
                        if recentRushes[originalSide].count == 10 { recentRushes[originalSide].removeFirst() }
                        recentRushes[originalSide].append(run ? event.yards : nil)
                    }
                }
            }
            updateWear(group, play: event)
            if !kneel {
                // Every player on the field carries his own risk (#332), drawn from its own stream.
                var check = RandomSource(seed: random.state ^ UInt64(event.id) ^ 0x6a09e667f3bcc909)
                let exposures = InGameInjury.exposures(offense: group.offense, defense: group.defense,
                                                       passer: group.passer.id, play: event, wear: wear)
                if let hurt = InGameInjury.select(exposures, draw: check.unit()) {
                    let team = hurt.offense ? originalSide : 1 - originalSide
                    if rosters[team].withdraw(hurt.player) {
                        recordInjury(to: hurt.player, side: team, check: &check, event: &event)
                    }
                }
            }
        }

        switch event.kind {
        case .fieldGoal, .missedKick:
            checkKickInjury(specialist: kicker, kickingSide: originalSide, event: &event)
        case .punt:
            checkKickInjury(specialist: attackers.specialist(.p), kickingSide: originalSide, event: &event)
        default:
            break
        }

        let liveDraw: Int? = event.spike == true ? nil : random.integer(0...5)
        let change = originalSide != side
        let deadBall = change || event.points > 0 || [.punt, .incompletion, .interception, .offensivePenalty, .defensivePenalty].contains(event.kind)
        if !deadBall {
            // A carrier chasing the clock heads for the sideline instead of extra yards. A defense that expects
            // it keeps leverage outside, so a better-prepared staff holds more of these plays in bounds.
            let exitChance = Self.needsSideline(quarter: quarter, seconds: seconds, margin: margin)
                ? 0.62 - 0.24 * (defenders.club.plan.defensiveAdaptation ?? 0.5) : 0.12
            // Keep the existing clock draw on the same snaps. A completion's boundary decision uses its own stream.
            let canExit = event.sneak == nil && event.readOption?.slid != true && [.run, .scramble, .completion].contains(event.kind)
            let routineExit = canExit && random.unit() < exitChance && event.pass?.scrambleSlide != true
                && !(event.kind == .run && event.tackle?.assistID != nil) && event.recordedOnPerimeter
            if event.kind == .completion {
                if event.contactFumble == nil, let run = contactFacts.catchRun,
                   let receiver = attackers.club.players.first(where: { $0.id == event.targetID }) {
                    let pass = event.pass
                    let pattern = pass?.secondRead?.targeted == true ? pass?.secondRead?.verticalPattern : pass?.firstVerticalPattern
                    event.completionBoundary = CompletionBoundary.resolve(run: run, speed: OpenFieldChase.topSpeed(receiver),
                        pattern: pass?.target == .outlet ? nil : pattern, leverage: pass?.catchLeverage,
                        tackler: run.stopUnreached ? nil : event.tackle?.playerID, clockPressure: exitChance - 0.12, seed: random.state)
                    if event.completionBoundary != nil {
                        event.ranOutOfBounds = true
                        if run.stopUnreached {
                            // Nobody reached him before the sideline: he went out untouched (#435).
                            if let pursuit = event.pass?.catchPursuit, pursuit.supportTacklerID == event.tackle?.playerID {
                                event.pass?.catchPursuit = CatchPursuit(beatenDefenderID: pursuit.beatenDefenderID, supportTacklerID: nil)
                            }
                            event.tackle = nil
                        }
                    }
                }
            } else {
                let outOfBounds = event.receiverMotion?.handoff == true ? event.receiverMotion?.leftField == true
                    : (event.runRead?.openStop?.forcedOut ?? (routineExit && event.contactFumble == nil))
                if outOfBounds { event.ranOutOfBounds = true }
            }
        }

        var liveSeconds = liveDraw.map { GameClockTiming.liveSeconds(on: event, draw: $0) } ?? 1
        if let run = event.interceptionRun, let pass = event.pass {
            // A long return keeps the clock running until the returner is down.
            let flight = 0.25 + Double(abs(pass.interceptionDepth ?? 0)) / 18.5
            let untilDown = pass.actionTime + flight + Double(run.returnTenths) / 10
            liveSeconds = max(liveSeconds, Int(untilDown.rounded(.up)))
        }
        if let block = event.fieldGoalBlock, block.returnYards > 0 {
            // The scoop is live until the runner is down or scores.
            liveSeconds = max(liveSeconds, 3 + block.returnYards / 7)
        }
        var elapsed = liveSeconds
        if !deadBall {
            let lateHalf = (quarter == 2 || quarter == 4 || (quarter == 5 && !playoff)) && seconds <= 110
            let reachesBoundary = event.ranOutOfBounds == true || event.contactFumble?.outOfBounds == true
            let atWhistle = max(0, seconds - liveSeconds)
            let sidelineStopsClock = GameClockTiming.sidelineStopsClock(quarter: quarter, atWhistle: atWhistle)
            if !reachesBoundary || !sidelineStopsClock {
                let clockManager = trailing || quarter == 2 ? side : 1 - side
                let nextKicker = event.injuredID == kicker.id ? Placekicking(rosters[side].placekicker, roof: roof) : placekicking
                let puntingBeforeHalf = quarter == 2 && seconds <= 120 && down == 4 && lineToGain - spot >= 3 && spot <= 45
                    && event.injuredID == nil && [.run, .scramble, .sack, .completion].contains(event.kind)
                // The defense can buy a reply when the offense is settling for a go-ahead kick. It starts once its
                // timeouts can stop the clock after this down and each one left before the kick; a first down ends it.
                let finalFieldGoal = quarter == 4 && margin == 0 && (down < 4 || lineToGain - spot >= 3)
                    && Self.downsBeforeKickCovered(down: down, timeouts: timeouts[1 - side], atWhistle: atWhistle)
                    && 117 - spot <= kickRange && event.injuredID == nil && timeouts[side] > 0
                let stopBeforePunt = puntingBeforeHalf && timeouts[1 - side] > 0
                    && defenders.club.plan.stopBeforePunt(secondsAtWhistle: atWhistle,
                        expectedStart: strength.puntFlight(for: attackers.specialist(.p), toGoal: 100 - spot).expectedReceivingStart,
                        kicker: Placekicking(defenders.placekicker, roof: roof), margin: -margin, opponentTimeouts: timeouts[side])
                    && offenseShowsPuntUnit(atWhistle: atWhistle, margin: margin, kicker: nextKicker)
                // Earlier in the series the defense can buy its own drive before the half (#405): when the offense must
                // punt or settle for a kick within the downs its timeouts cover, and only a stopped clock leaves the reply
                // enough time, it stops it now.
                var buyBackBeforeHalf = false
                if quarter == 2 && down < 4 && !puntingBeforeHalf && event.injuredID == nil
                    && [.run, .scramble, .sack, .completion].contains(event.kind)
                    && Self.downsBeforeKickCovered(down: down, timeouts: timeouts[1 - side], atWhistle: atWhistle) {
                    let inRange = 117 - spot <= nextKicker.range
                    if inRange || spot <= 50 {
                        let start = inRange ? 25.0
                            : strength.puntFlight(for: attackers.specialist(.p), toGoal: 100 - spot).expectedReceivingStart
                        let runoff = GameClockTiming.expectedRunoff(quarter: quarter, atWhistle: atWhistle, margin: margin)
                        func replyFits(_ left: Double) -> Bool {
                            defenders.club.plan.stopBeforePunt(secondsAtWhistle: Int(max(0, left)), expectedStart: start,
                                kicker: Placekicking(defenders.placekicker, roof: roof), margin: -margin, opponentTimeouts: timeouts[side])
                        }
                        buyBackBeforeHalf = replyFits(Self.secondsAtChange(atWhistle: atWhistle, down: down, runoff: 0))
                            && !replyFits(Self.secondsAtChange(atWhistle: atWhistle, down: down, runoff: runoff))
                    }
                }
                // A play that runs through the two-minute warning stops the clock for free, so nobody spends a
                // timeout at that whistle.
                let warningStopsClock = Self.twoMinuteWarning(quarter: quarter, playoff: playoff, before: seconds,
                                                              atWhistle: atWhistle, nextSnap: atWhistle) != nil
                if (finalFieldGoal || stopBeforePunt || buyBackBeforeHalf) && !warningStopsClock {
                    timeouts[1 - side] -= 1
                    event.timeoutTeam = defenders.club.id
                    if !buyBackBeforeHalf { event.receivingTimeoutAt = atWhistle }
                } else if puntingBeforeHalf {
                    elapsed += min(39, atWhistle)
                    clockRunning = true
                } else if let stopAt = Self.finalKickTimeout(quarter: quarter, playoff: playoff, margin: margin, timeouts: timeouts[side],
                                                      atWhistle: seconds - elapsed, distance: 117 - spot,
                                                      range: nextKicker.range, kicker: nextKicker) {
                    elapsed = seconds - stopAt
                    timeouts[side] -= 1
                    event.timeoutTeam = rosters[side].club.id
                    event.timeoutClock = stopAt
                } else if lateHalf && timeouts[clockManager] > 0 && (trailing || margin > 0 || quarter == 2)
                            && (clockManager != side || (event.kind != .kneel && Self.offenseSpendsTimeout(quarter: quarter, margin: margin,
                                atWhistle: atWhistle, spot: spot, kickRange: nextKicker.range, timeouts: timeouts[side])))
                            && (clockManager == side || quarter != 4 || Self.defenseStillChases(deficit: margin, atWhistle: atWhistle,
                                down: down, aggression: defenders.club.plan.aggression)) {
                    if atWhistle > 0 {
                        timeouts[clockManager] -= 1
                        event.timeoutTeam = rosters[clockManager].club.id
                    }
                } else if atWhistle > 0 && timeouts[1 - side] > 0 && event.kind != .kneel && !warningStopsClock
                            && Self.defenseStillChases(deficit: margin, atWhistle: atWhistle, down: down,
                                aggression: defenders.club.plan.aggression)
                            && defenseStopsClock(margin: margin, atWhistle: atWhistle) {
                    // The early stop (#376) follows the same chase rule as the two-minute one (#432): a beaten
                    // defense keeps its timeouts and lets the leader kneel.
                    timeouts[1 - side] -= 1
                    event.timeoutTeam = defenders.club.id
                } else if let stopAt = wastedTimeout(after: event, lateHalf: lateHalf, atWhistle: atWhistle) {
                    // The play clock ran down before the staff had the next call in (#489).
                    elapsed = seconds - stopAt
                    timeouts[side] -= 1
                    event.timeoutTeam = rosters[side].club.id
                    event.timeoutClock = stopAt
                } else {
                    clockRunning = true
                    let hurryingToKick = quarter == 2 || (quarter == 4 && margin == 0)
                    if hurryingToKick && seconds <= 47 && timeouts[side] == 0 && 117 - spot <= kickRange
                        && event.injuredID == nil && [.completion, .run, .scramble, .sack].contains(event.kind) {
                        // The same unit can get set sooner than the kick team. A long gain leaves the line farther behind.
                        let lineup = random.integer(6...10) + min(12, max(0, event.yards) / 3)
                        if down == 4 {
                            let switchUnits = lineup + 8
                            elapsed += max(switchUnits, min(39, seconds - elapsed - 3))
                        } else {
                            elapsed += lineup
                        }
                    } else if reachesBoundary {
                        // Outside the late stoppage windows, the clock waits for the ready-for-play signal.
                        elapsed += random.integer(22...35)
                    } else {
                        elapsed += GameClockTiming.runoff(quarter: quarter, atWhistle: atWhistle, margin: margin,
                                                          kneeling: kneel, draw: random.unit())
                    }
                }
            }
        }
        if event.kickSnapFoul != nil {
            liveSeconds = 0
            elapsed = 0
        }
        if let warning = Self.twoMinuteWarning(quarter: quarter, playoff: playoff, before: seconds,
                                              atWhistle: seconds - liveSeconds, nextSnap: seconds - elapsed) {
            elapsed = seconds - warning
            event.twoMinuteWarningClock = warning
            clockRunning = false
        }
        finishTouchdown(&event, at: max(0, seconds - elapsed))
        if event.points > 0 { event.scoringSeconds = max(0, seconds - elapsed) }
        event.finishTackleChart()
        if event.kind == .run {
            // Box-score credit only, from its own streams, after the play is settled.
            let positions = Dictionary(defenders.byPosition.values.joined().map { ($0.id, $0.position) },
                                       uniquingKeysWith: { first, _ in first })
            let creditSeed = random.state ^ UInt64(truncatingIfNeeded: event.id)
            event.creditRunFinisher(positions: positions, seed: creditSeed ^ 0x6ed9eba1ca62c1d6)
            // A held run whose wrap already raced every box defender keeps that answer; the arrival credit covers the rest.
            if creditsRunArrivals && !pileDecided {
                event.creditRunArrival(positions: positions, seed: creditSeed ^ 0x8f1bbcdc5a827999)
            }
        }
        if event.pass != nil {
            if recentDropbacks[originalSide].count == 5 { recentDropbacks[originalSide].removeFirst() }
            recentDropbacks[originalSide].append(event)
        }
        record.append(event)
        seconds = max(0, seconds - elapsed)
        if quarter >= 5 && record.homePoints != record.awayPoints
            && (overtimePossessions.count == 2 || event.points == 2 || overtimeDefensiveScore) {
            record.final = true
        }
        if seconds == 0 && !record.final { endPeriod() }
        if event.kind == .punt && event.points == 0 {
            let ending: PuntChart.Ending?
            if record.final { ending = .game }
            else if event.quarter == 2 && quarter == 3 { ending = .half }
            else if event.quarter == 4 && quarter == 5 { ending = .overtime }
            else { ending = nil }
            if let ending {
                event.puntChart?.ending = ending
                record.events[event.id].puntChart?.ending = ending
            }
        }
        return event
    }

    /// A live down finishes. Between plays the official stops the clock at exactly 2:00.
    static func twoMinuteWarning(quarter: Int, playoff: Bool, before: Int, atWhistle: Int, nextSnap: Int) -> Int? {
        guard before > 120, nextSnap <= 120 else { return nil }
        return endsHalf(quarter: quarter, playoff: playoff) ? max(0, min(120, atWhistle)) : nil
    }

    /// Periods with a two-minute warning: the second and fourth quarters, regular-season overtime, and every second
    /// postseason overtime period, which the rules time like the end of a half.
    static func endsHalf(quarter: Int, playoff: Bool) -> Bool {
        quarter == 2 || quarter == 4 || (quarter > 4 && (!playoff || quarter.isMultiple(of: 2)))
    }

    /// A snap after the two-minute warning of its period. The fumble rules (NFL Rule 8-7-6) apply then, in overtime too
    /// (Rule 16: the fourth quarter's timing provisions apply).
    static func afterTwoMinuteWarning(quarter: Int, playoff: Bool, seconds: Int) -> Bool {
        endsHalf(quarter: quarter, playoff: playoff) && seconds <= 120
    }

    /// Before spending time on a fourth-and-long near halftime, the receiving coach sees which
    /// unit the offense would send out if the clock stopped at this whistle.
    private func offenseShowsPuntUnit(atWhistle: Int, margin: Int, kicker: Placekicking) -> Bool {
        guard atWhistle > 8 else { return false }
        let offense = rosters[side], defense = rosters[1 - side]
        // The next snap uses this same call and draw if the timeout keeps the clock here.
        var fourthDownCall = random
        let choice = kicker.longFourthDown(spot: spot, toGo: lineToGain - spot, quarter: quarter,
            seconds: atWhistle, scoreMargin: margin, timeouts: timeouts[side], offense: offense,
            defense: defense, staff: offense.club.plan, draw: fourthDownCall.unit())
        return choice != .offense && (choice == .punt || 117 - spot > kicker.range)
    }

    /// After a stop that leaves the offense facing `down`, the defense needs one timeout for this whistle and one for
    /// each down still to play before the kick. Without them, or with more time than the offense can run off, it waits.
    /// An offense whose head coach manages the play clock poorly sometimes spends a timeout before an ordinary
    /// snap. It reads its own stream, so a club that never wastes one plays the same game. Returns the game clock
    /// at the timeout, after the play clock has all but run out.
    private func wastedTimeout(after event: PlayEvent, lateHalf: Bool, atWhistle: Int) -> Int? {
        guard quarter <= 4, !lateHalf, down < 4, timeouts[side] > 0, atWhistle > 165, event.injuredID == nil,
              [.run, .scramble, .sack, .completion].contains(event.kind) else { return nil }
        var clock = RandomSource(seed: random.state ^ UInt64(truncatingIfNeeded: event.id) ^ 0x2b992ddfa23249d6)
        guard clock.unit() < rosters[side].club.plan.wastedTimeoutChance else { return nil }
        return atWhistle - clock.integer(34...38)
    }

    static func downsBeforeKickCovered(down: Int, timeouts: Int, atWhistle: Int) -> Bool {
        guard (2...4).contains(down), timeouts >= 5 - down else { return false }
        return (5...min(120, 60 + 40 * (4 - down))).contains(atWhistle)
    }

    /// Clock left when the ball changes hands after the downs still to play before a fourth-down kick. Each snap takes
    /// about 6.5 s; with `runoff` the clock also runs from this whistle and after the in-bounds snaps (about 55%) between.
    static func secondsAtChange(atWhistle: Int, down: Int, runoff: Double) -> Double {
        let plays = Double(max(0, 4 - down))
        return Double(atWhistle) - runoff - plays * (6.5 + 0.55 * runoff)
    }

    /// A defense trailing late stops the leader's clock only while getting the ball back can still change the game (#432).
    /// Down one score it always chases. Needing more, it keeps chasing while the clock it would get the ball back with
    /// covers about 90 s for each extra score, less for a staff that gambles and more for a cautious one. NFL 2021-24, last
    /// two minutes: about 65% of one-score, 40% of two-score and 5% of three-score defenses stop the clock after a run.
    static func defenseStillChases(deficit: Int, atWhistle: Int, down: Int, aggression: Double) -> Bool {
        let scores = (deficit + 7) / 8
        guard scores >= 2 else { return true }
        let regain = secondsAtChange(atWhistle: atWhistle, down: down, runoff: 0)
        return regain >= Double(scores - 1) * 90 * (1.5 - aggression)
    }

    /// Before halftime an offense deep in its own end with the half nearly over takes a knee instead of
    /// risking a snap (#406). NFL 2021-24: about four in five kneel with 20 s or less inside their own 35.
    static func runsOutHalf(seconds: Int, spot: Int) -> Bool {
        spot > 3 && ((seconds <= 20 && spot <= 35) || (seconds <= 30 && spot <= 20))
    }

    /// A hurrying offense keeps its timeouts while the clock still covers the snaps the drive needs, and
    /// calls one only once it doesn't (#404). Each snap takes about 6.5 s of play; roughly half end in
    /// bounds, and each of those runs the clock to the next hurried snap unless a timeout stops it.
    /// Trailing by more than a field goal late, the drive needs the end zone; otherwise kicking range, and before the half
    /// a drive already in range plays on for the end zone.
    static func offenseSpendsTimeout(quarter: Int, margin: Int, atWhistle: Int, spot: Int, kickRange: Int, timeouts: Int) -> Bool {
        guard timeouts > 0, atWhistle > 0 else { return false }
        // Late in a game it trails, the offense also keeps two timeouts to get the ball back if the drive fails,
        // while a failed drive would still leave time to use them on defense.
        if quarter == 4 && margin < 0 && atWhistle > 60 && timeouts <= 2 { return false }
        let rangeLine = min(100, 117 - kickRange)
        // Before the half a drive already in range plays on for the end zone, keeping time for the kick.
        let needsTouchdown = (quarter != 2 && margin < -3) || (quarter == 2 && spot >= rangeLine)
        let target = needsTouchdown ? 100 : rangeLine
        let yards = Double(max(0, target - spot))
        let snaps = max(1, yards / 6.5)
        let inBounds = snaps * 0.45
        // A kick needs a few seconds to get set at the end.
        let kickTime = quarter == 2 || margin >= -3 ? 5.0 : 0
        let runoff = GameClockTiming.expectedRunoff(quarter: quarter, atWhistle: atWhistle, margin: margin)
        let need = snaps * 6.5 + max(0, inBounds - Double(timeouts)) * runoff + kickTime
        return Double(atWhistle) - runoff < need
    }

    // On a running clock the staff can use the final play clock to set up its winning kick.
    // A kick past the practiced line is set up only when the staff would try it on that final snap.
    static func finalKickTimeout(quarter: Int, playoff: Bool, margin: Int, timeouts: Int, atWhistle: Int, distance: Int, range: Int,
                                 kicker: Placekicking? = nil) -> Int? {
        let savesKick = (quarter == 4 && margin == 0) || (quarter == 5 && !playoff && (-3...0).contains(margin))
        guard savesKick, timeouts > 0, (1...40).contains(atWhistle) else { return nil }
        let stopAt = min(3, atWhistle)
        let kickable = distance <= range || kicker?.finalSnapKick(distance: distance, quarter: quarter, seconds: stopAt,
                                                                  margin: margin, playoff: playoff) == true
        return kickable ? stopAt : nil
    }

    /// On a called pass the quarterback may check to the handoff the staff paired with it (#31). The check comes
    /// from its own stream, so the game's shared draws are unchanged until the play goes another way.
    private mutating func checkToRun(_ group: Formation, shortFront: ShortYardageFront?, safetyDown: Bool, margin: Int,
                                     staff: StaffPlan, event: inout PlayEvent) -> Bool {
        guard shortFront == nil,
              RunCheck.applies(quarter: quarter, seconds: seconds, margin: margin, down: down, distance: lineToGain - spot)
        else { return false }
        var line = RandomSource(seed: random.state ^ 0x1f83d9abfb41bd6b)
        guard let check = RunCheck.call(group: group, safetyDown: safetyDown, staff: staff, draw: line.unit()) else { return false }
        event.runCheck = check
        return true
    }

    private func bringSafetyForward(against offense: Int, plan: StaffPlan, distance: Int) -> Bool {
        guard down < 3 || distance <= 3 else { return false }
        let gains = recentRushes[offense].compactMap { $0 }
        guard gains.count >= 3, gains.reduce(0, +) >= gains.count * 5, gains.filter({ $0 >= 4 }).count >= 2 else { return false }
        let preference: Double
        switch plan.defense {
        case .press: preference = 0.88
        case .disguise: preference = 0.65
        case .quarters: preference = 0.36
        }
        // The defense chooses its front before it knows whether the offense will run or pass.
        var call = RandomSource(seed: random.state ^ 0xa6a20b9c79a3d751)
        return call.unit() < preference * (plan.defensiveAdaptation ?? 0.5)
    }

    private mutating func resolvePass(_ formation: Formation, attack: Attack, shell: Coverage, fiveRushers: Bool, help: Bool,
                                      learning: Double, defensiveLearning: Double, safetyDown: Bool,
                                      quickCall: Bool = false, overloadShare: Double = 0, event: inout PlayEvent) {
        var group = formation
        // A sideline call that already answers a rusher who keeps getting home stays on him. Otherwise the
        // protection is set by the pre-snap read, on its own stream, so the game's shared draws are unchanged.
        if event.pressureResponse != .protectEdge && event.pressureResponse != .protectInside {
            var aim = RandomSource(seed: random.state ^ 0x7b1c94e3a05d62f9)
            group.aimProtection(draw: aim.unit())
        }
        var concept = RandomSource(seed: random.state ^ 0xf0d826a6b529c147)
        let scoreMargin = side == 0 ? record.homePoints - record.awayPoints : record.awayPoints - record.homePoints
        group.callFirstRoute(for: attack, sideline: Self.needsSideline(quarter: quarter, seconds: seconds, margin: scoreMargin))
        group.callBackfieldRoute(for: attack, draw: &concept)
        var assignment = RandomSource(seed: random.state ^ 0xc248d3b708ef53a9)
        // With everyone released, the coordinator installs both reads before choosing the safety valve.
        // In protection calls the back or end who stays in has to be reserved first.
        let pattern = help ? nil : group.complementaryPattern(for: attack, excluding: nil, draw: &concept)
        let reserved = pattern.map { group.offense[$0.slot].id }
        let usualOutlet = group.secondaryReceiver(keptIn: help, draw: assignment.unit(), reserved: reserved)
        let backCanStay = group.personnel.emptyBackfield != true && group.back.position == .rb
            && group.back.id != group.target.id
        let outlet = event.pressureResponse == .protectInside && backCanStay ? group.back : usualOutlet
        var duties = group.coverageDuties(shell: shell, safetyDown: safetyDown, draw: &assignment)
        var pressureCall = RandomSource(seed: random.state ^ 0xb374c69e1025a83d)
        // Its own stream, so the existing pressure draws are unchanged.
        var design = RandomSource(seed: random.state ^ 0x6d1f3a9b2c4e8075)
        let overload = design.unit() < overloadShare
        let blitzer = fiveRushers ? group.blitz(helper: help ? outlet : nil, safetyDown: safetyDown, overload: overload,
                                                    duties: &duties, draw: &pressureCall) : nil
        let coverage = duties.grade(duties.short, in: shell) - 9 * defensiveLearning
        var front = RandomSource(seed: random.state ^ 0x66e5d046e23493cd)
        let aligned = (inside: group.interiorMatchup(overCenter: front.unit() < 0.25), outside: group.edgeMatchup)
        var inside = aligned.inside, outside = aligned.outside
        var stuntCall = RandomSource(seed: random.state ^ 0x5d2a9f3e81c7b604)
        let stunt = FrontStunt.call(inside: inside, outside: outside, read: rosters[1 - side].read,
                                    plan: rosters[1 - side].club.plan, passingDown: event.down >= 3 && event.toGo >= 5,
                                    draw: &stuntCall)
        if let stunt {
            inside = stunt.inside
            outside = stunt.outside
        }
        var matchup = PassMatchup(quarterback: group.passer, receiver: group.target, outlet: outlet,
                                  protection: outside.protection - 9 * learning, rush: outside.rush, coverage: coverage,
                                  attack: attack, shell: shell, yardsToGoal: 100 - spot, holdsOutlet: help)
        matchup.throwScatter = roof?.throwScatter ?? 1
        if attack == .quick && !quickCall && event.pressureResponse != .quickRelease { matchup.fullDropShare = ReceivingPlay.quickSystemFullDropShare }
        matchup.interiorRush = (inside.protection - 9 * learning, inside.rush)
        matchup.rushPersonnel = (outside.rusher, inside.rusher)
        matchup.throwingLane = ThrowingLaneFront(edge: (outside.rusher, outside.blocker), inside: (inside.rusher, inside.blocker),
                                                 rushSide: group.tackle.id == group.offense[2].id ? -1 : 1, insideOverCenter: inside.blocker.id == group.offense[4].id,
                                                 leftReceivers: [group.offense[7].id, group.offense[9].id], backID: group.back.id)
        matchup.scrambleSupport = (duties.short, duties.outlet)
        let leftRush = group.tackle.id == group.offense[2].id
        let safeties = leftRush ? [group.defense[9], group.defense[10]] : [group.defense[10], group.defense[9]]
        matchup.highSafeties = safetyDown ? [group.defense[10]] : safeties
        if matchup.yardsToGoal < 18 {
            let near = leftRush ? [7, 9] : [8, 10]
            matchup.scrambleSide = ScrambleCoverageSide(receiverIDs: Set(near.map { group.offense[$0].id }),
                                                        safetyID: safeties[0].id, backfieldID: group.back.id)
        }
        matchup.blitz = blitzer
        matchup.fiveRushers = fiveRushers
        let insideShade = front.unit() < (inside.blocker.position == .c ? 0.49 : 0.34)
        matchup.interiorShade = insideShade
        if help && outlet.position == .rb && blitzer?.helperPicksUp != true {
            // The back scans the front before either rush gets home. An attached end chips outside.
            let recognition = (front.unit() - 0.5) * max(4, (100 - outlet.skills.awareness) * 0.40)
            let frontThreat = insideShade ? 18.0 : -27.0
            let sidelineCall = event.pressureResponse?.insideHelpBias ?? 0
            // He reads the front as it lines up, before any twist.
            if aligned.inside.advantage - aligned.outside.advantage + frontThreat + sidelineCall + recognition > 3 {
                matchup.frontHelpLane = .interior
            }
        }
        if !help {
            var screenCall = RandomSource(seed: random.state ^ 0xbad8cf6d12a1f390)
            matchup.screen = group.screen(for: attack, outlet: outlet, duties: duties, inside: inside,
                                          blitz: blitzer, draw: &screenCall)
        }
        matchup.edgeWidth = outside.rusher.style.vertical
        let farSide = group.farEdgeMatchup
        if matchup.screen == nil {
            // The other tackle blocks the other edge on every called dropback. A screen invites the rush instead.
            matchup.farEdge = ProtectionDuel(lane: .edge, blocker: farSide.blocker, rusher: farSide.rusher,
                                             protection: farSide.protection - 9 * learning, rush: farSide.rush)
        }
        // The center and passer set the protection against the look the defense shows.
        matchup.protectionCallMiss = Passing.protectionCallMiss(center: group.offense[4], quarterback: group.passer,
                                                                stunt: stunt != nil, disguise: shell == .disguise, blitz: blitzer != nil)
        let secondSide = group.secondInteriorMatchup
        if matchup.screen == nil, blitzer?.blocker?.id != secondSide.blocker.id {
            // The opposite guard blocks the other defensive tackle on every called dropback, unless he has a blitzer (#430).
            matchup.secondInterior = ProtectionDuel(lane: .interior, blocker: secondSide.blocker, rusher: secondSide.rusher,
                                                    protection: secondSide.protection - 9 * learning, rush: secondSide.rush)
        }
        if matchup.screen == nil {
            var slideDraw = RandomSource(seed: random.state ^ 0xc1e5792b8222591d)
            let staffInside = event.pressureResponse == .protectInside
            if blitzer == nil, let secondDuel = matchup.secondInterior, inside.blocker.id != group.offense[4].id {
                // On a four-man rush the protection call sends the free center to the guard facing the bigger threat,
                // as the offensive staff reads the two defensive tackles (#430).
                if group.plannedSecondInteriorMatchup.advantage > group.plannedInteriorMatchup(overCenter: false).advantage {
                    matchup.secondLineSupport = group.lineSupport(for: secondDuel, blitz: blitzer, staffInside: staffInside,
                                                                  mirrored: true, called: true, draw: &slideDraw)
                } else {
                    matchup.lineSupport = group.lineSupport(for: inside, blitz: blitzer, staffInside: staffInside,
                                                             called: true, draw: &slideDraw)
                }
            } else {
                matchup.lineSupport = group.lineSupport(for: inside, blitz: blitzer, staffInside: staffInside, draw: &slideDraw)
            }
            if matchup.lineSupport == nil, matchup.secondLineSupport == nil, blitzer != nil,
               let secondDuel = matchup.secondInterior, inside.blocker.id != group.offense[4].id {
                // The center, free between two covered guards, can help the other side instead (#430).
                matchup.secondLineSupport = group.lineSupport(for: secondDuel, blitz: blitzer,
                                                              staffInside: event.pressureResponse == .protectInside,
                                                              mirrored: true, draw: &slideDraw)
            }
            if matchup.lineSupport == nil && matchup.secondLineSupport == nil {
                // The free man who is not needed inside slides out with the help, unless a back is chipping that edge.
                matchup.edgeSupport = group.edgeSupport(for: outside, inside: inside, blitz: blitzer,
                                                        staffInside: event.pressureResponse == .protectInside,
                                                        backOnEdge: help && matchup.frontHelpLane == .edge, draw: &slideDraw)
            }
            if !help {
                let protectors = Set([outside.blocker.id, inside.blocker.id, farSide.blocker.id, blitzer?.blocker?.id,
                                      matchup.lineSupport?.helper.id, matchup.edgeSupport?.helper.id].compactMap { $0 })
                matchup.runLookLineman = group.runLookLineman(on: event, attack: attack, keeping: protectors,
                                                             safetyDown: safetyDown, seed: random.state)
            }
        }
        matchup.backReadAlignment = group.backReadAlignment
        matchup.verticalReadAdjustment = rosters[side].club.plan.verticalReadAdjustment ?? 0
        let second = group.progressionRoute(for: attack, outlet: outlet, duties: duties, safetyDown: safetyDown,
                                            draw: &assignment, rushing: blitzer?.rusher.id, planned: pattern)
        if event.down >= 3 && event.toGo >= 5 && group.target.position != .rb
            && matchup.screen == nil && event.pressureResponse != .quickRelease && !quickCall {
            matchup.conversionDistance = event.toGo
        }
        let firstSplit = group.routeAlignment(for: group.target)
        let secondSplit = group.routeAlignment(for: second.receiver)
        matchup.verticalCall = VerticalPlayCall(down: event.down, distance: event.toGo, goal: matchup.yardsToGoal,
            expedited: event.pressureResponse == .quickRelease || quickCall, screen: matchup.screen != nil,
            primary: matchup.backReadAlignment == nil ? firstSplit : nil, secondary: secondSplit)
        matchup.primaryAlignment = firstSplit ?? .attached
        matchup.secondAlignment = secondSplit ?? .attached
        matchup.outletAlignment = group.routeAlignment(for: outlet) ?? .attached
        let bracket = group.bracketReceiver(duties: duties, second: second, boxSafety: safetyDown, rushing: blitzer?.rusher.id,
                                            shell: shell, plan: rosters[1 - side].club.plan, recent: recentDropbacks[side], seed: random.state)
        matchup.bracket = bracket
        let margin = side == 0 ? record.homePoints - record.awayPoints : record.awayPoints - record.homePoints
        matchup.finalPassingChance = down == 4 || (quarter >= 4 && seconds <= 6 && margin <= 0)
        let endsHalf = quarter == 2 || quarter >= 4
        let needsClock = quarter == 2 || margin <= 0
        let mustKeepGoing = endsHalf && needsClock && seconds <= 15 && (seconds <= 6 || timeouts[side] == 0)
        matchup.scrambleSituation = ScrambleSituation(down: down, distance: event.toGo, mustKeepGoing: mustKeepGoing)
        matchup.routeSupport = group.supportBehindRoutes(duties: duties, second: second, boxSafety: safetyDown,
                                                        rushing: blitzer?.rusher.id, bracket: bracket)
        matchup.catchHelp = group.receptionHelp(shell: shell, duties: duties, second: second, rushing: blitzer?.rusher.id,
                                                bracket: bracket, seed: random.state)
        matchup.openFieldChase = matchup.catchHelp.map {
            group.openFieldChase(help: $0, safetyDown: safetyDown, duties: duties, second: second, rushing: blitzer?.rusher.id)
        }
        matchup.secondRoute = second
        matchup.duties = duties
        matchup.coverageLearning = defensiveLearning * 9
        if safetyDown {
            matchup.safetyInRunSupport = true
            matchup.verticalReadAdjustment += max(0, group.passer.skills.awareness - 40) * 0.0015
        }
        event.attack = attack
        event.coverage = shell
        event.extraBlocker = help
        screenEscortID = matchup.screen?.blocker.id
        contactFacts = PassContactFacts()
        let draw = random.next()
        observePass?(event.offenseID, event.id, matchup, draw)
        var foul: OffensivePassFoul?
        var pass = Passing.resolve(matchup, seed: draw, onContact: { contactFacts = $0 },
                                   onOffensiveFoul: { foul = $0 }, onTackle: { event.tackle = $0 })
        event.offensivePassFoul = foul
        let farLed = pass.farEdgeLed == true
        let leadingEdge = farLed ? farSide : outside
        let secondLed = pass.secondInteriorLed == true
        let leadingInside = secondLed ? secondSide : inside
        let firstDuel = pass.rushLane == .interior ? leadingInside : leadingEdge
        let opposite = pass.rushLane == .interior ? leadingEdge : leadingInside
        pass.otherRush = RushAssignment(blockerID: opposite.blocker.id, rusherID: opposite.rusher.id)
        pass.stunt = stunt?.chart
        if pass.farEdge != nil {
            let trailing = farLed ? outside : farSide
            pass.oppositeEdge = RushAssignment(blockerID: trailing.blocker.id, rusherID: trailing.rusher.id)
        }
        if pass.secondInterior != nil {
            let trailing = secondLed ? inside : secondSide
            pass.oppositeInterior = RushAssignment(blockerID: trailing.blocker.id, rusherID: trailing.rusher.id)
        }
        let firstRusher: Athlete
        if pass.blitz?.arrivedFirst == true, let blitzer {
            pass.blitz?.displaced = RushAssignment(blockerID: firstDuel.blocker.id, rusherID: firstDuel.rusher.id)
            firstRusher = blitzer.rusher
            event.blockerID = blitzer.blocker?.id
        } else {
            firstRusher = firstDuel.rusher
            event.blockerID = firstDuel.blocker.id
        }
        let frontOpponent = matchup.frontHelpLane == .interior ? inside.rusher : outside.rusher
        let helpOpponent = blitzer.flatMap { $0.helperPicksUp ? $0.rusher : nil } ?? frontOpponent
        pass.pickup?.opponentID = helpOpponent.id
        event.pass = pass
        event.yards = pass.yards
        event.passerID = group.passer.id
        event.firstReadID = group.target.id
        event.rusherID = firstRusher.id
        let primary = pass.lookedDeep ? duties.deep : duties.short
        let secondThrow = pass.secondRead?.targeted == true
        let coveringTarget = pass.target == .outlet ? duties.outlet : (secondThrow ? second.defender : primary)
        event.coverID = primary.id
        let receiver = pass.target == .outlet ? outlet : (secondThrow ? second.receiver : group.target)
        if pass.target != nil { event.targetID = receiver.id }
        if pass.pressured { event.defenderID = firstRusher.id }
        let description: String
        var tipNote = ""
        switch pass.result {
        case .caught:
            event.kind = .completion
            description = "\(group.passer.name) found \(receiver.name)"
        case .incomplete, .thrownAway:
            event.kind = .incompletion
            if pass.result == .thrownAway { description = "\(group.passer.name) threw it away" }
            else if pass.drop == true { description = "\(receiver.name) dropped a catchable ball" }
            else if pass.catchable == true, pass.breakupContact == .receiver, let credited = pass.breakupByID,
                    let defender = group.defense.first(where: { $0.id == credited }) {
                description = "\(defender.name) broke up the pass to \(receiver.name)"
            }
            else if let batted = pass.lineDeflection, let batter = group.defense.first(where: { $0.id == batted.batterID }) {
                description = "\(batter.name) batted down the pass to \(receiver.name) at the line"
            }
            else { description = "The pass to \(receiver.name) fell incomplete" }
        case .intercepted:
            event.kind = .interception
            let tipped = pass.lineDeflection?.catcherID.flatMap { id in group.defense.first { $0.id == id } }
            let interceptor = tipped ?? pass.catchPointDefenderID.flatMap { id in group.defense.first { $0.id == id } } ?? coveringTarget
            event.defenderID = interceptor.id
            description = "\(interceptor.name) intercepted \(group.passer.name)"
            if let batted = pass.lineDeflection, let batter = group.defense.first(where: { $0.id == batted.batterID }) {
                tipNote = batter.id == interceptor.id ? " He tipped the throw at the line and caught it." :
                    " \(batter.name) tipped the throw at the line."
            }
        case .sacked:
            event.kind = .sack
            let finisher = pass.sackFinish.flatMap { finish in group.defense.first { $0.id == finish.firstID } } ?? firstRusher
            event.defenderID = finisher.id
            if let shared = pass.sackFinish?.sharedID, let partner = group.defense.first(where: { $0.id == shared }) {
                description = "\(finisher.name) and \(partner.name) sacked \(group.passer.name)"
            } else {
                description = "\(finisher.name) sacked \(group.passer.name)"
            }
        case .scrambled:
            event.kind = .scramble
            event.carrierID = group.passer.id
            description = pass.scrambleSlide == true ? "\(group.passer.name) scrambled and slid" : "\(group.passer.name) scrambled"
        }
        event.detail = description + ". " + pass.observation + tipNote
        if let read = pass.secondRead, read.open == false && !read.targeted {
            event.detail += " \(second.defender.name) stayed with \(second.receiver.name)."
        }
        if let note = pass.matchupNote { event.detail += " " + note }
        if pass.deepSafetyID != nil {
            event.detail += " \(primary.name) took the deep assignment on \(group.target.name)."
        }
        if let read = pass.outletCoverage {
            event.detail += read.open ? " \(receiver.name) found space underneath \(coveringTarget.name)." :
                " \(coveringTarget.name) stayed with \(receiver.name) on the checkdown."
        }
        if let pickup = pass.pickup {
            if pickup.boughtRelease {
                event.detail += " \(outlet.name) met \(helpOpponent.name) and bought time for the \(pass.lookedDeep ? "deep" : "short") read."
            } else if pickup.madeContact {
                event.detail += " \(outlet.name) stayed in and got a hand on \(helpOpponent.name)."
            } else {
                event.detail += " \(outlet.name) gave up his outlet route but missed the pickup on \(helpOpponent.name)."
            }
        }
    }

    /// The players who broke the huddle: the units from this offense's last snap, or the top of each depth chart.
    /// The whistle has its own stream, so a coach's rare fourth-down choice can still get a legal snap.
    private func preSnapFoul(attackers: AvailableRoster, defenders: AvailableRoster, distance: Int) -> PreSnapFoul? {
        let last = record.events.last { $0.offenseID == attackers.club.id && $0.offensiveUnit.count == 11
            && $0.defensiveUnit.count == 11 && ($0.pass != nil || $0.kind == .run) }
        func unit(_ ids: [Int]?, _ roster: AvailableRoster, _ shape: [(Position, Int)]) -> [Athlete] {
            if let ids {
                let players = ids.compactMap { id in roster.healthy.first { $0.id == id } }
                if players.count == 11 { return players }
            }
            return shape.flatMap { position, count in (roster.byPosition[position] ?? []).prefix(count) }
        }
        let offense = unit(last?.offensiveUnit, attackers, [(.qb, 1), (.rb, 1), (.wr, 3), (.te, 1), (.ot, 2), (.og, 2), (.c, 1)])
        let defense = unit(last?.defensiveUnit, defenders, [(.edge, 2), (.dt, 2), (.lb, 2), (.cb, 3), (.s, 2)])
        let snap = PreSnapFoul.Snap(down: down, toGo: distance, yardsToGoal: 100 - spot,
                                    twoMinute: (quarter == 2 || quarter >= 4) && seconds <= 120, road: side == 1)
        return PreSnapFoul.resolve(offense: offense, defense: defense, snap: snap, seed: random.state,
                                   offenseRate: attackers.club.plan.preSnapFlagRate, defenseRate: defenders.club.plan.preSnapFlagRate)
    }

    private mutating func chooseSneak(_ group: Formation, front: ShortYardageFront?, inPlaceOfPass: Bool,
                                      event: inout PlayEvent) -> Bool {
        guard let front, QuarterbackSneak.eligible(down: down, toGo: event.toGo, yardsToGoal: 100 - spot) else { return false }
        // At the one, preserve the calls already committed to the back. The
        // remaining choice is whether to throw or take the immediate center gap.
        if inPlaceOfPass {
            guard spot == 99, QuarterbackSneak.clockAllowsGoalRun(quarter: quarter, seconds: seconds, timeouts: timeouts[side],
                                                                 down: down, playoff: playoff) else { return false }
        } else if spot == 99 || event.personnel?.underCenter == false { return false }
        let offense = rosters[side].club.plan
        var call = RandomSource(seed: random.state ^ 0xad3831d7918c6a51)
        let left = QuarterbackSneak.Gap(in: group, left: true)
        let right = QuarterbackSneak.Gap(in: group, left: false)
        let recognition = min(0.88, max(0.12, 0.5 + (left.leverage - right.leverage) * group.passer.skills.awareness / 7_000))
        let gap = call.unit() < recognition ? left : right
        let preference = QuarterbackSneak.share(group: group, plan: offense, wear: wear[group.passer.id, default: 0],
                                                 leverage: gap.leverage, pinched: front.pinched)
        let clearance = event.personnel?.underCenter == true
            ? ShortYardageCall.sneakClearance(down: down, leverage: gap.leverage, pinched: front.pinched) : 1
        if call.unit() < preference * (inPlaceOfPass ? 0.75 : clearance) {
            let sneak = QuarterbackSneak.run(group: group, gap: gap, pinched: front.pinched, yardsToGoal: 100 - spot, draw: &call)
            event.attack = offense.offense
            event.shortYardage = front
            event.shortYardage?.assignSneak(gap)
            event.sneak = sneak.evidence
            event.carrierID = group.passer.id
            event.yards = sneak.yards
            event.detail = "\(group.passer.name) followed \(gap.center.name) on the quarterback sneak."
            finishCarry(group.passer, event: &event)
            return true
        }
        return false
    }

    private mutating func resolveRun(_ group: Formation, safetyDown: Bool, frontBlock: inout RushAssignment?,
                                     event: inout PlayEvent) {
        let zone = group.runConcept == .wideZone
        let back = group.back
        var jointFinish: (spot: Double, credit: TackleCredit)?
        var chaseCredit: TackleCredit?
        let offense = rosters[side].club.plan
        if chooseSneak(group, front: event.shortYardage, inPlaceOfPass: false, event: &event) { return }
        event.handoffConcept = group.runConcept
        let share = ReadOption.callShare(quarterback: group.passer, back: back, plan: offense, edge: group.edge)
        var mesh = RandomSource(seed: random.state ^ 0xd38d8ad4bcf7ec11)
        var track = RandomSource(seed: random.state ^ 0x452821e638d01377)
        let workload = max(0.45, 1 - wear[group.passer.id, default: 0] * 0.45)
        // A check at the line is a handoff behind the ends, not an option or a motion sweep.
        if event.runCheck == nil && mesh.unit() < share * workload {
            let recent = record.events.suffix(35).filter { $0.offenseID == event.offenseID && $0.readOption?.kept == true }.count
            var option = ReadOption(group: group, offense: offense, defense: rosters[1 - side].club.plan,
                                    safetyDown: safetyDown, priorKeeps: recent, draw: &mesh)
            event.shortYardage?.assign(in: group, zone: zone, option: option, draw: track.unit())
            if option.kept {
                event.carrierID = group.passer.id
                event.yards = option.keeperYards(group: group, safetyDown: safetyDown, yardsToGoal: 100 - spot,
                                                toGo: lineToGain - spot, down: down, front: event.shortYardage, draw: &mesh)
                event.readOption = option
                event.detail = "\(group.passer.name) kept the read option against \(group.edge.name)."
                if !option.slid { finishCarry(group.passer, event: &event) }
                return
            }
            event.readOption = option
        } else {
            event.chartedHandoff = true
            var motion = RandomSource(seed: random.state ^ 0xeef1a34289d407c1)
            if event.runCheck == nil, let sweep = JetSweep.call(in: group, plan: offense, down: down, toGo: lineToGain - spot,
                                         wear: wear, random: &motion) {
                event.receiverMotion = sweep.chart
                if sweep.handoff {
                    let under = event.personnel?.underCenter ?? (motion.unit() < (offense.offense == .zone ? 0.62 : 0.35))
                    event.personnel?.underCenter = under
                    let result = sweep.carry(underCenter: under, safetyDown: safetyDown,
                        shell: rosters[1 - side].club.plan.defense, yardsToGoal: 100 - spot, random: &motion)
                    event.handoffConcept = nil
                    event.receiverMotion = result.chart
                    event.carrierID = sweep.receiver.id
                    event.yards = result.yards
                    event.kind = .run
                    event.detail = "\(sweep.receiver.name) took the jet handoff."
                    if let id = result.chart.finisherID, group.defense.contains(where: { $0.id == id }) {
                        finishCarry(sweep.receiver, event: &event)
                    }
                    return
                }
            }
            event.shortYardage?.assign(in: group, zone: zone, option: nil, draw: track.unit())
        }
        let boxSafety = group.defense[9], safety = group.defense[safetyDown ? 10 : 9]
        let support = safetyDown ? 0.08 + (boxSafety.skills.awareness + boxSafety.skills.power) / 1_600 : 0
        let laneDraw = random.unit()
        // The front's blocks are charted and timed before the lane is read, from the same streams as before.
        var timing = RandomSource(seed: random.state ^ 0x41c64e6d)
        let decisionDraw = timing.unit()
        let tired = max(0, wear[back.id, default: 0] - 0.55)
        var frontDraw = RandomSource(seed: timing.state ^ 0x55aec327f217a381)
        let approach = event.shortYardage == nil ? HandoffApproach(in: group, zone: zone,
            optionGive: event.readOption != nil, underCenter: event.personnel?.underCenter,
            tired: tired, random: &frontDraw) : nil
        let combination = approach.map { _ in RunFrontContact.Combination(in: group, random: &frontDraw) }
        // The blocks are timed on their own streams from this seed. Reading it draws nothing.
        let blockSeed = random.state ^ 0x6a09e667f3bcc909
        var duels: Double?
        if let combination, let approach {
            let scheme = RunBlocking.assign(in: group, zone: zone, optionGive: event.readOption != nil,
                                            combination: combination, safetyDown: safetyDown)
            event.runBlocks = scheme.blocks
            event.runUnblocked = scheme.unblocked.isEmpty ? nil : scheme.unblocked
            // The line's share of the room comes from the duels as the players' skills and the scheme's timing make them;
            // the snap's luck stays in the lane draw.
            let timed = RunBlocking.time(scheme.blocks, in: group, read: nil, safetyDown: safetyDown, zone: zone, seed: blockSeed,
                                         expected: true)
            duels = RunBlocking.laneTerm(timed, unblocked: scheme.unblocked, in: group, safetyDown: safetyDown, approach: approach)
        }
        // The box duels decide how much room the line makes; a front with no charted blocks keeps the line's overall rating.
        let lineTerm = duels.map { RunBlocking.laneScale * ($0 - RunBlocking.laneAnchor) } ?? (group.runBlock - group.pursuit) * 0.008
        let usualLane = laneDraw + lineTerm
            + (zone ? -0.10 : 0.16) * (group.edge.style.vertical - 0.5)
        let blockedLane = event.shortYardage.map { front in
            usualLane + (laneDraw + front.lane(in: group) - usualLane) * front.alignmentWeight
        } ?? usualLane
        let initialLane = blockedLane + (event.readOption?.handoffLaneAdjustment ?? 0)
        let lane = initialLane - support
        var read = RunRead(space: lane, zone: zone, back: back, draw: decisionDraw)
        let unblockedTrack = read.lane == .open
        let earlyRead = RunRead(space: 0, zone: zone, back: back, draw: decisionDraw)
        let frontContact = approach.flatMap { RunFrontContact(in: group, zone: zone,
            optionGive: event.readOption != nil, approach: $0, read: read, earlyRead: earlyRead,
            combination: combination, onFirstThreat: { blocker, defender in
                frontBlock = RushAssignment(blockerID: blocker.id, rusherID: defender.id)
            }, random: &frontDraw) }
        if frontContact?.acrossAtExchange == true { read = earlyRead }
        let timingGain = read.timingYards(zone: zone)
        let escape = min(0.42, max(0.16, 0.31 + (back.skills.speed - safety.skills.speed) * 0.003 - tired * 0.15))
        let yards: Double
        if read.lane == .penetration {
            let wrap = random.unit()
            var gapDraw = RandomSource(seed: frontDraw.state ^ 0x727f8f31586adf13)
            let gap: HandoffGapRead?
            if event.readOption == nil, initialLane < 0.20, let combination, let approach {
                let leadTarget = group.personnel.offensivePackage?.usesLeadBack == true
                    ? event.runBlocks?.first(where: { $0.blockerID == group.offense[10].id })?.defenderID : nil
                gap = HandoffGapRead(in: group, combination: combination, approach: approach, read: read,
                                    zone: zone, safetyDown: safetyDown, front: frontContact, leadTarget: leadTarget,
                                    random: &gapDraw)
            } else { gap = nil }
            read.climbingBlock = gap?.chart
            if let gap, !gap.chart.blockerSealed, let approach {
                let finish = gap.finish(runner: back, approach: approach, pressed: read.pressed, zone: zone,
                                        tired: tired, wrap: wrap, random: &gapDraw)
                yards = finish.yards
                let mark = Int(gap.depth.rounded()), defender = gap.arrival.defender
                read.firstContact = RunRead.Contact(defenderID: defender.id, escaped: finish.escaped,
                                                    yardsFromLine: mark >= -spot ? mark : nil)
                read.fitTrack = gap.arrival.track
                runFacts = runContactFacts(RunSupportTrack(fit: gap.arrival, runner: back, pressed: read.pressed, seed: random.state),
                                           safetyDown: safetyDown)
                event.detail = "\(defender.name) met \(back.name) in the backfield."
            } else if let contact = frontContact, initialLane < 0.20 || contact.acrossAtExchange {
                let finish = contact.finish(back: back, tired: tired, wrap: wrap, random: &frontDraw)
                if finish.escaped, unblockedTrack {
                    let lostTime = min(1.0, (finish.yards - contact.depth) / (4.4 + back.skills.speed * 0.030))
                    let stride = max(0, frontDraw.unit() - lostTime * 0.18)
                    let open = RunFrontContact.openField(back: back, safety: safety, stride: stride)
                    yards = max(finish.yards, contact.depth + open.yards - lostTime * (2.7 + safety.skills.speed * 0.018))
                } else {
                    yards = finish.yards
                }
                let mark = Int(contact.depth.rounded())
                if mark < 100 - spot {
                    let block = RunRead.Contact.Block(blockerID: contact.blocker.id,
                        exchangeTenths: Int((contact.exchangeTime * 10).rounded()),
                        contactTenths: Int((contact.contactTime * 10).rounded()), beatenAtExchange: contact.acrossAtExchange)
                    read.firstContact = RunRead.Contact(defenderID: contact.defender.id, escaped: finish.escaped,
                                                        yardsFromLine: mark >= -spot ? mark : nil, block: block)
                }
                if let approach {
                    // The same landmark the gap read gives this handoff.
                    let track: RunFitArrival.Track = zone && approach.width > 3.5 ? .outside : .inside
                    runFacts = runContactFacts(RunSupportTrack(track: track, width: approach.width * RunFitArrival.playSide(group),
                                                               runner: back, pressed: read.pressed, seed: random.state), safetyDown: safetyDown)
                }
                event.detail = "\(contact.defender.name) beat \(contact.blocker.name) to \(back.name)'s track."
            } else if let front = event.shortYardage, (5...9).contains(front.yardsToGoal),
                      front.alignmentWeight < 1, event.readOption == nil, initialLane < 0.20,
                      let timed = shortFieldPenetration(in: group, front: front, zone: zone,
                          underCenter: event.personnel?.underCenter, read: read, earlyRead: earlyRead,
                          tired: tired, wrap: wrap, draw: &frontDraw, safetyDown: safetyDown) {
                read.firstContact = timed.contact
                read.fitTrack = timed.track
                yards = timed.yards
                runFacts = timed.facts
                event.detail = "\(timed.defender) met \(back.name) on the assigned track."
            } else {
                let first = initialLane >= 0.20 ? boxSafety.id : event.shortYardage?.defenderID
                let front = group.defense.first { $0.id == first } ?? group.defense[4]
                let wall = LinebackerRunFit(runnerAwareness: back.skills.awareness, runnerPower: back.skills.power, defender: front.skills)
                let gain = 0.98 + wall.powerAdvantage * 0.009 - wrap * (zone ? 2.8 : 2.0) + timingGain + wall.readAdvantage * 0.4
                let penetration = min(1.25, (0.20 - lane) * 5)
                yards = gain + min(0, gain) * penetration
                if let first, Int(yards.rounded()) < 100 - spot {
                    read.firstContact = RunRead.Contact(defenderID: first, escaped: false)
                }
                event.detail = initialLane >= 0.20 ? "\(boxSafety.name) filled the crease before \(back.name) could clear the line." :
                    "\(back.name) met penetration behind the line."
            }
        } else if lane > 0.82 && random.unit() < escape {
            let open = RunFrontContact.openField(back: back, safety: safety, stride: random.unit())
            if open.outran, event.shortYardage == nil, event.readOption == nil,
               let race = BreakawayPursuit.resolve(in: group, zone: zone, safetyDown: safetyDown,
                    shell: rosters[1 - side].club.plan.defense, read: read, fatigue: tired,
                    yardsToGoal: 100 - spot, seed: random.state, projectedGain: open.yards + timingGain) {
                yards = Double(race.yards)
                read.firstContact = race.firstContact
                read.openStop = race.stop
                event.detail = "\(back.name) cleared \(safety.name)'s first pursuit angle."
            } else if let front = event.shortYardage, (5...9).contains(front.yardsToGoal),
                      event.readOption == nil, let assignedTrack = front.track {
                let track: RunFitArrival.Track = assignedTrack == .outside ? .outside : .inside
                var flow = RandomSource(seed: random.state ^ 0xa91f072bc355d4e3)
                let width = RunFitArrival.landmark(track, unit: flow.unit()) * RunFitArrival.playSide(group)
                let path = RunSupportTrack(track: track, width: width, runner: back, pressed: read.pressed, seed: random.state)
                let projected = open.yards + timingGain
                if let finish = ShortFieldPursuit.resolve(in: group, path: path, after: 0, avoiding: safety.id,
                        projected: projected, yardsToGoal: front.yardsToGoal,
                        shell: rosters[1 - side].club.plan.defense, safetyDown: safetyDown,
                        space: min(1, (lane - 0.20) / 0.80), zone: zone, tired: tired, seed: random.state) {
                    yards = finish.yards
                    read.firstContact = finish.firstContact
                    read.openStop = finish.stop
                    read.fitTrack = track
                    runFacts = runContactFacts(path, safetyDown: safetyDown, goalLine: front.yardsToGoal)
                    event.detail = "Coverage stopped \(back.name) after he cleared the line."
                } else {
                    yards = projected
                    event.detail = clearLaneDetail(for: back, against: safety, outran: open.outran)
                }
            } else {
                yards = open.yards + timingGain
                event.detail = clearLaneDetail(for: back, against: safety, outran: open.outran)
            }
        } else {
            let space = min(1, (lane - 0.20) / 0.80)
            var fitDraw = RandomSource(seed: random.state ^ 0xa91f072bc355d4e3)
            let backside = BacksideRunBlock.read(in: group, zone: zone, runner: read,
                assigned: event.shortYardage != nil || event.readOption != nil, seed: fitDraw.state)
            read.backsideBlock = backside?.block
            let track = RunFitArrival.runnerTrack(in: group, zone: zone, read: read, front: event.shortYardage,
                                                  optionGive: event.readOption != nil, draw: fitDraw.unit(), backside: backside,
                                                  chasedMotion: event.receiverMotion?.edgeFollowed == true)
            let arrival = RunFitArrival(in: group, track: track, space: space, safetyDown: safetyDown,
                                        scraping: event.readOption?.scrapeID, draw: &fitDraw)
            func matchup(_ defender: Athlete) -> LinebackerRunFit {
                LinebackerRunFit(runnerAwareness: back.skills.awareness, runnerPower: back.skills.power,
                                 defender: defender.skills)
            }
            var defender = arrival.defender, fit = matchup(defender)
            let stride = random.unit(), escapeDraw = timing.unit(), angle = timing.unit()
            var wrap = (neutral: 1.8, gained: fit.carryAfterContact(space: space, stride: stride, angle: angle, tired: tired))
            var contactDepth = fit.contactDepth(space: space, stride: stride, timingGain: timingGain, neutralCarry: wrap.neutral)
                - (event.shortYardage?.contactDepthCost ?? 0)
            let fittedDepth = contactDepth
            var firstSupport: SupportRunContact?
            if event.readOption == nil, event.shortYardage == nil,
               let intercept = arrival.secondaryContact(in: group, before: contactDepth,
                   shell: rosters[1 - side].club.plan.defense, safetyDown: safetyDown, pressed: read.pressed, seed: random.state) {
                firstSupport = intercept
                defender = intercept.player
                contactDepth = intercept.depth
                fit = matchup(defender)
                wrap.gained = fit.carryAfterContact(space: space, stride: stride, angle: angle, tired: tired)
            }
            let escaped = escapeDraw < fit.escapeChance(space: space, zone: zone, tired: tired)
            if !escaped {
                if let support = firstSupport {
                    if let stopped = arrival.closingFit(after: support, fittedDepth: fittedDepth,
                                                        soloTravel: wrap.gained, runner: back, tired: tired) {
                        jointFinish = (stopped.depth, TackleCredit(playerID: support.player.id, assistID: arrival.defender.id,
                                                                   shared: stopped.shared))
                    }
                } else if event.readOption == nil, event.shortYardage == nil {
                    if fittedDepth < 0, let approach {
                        wrap.gained = arrival.travelThroughBackfieldWrap(at: fittedDepth, ordinary: wrap.gained,
                            approach: approach, runner: back, pressed: read.pressed, tired: tired, seed: random.state)
                    } else if Int(fittedDepth.rounded()) < 100 - spot {
                        wrap.gained = arrival.travelInPursuit(at: fittedDepth, ordinary: wrap.gained, runner: back,
                                                            tired: tired, pressed: read.pressed, seed: random.state)
                    }
                    if let support = arrival.closingSupport(in: group, at: fittedDepth, soloTravel: wrap.gained,
                            shell: rosters[1 - side].club.plan.defense, safetyDown: safetyDown, pressed: read.pressed,
                            tired: tired, seed: random.state) {
                        jointFinish = (support.depth, TackleCredit(playerID: defender.id, assistID: support.player.id,
                                                                   shared: support.shared))
                    }
                    if fittedDepth >= 0, Int(fittedDepth.rounded()) < 100 - spot, let blocks = event.runBlocks {
                        // Every other box defender's race to the wrap is run here, so whether one joined is decided.
                        pileDecided = true
                        if let trailer = arrival.trailingFit(in: group, at: fittedDepth, soloTravel: wrap.gained,
                               blocks: RunBlocking.time(blocks, in: group, read: read, safetyDown: safetyDown, zone: zone, seed: blockSeed),
                               safetyDown: safetyDown, pressed: read.pressed, tired: tired, seed: random.state),
                           trailer.depth < jointFinish?.spot ?? .infinity {
                            jointFinish = (trailer.depth, TackleCredit(playerID: defender.id, assistID: trailer.player.id,
                                                                       shared: trailer.shared))
                        }
                    }
                }
            }
            // A back who slips the first tackler runs on until the next pursuer reaches him (#380). Each pursuer
            // either finishes the run with his own wrap or is slipped in turn; past the last one the back is in
            // the open field. Drawn on its own stream from this play's seed.
            var afterEscape = 0.0
            var chaseTackle: TackleCredit?
            if escaped {
                var chase = RandomSource(seed: timing.state ^ 0x2545f4914f6cdd1d)
                let pursuers = [group.defense[9], group.defense[10]].filter { $0.id != defender.id }
                var finished = false
                for (index, pursuer) in pursuers.enumerated() {
                    afterEscape += 1.5 + Double(index) * 2 + chase.unit() * 4
                    let next = matchup(pursuer)
                    if chase.unit() < next.escapeChance(space: space, zone: zone, tired: tired) { continue }
                    afterEscape += next.carryThroughContact(space: space, stride: chase.unit(), angle: chase.unit(), tired: tired).gained
                    chaseTackle = TackleCredit(playerID: pursuer.id)
                    finished = true
                    break
                }
                if !finished, let last = pursuers.last {
                    afterEscape += RunFrontContact.openField(back: back, safety: last, stride: chase.unit()).yards
                }
            }
            let projected = contactDepth + wrap.gained + afterEscape
            let path = RunSupportTrack(fit: arrival, runner: back, pressed: read.pressed, seed: random.state)
            let pursuitGoal = event.shortYardage.flatMap { front in
                escaped && (5...9).contains(front.yardsToGoal) ? front.yardsToGoal : nil
            }
            let stop = pursuitGoal.flatMap { goal in
                ShortFieldPursuit.resolve(in: group, path: path, after: contactDepth, avoiding: arrival.defender.id,
                                          projected: projected, yardsToGoal: goal, shell: rosters[1 - side].club.plan.defense,
                                          safetyDown: safetyDown, space: space, zone: zone, tired: tired, seed: random.state)
            }
            yards = stop?.yards ?? projected
            read.openStop = stop?.stop
            chaseCredit = stop == nil ? chaseTackle : nil
            if Int(contactDepth.rounded()) < 100 - spot {
                let mark = Int(contactDepth.rounded())
                read.firstContact = RunRead.Contact(defenderID: defender.id, escaped: escaped, yardsFromLine: mark >= -spot ? mark : nil)
                read.fitTrack = track
                if event.receiverMotion == nil, event.shortYardage == nil, event.readOption == nil {
                    // Receiver blocks can matter on the yards the runner gains after breaking contact.
                    let end = min(Double(100 - spot), max(contactDepth, jointFinish?.spot ?? yards))
                    let perimeter = arrival.receiverBlocks(in: group, before: contactDepth, through: end,
                        shell: rosters[1 - side].club.plan.defense, safetyDown: safetyDown,
                        pressed: read.pressed, seed: random.state)
                    read.receiverBlock = perimeter.sealed
                    read.shedReceiverBlock = perimeter.shed
                }
            }
            runFacts = runContactFacts(path, safetyDown: safetyDown, goalLine: stop == nil ? nil : pursuitGoal)
            event.detail = read.pressed ? "\(back.name) pressed the block before cutting upfield." : "\(back.name) got downhill immediately."
        }
        event.runRead = read
        if let blocks = event.runBlocks {
            event.runBlocks = RunBlocking.time(blocks, in: group, read: read, safetyDown: safetyDown, zone: zone, seed: blockSeed)
        }
        event.carrierID = back.id
        event.yards = Int(yards.rounded())
        finishCarry(back, event: &event)
        if let chaseCredit { event.tackle = chaseCredit }
        if let jointFinish {
            event.yards = Int(jointFinish.spot.rounded())
            event.tackle = jointFinish.credit
        }
    }

    /// Place an established first wrap from the short-yardage block's actual contact.
    private func shortFieldPenetration(
        in group: Formation, front: ShortYardageFront, zone: Bool, underCenter: Bool?, read: RunRead,
        earlyRead: RunRead, tired: Double, wrap: Double, draw: inout RandomSource, safetyDown: Bool
    ) -> (yards: Double, contact: RunRead.Contact, track: RunFitArrival.Track, facts: RunContactFacts, defender: String)? {
        guard let shortTrack = front.track else { return nil }
        let approach = HandoffApproach(in: group, zone: zone, optionGive: false, underCenter: underCenter,
                                       tired: tired, shortTrack: shortTrack, random: &draw)
        guard let first = RunFrontContact(in: group, zone: zone, optionGive: false, approach: approach,
                                          read: read, earlyRead: earlyRead, shortFront: front, random: &draw) else { return nil }
        let finished = first.finish(back: group.back, tired: tired, wrap: wrap, canEscape: false, random: &draw)
        let mark = Int(first.depth.rounded())
        let block = RunRead.Contact.Block(blockerID: first.blocker.id,
            exchangeTenths: Int((first.exchangeTime * 10).rounded()),
            contactTenths: Int((first.contactTime * 10).rounded()), beatenAtExchange: first.acrossAtExchange)
        let contact = RunRead.Contact(defenderID: first.defender.id, escaped: false,
                                      yardsFromLine: mark >= -spot ? mark : nil, block: block)
        let track: RunFitArrival.Track = shortTrack == .outside ? .outside : .inside
        let path = RunSupportTrack(track: track, width: approach.width * RunFitArrival.playSide(group),
                                   runner: group.back, pressed: read.pressed, seed: random.state)
        let facts = runContactFacts(path, safetyDown: safetyDown)
        return (finished.yards, contact, track, facts, first.defender.name)
    }

    private func clearLaneDetail(for back: Athlete, against safety: Athlete, outran: Bool) -> String {
        outran ? "\(back.name) outran \(safety.name) down the sideline."
            : "\(back.name) beat \(safety.name)'s pursuit into open field."
    }

    /// The run's support players start from the same seed the run gives them.
    private func runContactFacts(_ track: RunSupportTrack, safetyDown: Bool, goalLine: Int? = nil) -> RunContactFacts {
        RunContactFacts(track: track, supportSeed: random.state, shell: rosters[1 - side].club.plan.defense,
                        safetyDown: safetyDown, goalLine: goalLine)
    }

    /// A loose ball on a designed run uses the run's own track for its runner. A carry that worked none out
    /// (a sneak, a kept option, a jet sweep, a breakaway or a stop in the hole) gets one of the same kind,
    /// drawn from its own stream.
    private func runContactFacts(_ event: PlayEvent, group: Formation, carrier: Athlete, safetyDown: Bool) -> RunContactFacts {
        if let runFacts { return runFacts }
        var draw = RandomSource(seed: random.state ^ 0x2545f4914f6cdd1d)
        let track: RunFitArrival.Track = event.receiverMotion != nil || event.readOption?.kept == true
            ? .outside : event.runRead?.fitTrack ?? .inside
        let width = RunFitArrival.landmark(track, unit: draw.unit()) * RunFitArrival.playSide(group)
        let seed = draw.next()
        return RunContactFacts(track: RunSupportTrack(track: track, width: width, runner: carrier,
                                                      pressed: event.runRead?.pressed ?? false, seed: seed),
                               supportSeed: seed, shell: rosters[1 - side].club.plan.defense, safetyDown: safetyDown)
    }

    /// The same chance as before that the runner loses the ball, from the same draw. The carry keeps its
    /// yards and credits, and the loose ball is resolved like any other after the play.
    private mutating func finishCarry(_ carrier: Athlete, event: inout PlayEvent) {
        carryFumbled = random.unit() < max(0.002, 0.011 - (carrier.skills.hands - 65) * 0.00035) * rosters[side].club.plan.fumbleRate
        event.kind = .run
    }

    private mutating func handleBall(_ event: inout PlayEvent, group: Formation) {
        if event.kind == .interception {
            let depth = event.pass?.interceptionDepth ?? (event.pass?.target == .downfield ? random.integer(12...28) : random.integer(1...10))
            let catchSpot = ReceivingPlay.interceptionSpot(from: spot, airYards: depth)
            if catchSpot > 0, resolveInterceptionReturn(at: max(-9, 100 - spot - depth), group: group, event: &event) { return }
            if catchSpot >= 100 { changePossession(at: 20) }
            else if catchSpot > 0 { changePossession(at: 100 - catchSpot) }
            else {
                // Secured in the passing team's end zone: the interception is a score at the catch.
                event.returnerID = event.defenderID
                event.returnYards = 0
                event.detail += " Returned for a defensive touchdown."
                touchdown(for: 1 - side, event: &event)
            }
            return
        }
        event.yards = min(100 - spot, max(-spot, event.yards))
        spot += event.yards
        if let loose = event.contactFumble, loose.travel != nil {
            settle(loose, event: &event)
        } else if event.kind == .fumble || event.contactFumble?.lost == true {
            changePossession(at: spot >= 100 ? 20 : max(1, 100 - spot))
        } else if spot >= 100 {
            touchdown(for: side, event: &event)
        } else if spot <= 0 {
            score(2, for: 1 - side, event: &event)
            event.detail += " Safety."
            changePossession()
            pendingKickoff = .safety
        } else if var foul = PersonalFoul.resolve(on: event, offense: group.offense, defense: group.defense, seed: random.state) {
            let names = (group.offense + group.defense).reduce(into: [Int: String]()) { $0[$1.id] = $1.name }
            foul.yards = PersonalFoul.enforced(from: spot, onDefense: foul.onDefense)
            let reached = spot >= lineToGain
            if foul.onDefense {
                // Marked off from the end of the run, with an automatic first down.
                if !reached { foul.gaveFirstDown = true }
                spot += foul.yards
                firstDown(&event)
            } else if reached {
                // A foul after the line to gain was made: first and ten from where the yards leave the ball.
                spot -= foul.yards
                firstDown(&event)
            } else if down == 4 {
                // The ball goes over on downs, and the yards are marked off against the team that lost it.
                event.detail += " Turnover on downs."
                changePossession(at: 100 - (spot - foul.yards))
            } else {
                spot -= foul.yards
                down += 1
            }
            event.personalFoul = foul
            event.detail += " \(foul.kind.rawValue) on \(names[foul.playerID] ?? "the \(foul.onDefense ? "defense" : "offense")"), \(foul.yards) yards"
                + (foul.onDefense ? " and an automatic first down." : ".")
        } else if spot >= lineToGain {
            firstDown(&event)
        } else if down == 4 {
            event.detail += " Turnover on downs."
            changePossession(at: 100 - spot)
        } else {
            down += 1
        }
    }

    /// The ball came loose at `spot`. It is next snapped where it was recovered, plus any advance, or
    /// where it left the field. A ball that goes forward out of bounds comes back to the fumble. On
    /// fourth down and after the two-minute warning, a teammate of the fumbler can't advance it, so a
    /// recovery ahead of the fumble comes back too. Into an end zone it is a touchdown, touchback or safety.
    private mutating func settle(_ loose: ContactFumble, event: inout PlayEvent) {
        guard let restart = loose.restart(fumbledAt: spot, fourthDownOrLate: onlyFumblerAdvances(event)) else { return }
        switch restart {
        case .touchback:
            event.detail += " Touchback."
            changePossession(at: 20)
            return
        case let .defense(line):
            changePossession(at: 100 - line)
            return
        case .defenseTouchdown:
            event.detail += " Returned for a defensive touchdown."
            touchdown(for: 1 - side, event: &event)
            return
        case .offenseTouchdown:
            touchdown(for: side, event: &event)
            return
        case .safety:
            score(2, for: 1 - side, event: &event)
            event.detail += " Safety."
            changePossession()
            pendingKickoff = .safety
            return
        case let .offense(line):
            spot = line
        }
        if spot >= lineToGain {
            firstDown(&event)
        } else if down == 4 {
            event.detail += " Turnover on downs."
            changePossession(at: 100 - spot)
        } else {
            down += 1
        }
    }

    /// On fourth down and after the two-minute warning only the fumbler can advance his team's fumble (NFL Rule 8-7-5, 8-7-6).
    private func onlyFumblerAdvances(_ event: PlayEvent) -> Bool {
        Self.onlyFumblerAdvances(down: event.down, quarter: quarter, playoff: playoff, seconds: event.seconds)
    }

    /// The fourth-down rule belongs to a scrimmage down; a return fumble passes no down and only the two-minute rule applies.
    static func onlyFumblerAdvances(down: Int?, quarter: Int, playoff: Bool, seconds: Int) -> Bool {
        down == 4 || afterTwoMinuteWarning(quarter: quarter, playoff: playoff, seconds: seconds)
    }

    /// A returner lost the ball at `end`, his own yard line: an interceptor, or a punt returner. The team that
    /// gave up the ball is still `side` until this settles it, so its recovery starts a new series for it.
    /// Only the two-minute rule limits a teammate's advance here; the fourth-down rule belongs to the down
    /// the other team was playing.
    private mutating func settleReturnFumble(_ loose: ContactFumble, at end: Int, event: inout PlayEvent) {
        let late = Self.onlyFumblerAdvances(down: nil, quarter: quarter, playoff: playoff, seconds: event.seconds)
        guard let restart = loose.restart(fumbledAt: end, fourthDownOrLate: late) else {
            // An older chart without travel: the ball stays at the tackle.
            if loose.lost { resetSeries(at: 100 - end) } else { changePossession(at: end) }
            return
        }
        // The returner's club had the ball in overtime even when it gave it back, as after a lost muff.
        if quarter >= 5 && loose.lost { overtimePossessions.insert(1 - side) }
        switch restart {
        case let .offense(line): changePossession(at: line)
        case let .defense(line): resetSeries(at: 100 - line)
        case .touchback:
            event.detail += " Touchback."
            resetSeries(at: 20)
        case .defenseTouchdown:
            event.detail += " Returned for a touchdown."
            touchdown(for: side, event: &event)
        case .offenseTouchdown:
            touchdown(for: 1 - side, event: &event)
        case .safety:
            // The interceptor's club conceded it, so it kicks to the passing team, which is already `side`.
            score(2, for: side, event: &event)
            event.detail += " Safety."
            pendingKickoff = .safety
        }
    }

    /// The interceptor runs from where he secured the ball until a member of the passing team stops him,
    /// he reaches the sideline or he scores. In his own end zone he can take the touchback, and catching
    /// momentum can carry him there from the four.
    private mutating func resolveInterceptionReturn(at own: Int, group: Formation, event: inout PlayEvent) -> Bool {
        guard let interceptor = group.defense.first(where: { $0.id == event.defenderID }) else { return false }
        var fielding = RandomSource(seed: random.state ^ 0xb56b00a1dc7e93ef)
        let geometry = fielding.next(), chase = fielding.next()
        let lead = side == 0 ? record.awayPoints - record.homePoints : record.homePoints - record.awayPoints
        let situation = InterceptionSituation(quarter: quarter, seconds: seconds, defensiveLead: lead,
                                              opponentsTimeouts: timeouts[side])
        let returned = InterceptionPursuit.run(interceptor, offense: group.offense, event: event, own: own,
                                               catchSeed: geometry, chaseSeed: chase, screenEscort: screenEscortID,
                                               situation: situation,
                                               teammates: .init(front: Array(group.defense.prefix(4)), coverage: contactFacts.interception))
        event.interceptionRun = returned.chart
        switch returned.chart.finish {
        case .touchback: changePossession(at: 20)
        case .momentum: changePossession(at: own)
        case .touchdown, .sideline, .tackled:
            event.returnerID = interceptor.id
            event.returnYards = returned.yards
            if returned.chart.finish == .touchdown {
                event.detail += " Returned for a defensive touchdown."
                touchdown(for: 1 - side, event: &event)
            } else {
                if returned.chart.finish == .sideline { event.ranOutOfBounds = true }
                let end = (returned.chart.returnFrom ?? own) + returned.yards
                if let loose = returned.fumble {
                    event.contactFumble = loose
                    func named(_ id: Int?) -> String? { (group.offense + group.defense).first { $0.id == id }?.name }
                    if let forcer = named(loose.forcedBy) { event.detail += " \(forcer) forced \(interceptor.name) to fumble." }
                    if let recoverer = named(loose.recoveredBy) { event.detail += " \(recoverer) recovered." }
                    else if loose.outOfBounds == true { event.detail += " The ball went out of bounds." }
                    settleReturnFumble(loose, at: end, event: &event)
                } else {
                    changePossession(at: end)
                }
            }
        }
        return true
    }

    private mutating func enforceLiveFoul(_ group: Formation, frontRunBlock: RushAssignment?,
                                          event: inout PlayEvent) -> Bool {
        let originalKind = event.kind
        guard [.run,.completion,.incompletion,.sack,.scramble,.fumble,.interception].contains(originalKind) else { return false }
        let contact = random.unit()
        let holding = max(0.007, 0.017 + (group.rush - group.protection) * 0.0004)
        if var flag = event.offensivePassFoul {
            let offender = group.offense.first { $0.id == flag.offenderID }
            let name = offender.map { " on \($0.name)" } ?? ""
            let lossOfDown = flag.kind == .grounding
            if originalKind == .interception || (!lossOfDown && down == 4 && spot + event.yards < lineToGain) {
                flag.declined = true
                event.offensivePassFoul = flag
                event.detail += " \(flag.kind.call)\(name), declined."
                return false
            }
            event.kind = .offensivePenalty
            event.yards = flag.enforcedYards(from: spot)
            event.detail = "\(flag.kind.call)\(name). " + (lossOfDown ? "Loss of down." : "The down is replayed.")
        } else if contact < holding && ![.interception,.fumble].contains(originalKind) && !carryFumbled && event.yards > -10 {
            let call = OffensiveHolding(on: event, frontRunBlock: frontRunBlock, group: group, draw: contact / holding)
            event.offensiveHolding = call
            let offender = call.block.flatMap { block in group.offense.first { $0.id == block.blockerID } }
            if down == 4 && spot + event.yards < lineToGain {
                event.declinedHoldingOn = offender?.id
                event.detail += offender.map { " Offensive holding on \($0.name), declined." } ?? " Offensive holding, declined."
                return false
            }
            event.kind = .offensivePenalty
            event.yards = -min(10, spot / 2)
            let flag = offender.map { "Holding on \($0.name) during the block." } ?? "Offensive holding."
            event.detail = flag + " The down is replayed."
        } else if contact > 0.967, [.incompletion, .interception].contains(originalKind),
                  let pass = event.pass, pass.target != nil, pass.targetOpen == true,
                  pass.lineDeflection == nil, let depth = pass.targetAirYards, depth > 1 {
            // Keep the draw that formerly supplied the yardage so unchanged spots preserve the game stream.
            _ = random.next()
            event.kind = .defensivePenalty
            event.yards = min(99 - spot, depth)
            let defender = event.targetDefender
            let name = group.defense.first { $0.id == defender }?.name ?? group.corner.name
            event.detail = "Pass interference on \(name). Ball at the foul and an automatic first down."
        } else if var foul = DefensiveFoul.resolve(on: event, offense: group.offense, defense: group.defense, seed: random.state) {
            let enforced = min(foul.yards, max(0, (100 - spot) / 2))
            let end = spot + event.yards
            let offenseKeptBall = ![.interception, .fumble].contains(originalKind)
            // The offense keeps a touchdown, or a gain that already reached the line to gain by more than the foul gives.
            let keepPlay = offenseKeptBall && (end >= 100 || (end >= lineToGain && event.yards >= enforced))
            let name = group.defense.first { $0.id == foul.playerID }?.name ?? "the defense"
            if keepPlay {
                foul.declined = true
                event.defensiveFoul = foul
                event.detail += " \(foul.kind.rawValue) on \(name), declined."
                return false
            }
            event.kind = .defensivePenalty
            event.yards = enforced
            event.defensiveFoul = foul
            event.detail = "\(foul.kind.rawValue) on \(name). \(foul.yards) yards and an automatic first down."
        } else { return false }
        event.pass = nil
        event.pressureResponse = nil
        event.extraBlocker = nil
        event.runRead = nil
        event.runBlocks = nil
        event.runUnblocked = nil
        event.runCheck = nil
        event.handoffConcept = nil
        event.readOption = nil
        event.shortYardage = nil
        event.personnel?.underCenter = nil
        event.sneak = nil
        event.chartedHandoff = nil
        event.receiverMotion = nil
        event.passerID = nil; event.carrierID = nil; event.targetID = nil; event.defenderID = nil
        event.blockerID = nil; event.rusherID = nil; event.firstReadID = nil; event.coverID = nil
        if event.offensivePassFoul?.kind == .grounding {
            handleBall(&event, group: group)
        } else {
            spot += event.yards
            if event.kind == .defensivePenalty { firstDown(&event) }
        }
        return true
    }

    private func score(_ points: Int, for team: Int, event: inout PlayEvent) {
        event.points = points
        event.scoringTeam = rosters[team].club.id
    }

    private mutating func firstDown(_ event: inout PlayEvent) {
        event.firstDown = true
        down = 1
        lineToGain = min(100, spot + 10)
    }

    private mutating func resolvePunt(_ event: inout PlayEvent) {
        let punter = rosters[side].specialist(.p), receiver = 1 - side
        let runner = rosters[receiver].returner(for: .punt, wear: wear, nearGoal: spot >= 45)
        let coverage = rosters[side].specialTeams(.puntCoverage, specialist: punter, wear: wear)
        let returning = rosters[receiver].specialTeams(.puntReturn, specialist: runner, wear: wear)
        // The receiving staff's film shows the gunners as the punting coordinator has taught them, so its
        // read carries the same technique lift the coverage unit plays with.
        let coached = rosters[side].club.plan.specialTeamsTechnique
        let receivingRead = rosters[receiver].club.plan.opponentRead
        // The receiving staff commits its gunner help, and so its rushers, before the snap.
        let help = PuntRelease.assignments(coverage: coverage, returning: returning, spot: spot,
                                           aggression: rosters[receiver].club.plan.aggression,
                                           read: { gunner in
                                               guard var seen = receivingRead?[gunner.id] else { return gunner.skills }
                                               seen.technique = min(100, max(0, seen.technique + coached))
                                               return seen
                                           }, filmWeight: rosters[receiver].club.plan.returnFilmWeight, seed: random.state)
        let blockStream = random.state
        let directional = rosters[side].club.plan.directionalPunts == true
        let flight = rosters[side].club.plan.puntFlight(for: punter, toGoal: 100 - spot)
        let aimsToPin = random.unit() < flight.placementChance
        let distance = random.integer(aimsToPin ? flight.placement : flight.drive)
        let landing = min(100, spot + distance)
        event.kind = .punt
        event.puntChart = PuntChart(receivingClub: rosters[receiver].club.id,
                                    kickingScore: side == 0 ? record.homePoints : record.awayPoints,
                                    receivingScore: receiver == 0 ? record.homePoints : record.awayPoints)
        if aimsToPin { event.puntChart?.targetFromGoal = flight.targetFromGoal }
        event.carrierID = punter.id
        event.yards = landing - spot
        event.offensiveUnit = coverage.map(\.id)
        event.defensiveUnit = returning.map(\.id)
        if let block = BlockedPunt.resolve(punter: punter, coverage: coverage, returning: returning, help: help, spot: spot,
                                           kickingClub: rosters[side].club.id, receivingClub: rosters[receiver].club.id,
                                           seed: blockStream) {
            settleBlockedPunt(block, punter: punter, event: &event)
            return
        }
        let gunnerSpeed = coverage[SpecialTeamsUnit.puntGunnerSlots].reduce(0.0) { $0 + $1.skills.speed } / 2
        let lead = side == 0 ? record.homePoints - record.awayPoints : record.awayPoints - record.homePoints
        // The punting staff judges the returner through its film read.
        let placed = PuntPlacement.flight(punter: punter, returner: runner, returnerSpeed: rosters[side].read(runner).speed,
                                          gunnerSpeed: gunnerSpeed,
                                          recentReturns: (rosters[side].club.plan.opponentPuntReturns?[runner.id] ?? 0) * rosters[side].club.plan.returnFilmWeight,
                                          distance: distance, spot: spot, directional: directional,
                                          protectingLead: quarter == 4 && seconds <= 180 && (1...8).contains(lead), seed: random.state)
        event.puntChart?.placement = placed.chart
        if let exit = placed.exit {
            event.yards = exit
            event.detail = "\(punter.name)’s \(exit)-yard punt went out of bounds."
            changePossession(at: 100 - spot - exit)
            return
        }
        if landing == 100 {
            event.detail = "\(punter.name) punted for a touchback."
            changePossession(at: 20)
            return
        }
        func pursuit(_ p: Athlete) -> Double { p.skills.speed * 0.6 + p.skills.technique * 0.25 + p.skills.awareness * 0.15 }
        let kickSide = random.integer(0...1) == 0 ? -1.0 : 1.0
        let hang = PuntRelease.hangTime(distance: distance, punter: punter, aim: placed.chart.aim, seed: random.next())
        let landingX = kickSide * (80.0 / 3.0 - placed.room)
        let release = PuntRelease.resolve(coverage: coverage, returning: returning, help: help, distance: distance,
                                         landingX: landingX, hang: hang, seed: random.state)
        event.puntChart?.release = release
        let leftArrived = release.first.gunnerID == release.left.gunnerID
        let gunner = coverage[leftArrived ? 2 : 3]
        let teammate = returning[leftArrived ? 1 : 2]
        let blocking = teammate.skills.technique
        // The returner decides whether to field it on the gunner's closing space (#22). Once he runs, the
        // sideline takes away the outside lane of a catch near the boundary (#264).
        let space = release.returnSpace
        let runSpace = release.returnSpace(toBoundary: 80.0 / 3.0 - abs(landingX))
        let start = 100 - landing
        if let loose = PuntChart.unfielded(at: start, space: space, pursuit: pursuit(gunner), blocking: blocking,
                                           risk: runner.style.risk, directional: directional, seed: random.state) {
            event.yards = 100 - loose.spot - spot
            event.puntChart?.bounce = PuntChart.Bounce(landingSpot: start, downedBy: loose.covered ? gunner.id : nil)
            let field = loose.spot == 50 ? "midfield" : (loose.spot < 50 ? "the receiving team’s \(loose.spot)" : "the kicking team’s \(100 - loose.spot)")
            if loose.spot == 0 {
                event.detail = "\(punter.name)’s punt rolled into the end zone for a touchback."
            } else if loose.covered {
                event.detail = "\(gunner.name) downed \(punter.name)’s punt at \(field)."
            } else {
                event.detail = "\(punter.name)’s punt rolled dead at \(field)."
            }
            let dead = loose.spot == 0 ? 20 : loose.spot
            changePossession(at: jamHold(release, deadSpot: dead, players: returning, event: &event) ?? dead)
            return
        }
        let callsFair = release.shouldSignal(at: start, risk: runner.style.risk,
                                             misread: PuntRelease.misread(awareness: runner.skills.awareness, seed: random.state))
        if let muff = PuntMuff.field(at: start, receiver: runner, teammate: teammate, gunner: gunner,
                                     space: space, fairSignal: callsFair, seed: random.state) {
            event.puntChart?.muff = muff
            event.returnerID = runner.id
            event.returnYards = muff.advance
            if muff.advance > 0 { chargeReturnWork(to: runner, yards: muff.advance) }
            event.yards = 100 - muff.looseSpot - spot
            let who = muff.recovererID.flatMap { id in (returning + coverage).first { $0.id == id }?.name }
            event.detail = "\(runner.name) muffed \(punter.name)’s punt. " +
                (who.map { "\($0) recovered." } ?? "The loose ball went out of bounds.")
            if muff.lost {
                if quarter >= 5 { overtimePossessions.formUnion([side, receiver]) }
                if muff.looseSpot == 0 { touchdown(for: side, event: &event) }
                else { resetSeries(at: 100 - muff.looseSpot) }
            } else if muff.looseSpot + muff.advance == 100 {
                touchdown(for: receiver, event: &event)
            } else {
                changePossession(at: muff.looseSpot == 0 ? 20 : muff.looseSpot + muff.advance)
            }
            return
        }
        if callsFair {
            event.puntFairCatch = PuntFairCatch(receiverID: runner.id, gunnerID: gunner.id)
            let field = start == 50 ? "midfield" : (start < 50 ? "his own \(start)" : "the opponent’s \(100 - start)")
            event.detail = "\(runner.name) called for a fair catch at \(field) with \(gunner.name) closing."
            changePossession(at: jamHold(release, deadSpot: start, players: returning, event: &event) ?? start)
            return
        }
        let escape = chance(0.025 + (runner.skills.speed - gunner.skills.speed) * 0.003 + runSpace * 0.002)
        // Beating the first gunner sends the runner on an angle; the same single draw as before.
        let outwardSlope = random.unit() < escape ? random.unit() * 0.65 : nil
        var gain = max(1 - start, min(landing, Int((PuntRelease.openingRun(space: runSpace) + (runner.skills.speed - pursuit(gunner)) * 0.20).rounded())))
        var tackler: Athlete? = gunner
        // Who the return placed near the tackle, for a ball knocked loose there.
        let otherGunner = coverage[leftArrived ? 3 : 2]
        var nearby = PuntReturnStrip.Nearby(trailingGunner: (otherGunner, abs(release.left.margin - release.right.margin)))
        var foulBlocker = Optional(teammate)
        var foulPursuer = gunner
        var width = landingX, slope = 0.0
        if let outwardSlope, gain < landing {
            let firstGain = gain
            let next = PuntPursuit.nextCover(runner: runner, beaten: gunner, coverage: coverage, returning: returning,
                                             space: runSpace, landingX: landingX, firstGain: gain, outwardSlope: outwardSlope,
                                             release: release, seed: random.state)
            let finish = PuntPursuit.finish(runner: runner, gunner: gunner, cover: next.pursuer, blocker: next.blocker,
                                            punter: punter, firstGain: gain, roomToSideline: next.roomToSideline,
                                            outwardSlope: outwardSlope, goal: landing, space: runSpace, seed: random.state)
            gain = finish.yards
            event.puntChart?.pursuit = finish.chart
            tackler = coverage.first { $0.id == finish.chart.tacklerID }
            if finish.coverContact <= gain {
                foulBlocker = next.blocker
                foulPursuer = next.pursuer
            }
            let missedGunner: [(Athlete, Double)] = tackler?.id == gunner.id ? [] : [(gunner, Double(gain - firstGain))]
            nearby = PuntReturnStrip.Nearby(missed: missedGunner)
            if tackler?.id == next.pursuer.id {
                if finish.chart.recoveredToTackle != true { nearby.shed = next.blocker }
            } else if gain > finish.coverContact { nearby.missed.append((next.pursuer, Double(gain - finish.coverContact))) }
            slope = next.heading * (gain < finish.coverContact ? outwardSlope : finish.slope)
            let across = next.heading * (outwardSlope * Double(min(gain, finish.coverContact) - firstGain)
                + finish.slope * Double(max(0, gain - finish.coverContact)))
            width = min(26.17, max(-26.17, next.escapeWidth + across))
        } else if gain < landing {
            // The gunner still has to make the tackle where he meets the runner (#591).
            let firstGain = gain
            let contact = PuntFirstTackle.resolve(runner: runner, gunner: gunner, space: runSpace, openingGain: gain,
                                                  seed: random.state)
            gain = max(1 - start, min(landing, contact.yards))
            if contact.slipped {
                let next = PuntPursuit.nextCover(runner: runner, beaten: gunner, coverage: coverage, returning: returning,
                                                 space: runSpace, landingX: landingX, firstGain: firstGain, outwardSlope: 0,
                                                 release: release, seed: random.state)
                tackler = next.pursuer
                event.puntChart?.pursuit = PuntPursuit(beatenGunnerID: gunner.id, tacklerID: gain < landing ? next.pursuer.id : nil)
                foulBlocker = next.blocker
                foulPursuer = next.pursuer
                nearby = PuntReturnStrip.Nearby(missed: [(gunner, Double(gain - firstGain))])
                nearby.shed = next.blocker
            }
        }
        event.returnerID = runner.id
        event.returnYards = gain
        chargeReturnWork(to: runner, yards: gain)
        event.detail = "\(punter.name) punted \(distance) yards. \(runner.name) returned it \(gain) yards."
        let end = start + gain
        let loose = end < 100 ? tackler.flatMap {
            PuntReturnStrip.resolve(runner: runner, tackler: $0, spot: end, width: width, slope: slope,
                                    nearby: nearby, seed: random.state)
        } : nil
        // A hold at the line happened before the catch, so it comes ahead of anything on the return itself.
        let flag = loose == nil ? KickReturnFoul.onJam(release, deadSpot: start, seed: random.state)
            ?? KickReturnFoul.onReturn(from: start, yards: gain, blocker: foulBlocker,
                                       pursuer: foulPursuer, tackler: tackler, seed: random.state) : nil
        if let flag {
            applyKickReturnFoul(flag, caughtAt: start, returned: gain, players: returning + coverage, event: &event)
            if flag.kind.receivingTeamFouled {
                event.puntChart?.pursuit = nil
                changePossession(at: flag.enforcedSpot)
                return
            }
        }
        if end == 100 {
            touchdown(for: receiver, event: &event)
            return
        }
        if let tackler {
            // A short stop keeps its own coverage stat. Longer returns still credit the actual tackler.
            if gain < 10 { event.puntStopID = tackler.id } else { event.puntChart?.returnTacklerID = tackler.id }
            event.detail += " \(tackler.name) made the stop."
            if let loose {
                event.contactFumble = loose
                let names = (coverage + returning).reduce(into: [Int: String]()) { $0[$1.id] = $1.name }
                event.detail += " \(tackler.name) forced \(runner.name) to fumble."
                if let recoverer = loose.recoveredBy.flatMap({ names[$0] }) { event.detail += " \(recoverer) recovered." }
                else if loose.outOfBounds == true { event.detail += " The ball went out of bounds." }
                settleReturnFumble(loose, at: end, event: &event)
                return
            }
        } else {
            event.ranOutOfBounds = true
            event.detail += " \(runner.name) went out of bounds."
        }
        changePossession(at: flag?.enforcedSpot ?? end)
    }

    private mutating func settleBlockedFieldGoal(_ block: FieldGoalBlock, kicker: Athlete, distance: Int,
                                                 event: inout PlayEvent, draw: inout RandomSource) {
        event.fieldGoalBlock = block
        let names = (rosters[0].healthy + rosters[1].healthy).reduce(into: [Int: String]()) { $0[$1.id] = $1.name }
        let name = { (id: Int?) in id.flatMap { names[$0] } ?? "A teammate" }
        event.detail = "\(name(block.blockerID)) blocked \(kicker.name)'s \(distance)-yard attempt."
        let kickingSide = side
        if block.crossedLine {
            event.detail += " The ball fell past the line, and the defense took over."
            changePossession(at: block.defensiveStart)
        } else if block.recoveringClubID == rosters[kickingSide].club.id {
            event.detail += " \(name(block.recovererID)) fell on it at the \(yardLine(block.looseSpot))."
            if down == 4 {
                event.detail += " Turnover on downs."
                changePossession(at: 100 - block.looseSpot)
            } else {
                event.detail += " The kicking team kept it."
                down += 1
                spot = block.looseSpot
            }
        } else if block.returnYards == 0 {
            event.detail += " \(name(block.recovererID)) fell on it at the \(yardLine(block.looseSpot))."
            changePossession(at: block.defensiveStart)
        } else {
            event.detail += " \(name(block.recovererID)) recovered for the defense and returned it \(block.returnYards) yards."
            if block.touchdown {
                touchdown(for: 1 - kickingSide, event: &event, tryDraw: draw.unit())
            } else {
                changePossession(at: block.defensiveStart)
            }
        }
    }

    private mutating func settleBlockedPunt(_ block: PuntBlock, punter: Athlete, event: inout PlayEvent) {
        event.puntBlock = block
        event.yards = block.crossedLine ? block.looseSpot - spot : 0
        let names = (rosters[0].healthy + rosters[1].healthy).reduce(into: [Int: String]()) { $0[$1.id] = $1.name }
        let name = { (id: Int?) in id.flatMap { names[$0] } ?? "A teammate" }
        event.detail = "\(name(block.blockerID)) blocked \(punter.name)'s punt."
        let kickingSide = side
        if block.crossedLine {
            event.detail += " The ball fell past the line, and the return team took over."
            changePossession(at: block.receivingStart)
        } else if block.touchdown {
            event.detail += block.returnYards > 0
                ? " \(name(block.recovererID)) scooped it and returned it \(block.returnYards) yards for a touchdown."
                : " \(name(block.recovererID)) fell on it in the end zone for a touchdown."
            touchdown(for: 1 - kickingSide, event: &event)
        } else if block.safety {
            event.detail += block.recovererID == nil ? " The ball went out of the end zone." : " \(name(block.recovererID)) fell on it in the end zone."
            score(2, for: 1 - kickingSide, event: &event)
            event.detail += " Safety."
            changePossession()
            pendingKickoff = .safety
        } else if block.recovererID == nil {
            event.detail += " The ball went out of bounds at the \(yardLine(block.looseSpot)). Turnover on downs."
            changePossession(at: block.receivingStart)
        } else if block.recoveringClubID == rosters[kickingSide].club.id {
            event.detail += " \(name(block.recovererID)) fell on it at the \(yardLine(block.looseSpot)). Turnover on downs."
            changePossession(at: block.receivingStart)
        } else if block.returnYards == 0 {
            event.detail += " \(name(block.recovererID)) fell on it at the \(yardLine(block.looseSpot))."
            changePossession(at: block.receivingStart)
        } else {
            event.detail += " \(name(block.recovererID)) recovered and returned it \(block.returnYards) yards."
            changePossession(at: block.receivingStart)
        }
    }

    /// A spot on the offense's scale, named by the club whose half it is in.
    private func yardLine(_ spot: Int) -> String {
        spot == 50 ? "50" : spot < 50 ? "\(rosters[side].club.name) \(spot)" : "\(rosters[1 - side].club.name) \(100 - spot)"
    }

    private mutating func touchdown(for scoringSide: Int, event: inout PlayEvent, tryDraw: Double? = nil) {
        pendingTry = tryDraw ?? random.unit()
        score(6, for: scoringSide, event: &event)
        if quarter >= 5 {
            overtimePossessions.insert(side)
            overtimeDefensiveScore = scoringSide != side
        }
        side = 1 - scoringSide
        pendingKickoff = .kickoff
        resetSeries(at: 25)
    }

    private mutating func finishTouchdown(_ event: inout PlayEvent, at clock: Int) {
        guard let attempt = pendingTry, let scorer = event.scoringTeam else { return }
        pendingTry = nil
        let margin = scorer == record.homeID ? record.homePoints - record.awayPoints : record.awayPoints - record.homePoints
        let afterSix = margin + 6
        let lastPlay = clock == 0 && (quarter == 4 || (quarter >= 5 && !playoff))
        let overtimeDecision = quarter >= 5 && (overtimeDefensiveScore || overtimePossessions.count == 2)
        if (lastPlay || overtimeDecision) && (afterSix > 0 || afterSix < -2) {
            event.detail += " Touchdown. The game ended without a try."
        } else {
            let scoringSide = scorer == record.homeID ? 0 : 1
            let roster = rosters[scoringSide]
            let defense = rosters[1 - scoringSide]
            // Chart the additional snap without shifting the regular play sequence when the try result is unchanged.
            var kickDraw = RandomSource(seed: attempt.bitPattern ^ UInt64(event.id) ^ 0xe6c41d8ab275)
            var tryDraw = kickDraw
            let matchup = Conversion.GoalLineMatchup(scoring: roster, defending: defense, quarter: quarter,
                                                       seconds: clock, margin: afterSix, wear: wear, draw: &tryDraw)
            let kicker = roster.placekicker
            let two = TryStrategy.goesForTwo(afterSix: afterSix, quarter: quarter, seconds: clock,
                timeouts: timeouts[scoringSide], opponentTimeouts: timeouts[1 - scoringSide],
                aggression: roster.club.plan.aggression, kickChance: Conversion.kickChance(kicker, roof: roof),
                twoChance: matchup.successChance, lastChance: lastPlay || overtimeDecision,
                managementEdge: roster.club.plan.judgmentEdge)
            if two || quarter >= 4 || kicker.position != .k {
                event.tryCall = TryCall(afterSix: afterSix, goForTwo: two, emergencyKickerID: kicker.position == .k ? nil : kicker.id)
            }
            if two {
                Conversion.twoPoints(&event, matchup: matchup, defending: defense, result: attempt, draw: &tryDraw)
            } else {
                Conversion.kick(&event, scoring: roster, defending: defense, result: attempt, wear: wear, roof: roof, draw: &kickDraw)
            }
        }
    }

    private mutating func kickOff(afterSafety: Bool) -> PlayEvent {
        clockRunning = false
        pendingKickoff = nil
        let kickingSide = 1 - side
        let kicker = afterSafety ? SafetyKick.specialist(on: rosters[kickingSide]) : rosters[kickingSide].specialist(.k)
        let deep = rosters[side].kickoffReceivers(wear: wear, kicker: kicker,
                                                 kickingRead: rosters[kickingSide].club.plan.opponentRead, seed: random.state)
        let specialist = deep.fielding
        let lead = side == 0 ? record.homePoints - record.awayPoints : record.awayPoints - record.homePoints
        var event = PlayEvent(id: record.events.count, quarter: quarter, seconds: seconds,
                              offenseID: rosters[side].club.id, down: 1, toGo: 10, spot: afterSafety ? 35 : 25,
                              kind: .kickoff, yards: 0)
        let returning = rosters[side].specialTeams(.kickoffReturn, specialist: specialist, partner: deep.partner, wear: wear)
        let coverage = rosters[1 - side].specialTeams(.kickoffCoverage, specialist: kicker, wear: wear)
        event.offensiveUnit = returning.map(\.id)
        event.defensiveUnit = coverage.map(\.id)
        if afterSafety { event.safetyKick = SafetyKick(kickingClub: rosters[kickingSide].club.id, kickerID: kicker.id) }
        let declared = OnsideKick.shouldDeclare(quarter: quarter, seconds: seconds, deficit: lead,
                                               timeouts: timeouts[kickingSide], aggression: rosters[kickingSide].club.plan.aggression)
        var safetyLanding: Int?
        if afterSafety && !declared {
            let distance = SafetyKick.flight(with: kicker, random: &random)
            event.safetyKick?.distance = distance
            safetyLanding = 80 - distance
        }
        if declared {
            resolveOnside(kicker: kicker, coverage: coverage, deficit: lead, from: afterSafety ? 20 : 35, event: &event)
        } else if !afterSafety {
            let kick = OrdinaryKickoff(kicker: kicker, returner: specialist, blockers: returning, coverage: coverage,
                staff: rosters[kickingSide].club.plan, quarter: quarter, seconds: seconds, kickingLead: -lead,
                read: { [rosters, side] player in
                    // The kicking staff's film shows the return unit as its coordinator has taught it, so the read
                    // carries the same technique lift the unit plays with, as on a punt.
                    guard var seen = rosters[kickingSide].club.plan.opponentRead?[player.id] else { return player.skills }
                    let raw = rosters[side].healthy.first { $0.id == player.id }?.skills.technique ?? player.skills.technique
                    seen.technique = min(100, max(0, seen.technique + player.skills.technique - raw))
                    return seen
                })
            let result = kick.play(random: &random)
            event.kickoffPlacement = result.chart
            if let fielding = result.chart.fieldedAt, let yards = result.yards {
                finishKickReturn(specialist, from: fielding, yards: yards, safety: false,
                                 returning: returning, coverage: coverage, event: &event)
            } else if let award = result.chart.awardedSpot {
                event.spot = award
                switch result.chart.finish {
                case .shortOfZone: event.detail = "\(kicker.name)'s kickoff fell short of the landing zone. Ball at the \(award)."
                case .sideline: event.detail = "\(kicker.name)'s kickoff went out of bounds. Ball at the \(award)."
                default: event.detail = "\(kicker.name) kicked a touchback to the \(award)."
                }
                resetSeries(at: award)
            }
        } else if let start = safetyLanding {
            if start > 20 {
                event.safetyKick?.shortOfZone = true
                event.spot = start
                event.detail = "\(kicker.name)'s safety kick landed short of the receiving zone."
                resetSeries(at: max(50, start))
            } else if start <= 0 {
                event.detail = "\(kicker.name)'s safety kick landed in the end zone for a touchback."
                resetSeries(at: event.spot)
            } else {
                let blocking = random.unit()
                let big = blocking > 0.985 && specialist.skills.speed > 70
                let blocks = returning.reduce(0.0) { $0 + $1.skills.technique } / 11
                let pursuit = coverage.reduce(0.0) { $0 + $1.skills.speed } / 11
                let gain = min(100 - start, max(0, random.integer(10...25) + Int((specialist.skills.speed - 55) / 6 + (blocks - pursuit) / 4) + (big ? random.integer(35...85) : 0)))
                finishKickReturn(specialist, from: start, yards: gain, safety: true,
                                 returning: returning, coverage: coverage, event: &event)
            }
        }
        event.twoMinuteWarningClock = Self.twoMinuteWarning(quarter: quarter, playoff: playoff, before: event.seconds,
                                                            atWhistle: seconds, nextSnap: seconds)
        finishTouchdown(&event, at: seconds)
        if event.points > 0 { event.scoringSeconds = seconds }
        checkKickInjury(specialist: kicker, kickingSide: kickingSide, event: &event)
        record.append(event)
        if quarter >= 5 && overtimePossessions.count == 2 && record.homePoints != record.awayPoints { record.final = true }
        if seconds == 0 && !record.final { endPeriod() }
        return event
    }

    private mutating func finishKickReturn(_ returner: Athlete, from start: Int, yards: Int, safety: Bool,
                                            returning: [Athlete], coverage: [Athlete], event: inout PlayEvent) {
        event.spot = start
        event.returnerID = returner.id
        event.returnYards = yards
        chargeReturnWork(to: returner, yards: yards)
        event.yards = yards
        let name = safety ? "safety kick" : "kickoff"
        event.detail = "\(returner.name) returned the \(name) \(yards) yards."
        if let flag = KickReturnFoul.onFreeKickReturn(from: start, yards: yards, returning: returning,
                                                        coverage: coverage, seed: random.state) {
            applyKickReturnFoul(flag, caughtAt: start, returned: yards, players: returning + coverage, event: &event)
            event.yards = event.returnYards ?? yards
            resetSeries(at: flag.enforcedSpot)
        } else if start + yards == 100 {
            touchdown(for: side, event: &event)
        } else {
            resetSeries(at: start + yards)
        }
        seconds = max(0, seconds - random.integer(5...12))
    }

    /// A hold at the line on a punt nobody returned: the receiving team starts ten yards back from where the kick
    /// ended, or half the distance to its goal. Returns the new spot, or nil without a flag.
    private func jamHold(_ release: PuntRelease, deadSpot: Int, players: [Athlete], event: inout PlayEvent) -> Int? {
        guard let flag = KickReturnFoul.onJam(release, deadSpot: deadSpot, seed: random.state) else { return nil }
        event.kickReturnFoul = flag
        let offender = players.first { $0.id == flag.offenderID }.map { " on \($0.name)" } ?? ""
        event.detail += " \(flag.kind.call)\(offender). The receiving team starts at its own \(flag.enforcedSpot)."
        return flag.enforcedSpot
    }

    private func applyKickReturnFoul(_ flag: KickReturnFoul, caughtAt start: Int, returned yards: Int,
                                    players: [Athlete], event: inout PlayEvent) {
        event.kickReturnFoul = flag
        event.returnYards = flag.creditedYards(from: start, yards: yards)
        let offender = players.first { $0.id == flag.offenderID }.map { " on \($0.name)" } ?? ""
        let mark = flag.enforcedSpot
        let field = mark == 50 ? "midfield" : mark < 50 ? "the receiving team’s \(mark)" : "the kicking team’s \(100 - mark)"
        event.detail += " \(flag.kind.call)\(offender). The receiving team starts at \(field)."
    }

    private mutating func chargeReturnWork(to runner: Athlete, yards: Int) {
        // Gaining ground gives a lower bound for the distance actually carried. A short return still requires acceleration.
        let run = 0.24 + min(0.72, 0.008 * Double(max(0, yards)))
        wear[runner.id, default: 0] += run * (1.25 - runner.skills.stamina / 240)
    }

    private mutating func recordInjury(to player: Athlete, side: Int, kicking: Bool, draw: Double, event: inout PlayEvent) {
        event.injuredID = player.id
        event.recoveryWeeks = InGameInjury.weeks(draw: draw, treatment: rosters[side].club.plan.recovery ?? 0.65,
                                                kicking: kicking, age: player.age)
        event.detail += " \(player.name) left the game injured."
    }

    private mutating func recordInjury(to player: Athlete, side: Int, check: inout RandomSource, event: inout PlayEvent) {
        event.injuredID = player.id
        event.recoveryWeeks = InGameInjury.weeks(kind: check.unit(), length: check.unit(), rounding: check.unit(),
                                                treatment: rosters[side].club.plan.recovery ?? 0.65, age: player.age)
        event.detail += " \(player.name) left the game injured."
    }

    private mutating func checkKickInjury(specialist: Athlete, kickingSide: Int, event: inout PlayEvent) {
        var check = RandomSource(seed: random.state ^ UInt64(event.id) ^ 0xd5c31486b9f7620a)
        let roll = check.unit()
        let specialistRisk = event.kind == .punt ? 0.004 : 0.0025
        if roll < specialistRisk {
            if rosters[kickingSide].withdraw(specialist) {
                recordInjury(to: specialist, side: kickingSide, kicking: true, draw: check.unit(), event: &event)
            }
            return
        }
        // The rest of both kick units carry exposure too: coverage, blocking and the returner (#332).
        let kickingUnit = event.kind == .kickoff ? event.defensiveUnit : event.offensiveUnit
        let receivingUnit = event.kind == .kickoff ? event.offensiveUnit : event.defensiveUnit
        let kicking = kickingUnit.compactMap { id in rosters[kickingSide].healthy.first { $0.id == id } }
        let receiving = receivingUnit.compactMap { id in rosters[1 - kickingSide].healthy.first { $0.id == id } }
        let exposures = InGameInjury.kickExposures(kicking: kicking, receiving: receiving, play: event,
                                                   specialist: specialist.id, wear: wear)
        guard let hurt = InGameInjury.select(exposures, draw: roll - specialistRisk) else { return }
        let team = hurt.offense ? 1 - kickingSide : kickingSide
        if rosters[team].withdraw(hurt.player) {
            recordInjury(to: hurt.player, side: team, check: &check, event: &event)
        }
    }

    private mutating func resolveOnside(kicker: Athlete, coverage: [Athlete], deficit: Int, from origin: Int, event: inout PlayEvent) {
        let kickingSide = 1 - side, team = rosters[kickingSide].club
        let timeLeft = timeouts[kickingSide]
        let hands = rosters[side].handsTeam
        event.offensiveUnit = hands.map(\.id)
        let receiver = hands[random.integer(0...4)]
        let chasers = coverage.filter { $0.id != kicker.id }.sorted {
            let a = $0.skills.speed + $0.skills.awareness, b = $1.skills.speed + $1.skills.awareness
            return a == b ? $0.id < $1.id : a > b
        }
        let chaser = chasers[random.integer(0...3)]
        let short = random.unit() < chance(0.12 - (kicker.skills.technique - 65) * 0.002)
        let distance = short ? random.integer(7...9) : random.integer(10...15)
        let won = !short && random.unit() < OnsideKick.recoveryChance(kicker: kicker, chaser: chaser, receiver: receiver)
        let recoverer = won ? chaser : receiver
        if won { side = kickingSide }
        let landing = origin + distance
        resetSeries(at: won ? landing : 100 - landing)
        event.spot = 100 - landing // PlayEvent uses the receiving side's field coordinates on kickoffs.
        event.onside = OnsideKick(kickingClub: team.id, kickerID: kicker.id, recovererID: recoverer.id,
            recoveringClub: rosters[side].club.id, distance: distance, deficit: deficit, timeouts: timeLeft)
        let bounce = short ? "fielded it before it traveled ten yards" : "secured the bounce after \(distance) yards"
        let field = spot == 50 ? "midfield" : (spot < 50 ? "its own \(spot)" : "the opponent's \(100 - spot)-yard line")
        event.detail = "Trailing by \(deficit) with \(timeLeft) \(timeLeft == 1 ? "timeout" : "timeouts"), \(team.name) declared an onside kick. \(kicker.name) kicked and \(recoverer.name) \(bounce). \(rosters[side].club.name) took over at \(field)."
        seconds = max(0, seconds - random.integer(1...3))
    }

    /// At the start of a drive in a decided fourth quarter, a staff can sit its lead back for the rest of the game,
    /// by the same margin-and-clock pattern that decides when it sends in its backup quarterback (#359). He returns
    /// if the game tightens to two scores or reaches overtime. The draw comes from its own stream.
    private mutating func restBackfield(_ attackers: AvailableRoster, margin: Int) {
        guard let backs = attackers.byPosition[.rb], backs.count >= 2, let lead = backs.first else { return }
        if restingBack[side] == lead.id {
            if quarter > 4 || abs(margin) <= 16 { restingBack[side] = nil }
            return
        }
        guard quarter == 4, abs(margin) >= 17 else { return }
        let chance = attackers.club.plan.reliefChance(margin: margin, seconds: seconds,
            chasingTimeouts: timeouts[margin > 0 ? 1 - side : side], starter: lead, reserve: backs[1])
        var sideline = RandomSource(seed: random.state ^ 0x2f8b1d6c94e37a05)
        if sideline.unit() < chance { restingBack[side] = lead.id }
    }

    private mutating func resetSeries(at yard: Int) {
        openingDriveSnap = true
        seriesBackID = nil
        seriesRest = nil
        spot = min(99, max(1, yard))
        down = 1
        lineToGain = min(100, spot + 10)
    }

    private mutating func changePossession(at yard: Int? = nil) {
        if quarter >= 5 { overtimePossessions.insert(side) }
        side = 1 - side
        if let yard { resetSeries(at: yard) }
    }

    private mutating func endPeriod() {
        clockRunning = false
        if quarter == 4 || quarter >= 5 {
            if record.homePoints != record.awayPoints || (quarter >= 5 && !playoff) {
                if quarter < 5 || !playoff || overtimePossessions.count == 2 {
                    record.final = true
                    return
                }
            }
        }
        quarter += 1
        seconds = quarter >= 5 ? (playoff ? 900 : 600) : 900
        if quarter == restAfterQuarter + 1 { sitPlannedRest() }
        if quarter == 3 || quarter == 5 {
            side = quarter == 3 ? 1 - openingReceiver : random.integer(0...1)
            pendingKickoff = .kickoff
            resetSeries(at: 25)
            timeouts = quarter == 3 ? [3, 3] : [2, 2]
            wear = [:]
        }
    }

    /// The starters a staff planned to play for part of the game come out, and the next men on the depth chart finish it.
    private mutating func sitPlannedRest() {
        for team in 0..<2 where !plannedRest[team].isEmpty {
            for player in rosters[team].healthy where plannedRest[team].contains(player.id) {
                _ = rosters[team].withdraw(player)
            }
            quarterbacks[team] = QuarterbackRotation(starterID: rosters[team].byPosition[.qb]?.first?.id)
            restingBack[team] = nil
        }
    }

    private mutating func updateWear(_ group: Formation, play: PlayEvent) {
        for key in Array(wear.keys) {
            let work = backfieldWork[key]
            wear[key] = max(work?.floor ?? 0, wear[key, default: 0] - (work?.recovery ?? 0.13))
        }
        let back = group.back
        let carried = [.run, .fumble].contains(play.kind) && play.carrierID == back.id
        let caught = play.kind == .completion && play.targetID == back.id
        if back.position == .rb && (carried || caught) {
            let line = record.players[back.id]
            let touches = (line?.rushes ?? 0) + (line?.catches ?? 0) + 1
            backfieldWork[back.id] = BackfieldWorkload(touches: touches, stamina: back.skills.stamina)
        }
        let ends = Set(zip(group.personnel.offenseSlots, group.offense).compactMap { slot, player in
            slot == .te ? player.id : nil
        })
        for player in group.offense + group.defense {
            let exertion: Double
            switch player.position {
            case .qb: exertion = (play.sneak != nil || play.readOption?.kept == true) && play.carrierID == player.id ? 0.38 : 0.09
            case .ot, .og, .c: exertion = 0.09
            case .rb: exertion = player.id == back.id && (carried || caught) ? 0.45 : 0.24
            case .wr where player.id == group.offense[7].id || player.id == group.offense[8].id
                || (!group.personnel.twoTightEnds && player.id == group.offense[10].id)
                || (group.personnel.offensivePackage == .ten && player.id == group.offense[9].id):
                exertion = play.receiverExertion(player.id)
            case .te where ends.contains(player.id):
                exertion = play.tightEndExertion(player.id)
            case .edge, .dt: exertion = 0.29
            default: exertion = 0.21
            }
            wear[player.id, default: 0] += exertion * (1.25 - player.skills.stamina / 240)
        }
    }
}

extension FootballGame {
    /// The previous unit is set with the clock running. A spike costs this down and one second.
    static func shouldSpike(quarter: Int, seconds: Int, margin: Int, down: Int, spot: Int, timeouts: Int,
                            settingUpKick: Bool, reliableKick: Bool) -> Bool {
        guard timeouts == 0, seconds >= 2, down < 4 else { return false }
        if quarter == 2 { return settingUpKick && seconds <= 10 }
        guard quarter == 4, margin <= 0 else { return false }
        if settingUpKick {
            return seconds <= 15 || (seconds <= 23 && margin > -3 && reliableKick)
        }
        // In a two-score game the offense can still try for a touchdown before asking for an onside recovery.
        // On third down, save time only if there is a credible final throw and little time to run two plays.
        guard (-16 ... -1).contains(margin), spot >= 50 else { return false }
        return down < 3 ? seconds <= 28 : seconds <= 15 && spot >= 55
    }

    /// The offense has to stop the clock with the play itself: the final two minutes of the first half,
    /// or of the fourth quarter or overtime when it is trailing. A run that ends out of bounds stops the clock here.
    /// A defense down one or two scores late in the fourth quarter stops the clock after the leader's in-bounds
    /// play, so it gets the ball back with time to score. NFL 2021-25: down one score, the trailing defense calls
    /// time after about half of these plays with 3 to 4 minutes left and few before; down two scores it starts near
    /// 5:30 and calls time after three in four by 3:00. A club down three scores rarely does.
    static func clockStopChance(quarter: Int, atWhistle: Int, margin: Int) -> Double {
        guard quarter == 4, (1...16).contains(margin), atWhistle <= 420 else { return 0 }
        let scoresNeeded = Double((margin + 7) / 8)
        return 0.78 / (1 + exp(0.03 * (Double(atWhistle) - 170 - 55 * scoresNeeded)))
    }

    private func defenseStopsClock(margin: Int, atWhistle: Int) -> Bool {
        let chance = Self.clockStopChance(quarter: quarter, atWhistle: atWhistle, margin: margin)
        guard chance > 0 else { return false }
        var sideline = RandomSource(seed: random.state ^ 0x93a4_0d7e_51c8_b26f)
        return sideline.unit() < chance
    }

    static func needsSideline(quarter: Int, seconds: Int, margin: Int) -> Bool {
        seconds <= 120 && (quarter == 2 || (quarter >= 4 && margin < 0))
    }
}

extension PlayEvent {
    /// The play's own record puts the ball carrier on the perimeter: an outside run track, an edge
    /// scramble, or a catch by an outside receiver or on a perimeter screen. Only there can an
    /// ordinary run end out of bounds. Inside tracks, interior scrambles and inside catches stay in play.
    var recordedOnPerimeter: Bool {
        if kind == .completion && completionBoundary != nil { return true }
        switch kind {
        case .run: return runRead?.fitTrack == .outside
        case .scramble: return pass?.scrambleLane == .edge
        case .completion:
            if pass?.screen == .perimeter { return true }
            guard let target = targetID, let slot = offensiveUnit.firstIndex(of: target) else { return false }
            return personnel?.boundaryReceiver(at: slot) ?? (slot == 7 || slot == 8)
        default: return false
        }
    }
}
