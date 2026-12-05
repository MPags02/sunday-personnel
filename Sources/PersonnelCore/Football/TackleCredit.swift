import Foundation

public struct TackleCredit: Codable, Equatable {
    public let playerID: Int
    public var assistID: Int? = nil
    /// On a run or a reception with help: true when both defenders did an equal share of the tackle
    /// (two assists and no primary tackler), false when the first tackler was joined by a helper.
    /// Nil on older film, which recorded every helped run or reception as a primary tackle with help.
    /// A sack keeps this in its finish (`SackFinish.sharedID`).
    public var shared: Bool? = nil

    /// Both defenders took an equal share of the tackle.
    var equal: Bool { assistID != nil && (shared == true) }
}

public struct TackleLine: Codable, Equatable {
    public var solo = 0, withAssist = 0, assists = 0
    public var puntReturnStops = 0
    /// Punt coverage tackles on returns of ten or more yards. Older lines did not record them.
    public var puntTacklesAtTenOrMore: Int?
    /// Kickoff coverage tackles, and assists on them (#403). Older lines did not record them.
    public var kickoffTackles: Int?, kickoffAssists: Int?

    mutating func add(_ sample: Self) {
        solo += sample.solo
        withAssist += sample.withAssist
        assists += sample.assists
        puntReturnStops += sample.puntReturnStops
        if let longer = sample.puntTacklesAtTenOrMore { puntTacklesAtTenOrMore = (puntTacklesAtTenOrMore ?? 0) + longer }
        if let stops = sample.kickoffTackles { kickoffTackles = (kickoffTackles ?? 0) + stops }
        if let help = sample.kickoffAssists { kickoffAssists = (kickoffAssists ?? 0) + help }
    }

    var defensiveBreakdown: String? {
        let total = solo + withAssist + assists
        guard total > 0 else { return nil }
        var parts = [String(total)]
        if solo > 0 { parts.append("\(solo) solo") }
        if withAssist > 0 { parts.append("\(withAssist) with help") }
        if assists > 0 { parts.append("\(assists) \(assists == 1 ? "assist" : "assists")") }
        return parts.joined(separator: " · ")
    }

    var statFacts: [(label: String, value: String)] {
        var rows: [(String, String)] = []
        if let defensiveBreakdown { rows.append(("Recorded tackles", defensiveBreakdown)) }
        if let longer = puntTacklesAtTenOrMore, longer > 0 {
            let value = puntReturnStops > 0 ? "\(longer + puntReturnStops) · \(puntReturnStops) under 10 yd" : "\(longer) · punt coverage"
            rows.append(("Recorded special teams tackles", value))
        } else if puntReturnStops > 0 {
            rows.append(("Recorded special teams tackles", "\(puntReturnStops) · punt returns under 10 yd"))
        }
        let kickoffStops = kickoffTackles ?? 0, kickoffHelp = kickoffAssists ?? 0
        if kickoffStops + kickoffHelp > 0 {
            let value = kickoffHelp > 0 ? "\(kickoffStops + kickoffHelp) · \(kickoffHelp) \(kickoffHelp == 1 ? "assist" : "assists")" : "\(kickoffStops)"
            rows.append(("Recorded kickoff coverage tackles", value))
        }
        return rows
    }

    var facts: [String] { statFacts.map { $0.label + " · " + $0.value } }
}

extension PlayerLine {
    enum TackleRole { case solo, primaryWithHelp, assist, puntCoverage, longerPuntCoverage, kickoffCoverage, kickoffAssist }

    mutating func recordTackle(_ role: TackleRole) {
        if recordedTackles == nil { recordedTackles = TackleLine() }
        switch role {
        case .solo: recordedTackles?.solo += 1
        case .primaryWithHelp: recordedTackles?.withAssist += 1
        case .assist: recordedTackles?.assists += 1
        case .puntCoverage: recordedTackles?.puntReturnStops += 1
        case .longerPuntCoverage:
            let previous = recordedTackles?.puntTacklesAtTenOrMore ?? 0
            recordedTackles?.puntTacklesAtTenOrMore = previous + 1
        case .kickoffCoverage:
            let previous = recordedTackles?.kickoffTackles ?? 0
            recordedTackles?.kickoffTackles = previous + 1
        case .kickoffAssist:
            let previous = recordedTackles?.kickoffAssists ?? 0
            recordedTackles?.kickoffAssists = previous + 1
        }
    }
}

extension PlayEvent {
    var tackleEligible: Bool {
        // A loose ball can be carried into an end zone after the tackle that knocked it out.
        guard points == 0 || contactFumble != nil, readOption?.slid != true, pass?.scrambleSlide != true else { return false }
        if ranOutOfBounds == true {
            if kind == .completion, let defender = completionBoundary?.forcedBy, defensiveUnit.contains(defender) {
                return tackle.map { $0.playerID == defender && $0.assistID == nil } ?? true
            }
            guard kind == .run, readOption == nil, shortYardage == nil, sneak == nil,
                  let stop = runRead?.openStop, stop.forcedOut, defensiveUnit.contains(stop.defenderID) else { return false }
            return tackle.map { $0.playerID == stop.defenderID && $0.assistID == nil } ?? true
        }
        switch kind {
        case .run, .scramble, .completion, .sack, .punt: return true
        case .kickoff: return returnerID != nil && kickoffTacklerID != nil
        case .interception:
            // The passing team's players chase down the interceptor.
            guard let id = interceptionRun?.pursuerID else { return false }
            return offensiveUnit.contains(id)
        default: return false
        }
    }

    var firstRunTacklerID: Int? {
        guard kind == .run, tackleEligible, let contact = firstRunContact, !contact.escaped else { return nil }
        return contact.defenderID
    }

    /// Called on live plays after enforcement, possession and the sideline decision.
    /// Loading an earlier game never manufactures a finisher from its assignments.
    mutating func finishTackleChart() {
        if ranOutOfBounds == true {
            // A potential stopping angle did not end the play when the runner left the field.
            pass?.scrambleTacklerID = nil
            let pushOut = kind == .completion ? completionBoundary?.forcedBy : nil
            if let pushOut { tackle = TackleCredit(playerID: pushOut) }
            if let pursuit = pass?.catchPursuit, let helper = pursuit.supportTacklerID, helper != pushOut {
                pass?.catchPursuit = pursuit.beatenDefenderID.map { CatchPursuit(beatenDefenderID: $0, supportTacklerID: nil) }
            }
        }
        guard tackleEligible else {
            tackle = nil
            return
        }
        switch kind {
        case .completion:
            break // The actual receiving-run resolver provided the player who completed the stop.
        case .run:
            let first = receiverMotion?.finisherID ?? runRead?.openStop?.defenderID ?? firstRunTacklerID
            if tackle?.playerID != first { tackle = first.map { TackleCredit(playerID: $0) } }
        case .scramble:
            if let id = pass?.scrambleTacklerID { tackle = TackleCredit(playerID: id) }
        case .sack:
            if let finish = pass?.sackFinish { tackle = TackleCredit(playerID: finish.firstID, assistID: finish.tackleAssistID ?? finish.sharedID) }
        case .punt:
            if let id = puntStopID ?? puntChart?.returnTacklerID, returnerID != nil { tackle = TackleCredit(playerID: id) }
        case .kickoff:
            if let id = kickoffTacklerID, returnerID != nil { tackle = TackleCredit(playerID: id, assistID: kickoffAssistID) }
        case .interception:
            tackle = interceptionRun?.pursuerID.map { TackleCredit(playerID: $0) }
        default:
            tackle = nil
        }
    }
}

extension PlayEvent {
    /// The chance that a second defender is in on a tackled run, by the yards the run gained.
    /// Short runs end in piles; long runs end with one pursuer catching the runner.
    static func runArrivalChance(yards: Int) -> Double {
        switch yards {
        case ...0: return 0.39
        case 1...3: return 0.47
        case 4...9: return 0.40
        case 10...19: return 0.28
        default: return 0.14
        }
    }

    /// How often each kind of defender is the one arriving at the whistle, by the yards the run gained.
    static func runArrivalWeight(_ position: Position, yards: Int) -> Double {
        let short = yards <= 3, medium = yards <= 9
        switch position {
        case .edge, .dt: return short ? 0.8 : medium ? 0.45 : 0.15
        case .lb: return short ? 1.7 : medium ? 1.6 : 1.0
        case .s: return short ? 0.5 : medium ? 0.8 : 1.1
        case .cb: return short ? 0.25 : medium ? 0.45 : 0.9
        default: return 0
        }
    }

    /// Credit a defender who reached a tackled run at the whistle with a share of the tackle.
    /// This is box-score crediting only: it runs after the play has been resolved, draws from its own stream and
    /// never touches yards, the clock or possession. Out-of-bounds runs, scores and loose balls keep their chart.
    mutating func creditRunArrival(positions: [Int: Position], seed: UInt64) {
        guard kind == .run, tackleEligible, points == 0, contactFumble == nil, ranOutOfBounds != true,
              offensiveHolding == nil, let credit = tackle, credit.assistID == nil, credit.shared != true,
              defensiveUnit.contains(credit.playerID) else { return }
        var draw = RandomSource(seed: seed)
        guard draw.unit() < Self.runArrivalChance(yards: yards) else { return }
        // A defender charted as sealed out of the run did not reach the pile.
        let sealedID = runCheck?.sealed == true ? runCheck?.defenderID : nil
        let candidates: [(id: Int, weight: Double)] = defensiveUnit.compactMap { id in
            guard id != credit.playerID, id != sealedID, let position = positions[id] else { return nil }
            var weight = Self.runArrivalWeight(position, yards: yards)
            if id == runSupportID || id == firstRunContact?.defenderID { weight *= 2.5 }
            return weight > 0 ? (id, weight) : nil
        }
        let total = candidates.reduce(0) { $0 + $1.weight }
        guard total > 0 else { return }
        var pick = draw.unit() * total
        var helper = candidates[candidates.count - 1].id
        for candidate in candidates {
            pick -= candidate.weight
            if pick < 0 { helper = candidate.id; break }
        }
        // About half of the NFL's helped run stops are charted as two equal assists.
        tackle = TackleCredit(playerID: credit.playerID, assistID: helper, shared: draw.unit() < 0.55)
    }
}

extension PlayEvent {
    /// How likely each kind of defender is to bring down a runner who broke the first tackle or got into the open,
    /// by the yards the run gained. The farther he got, the more the stop falls to the secondary.
    static func runFinisherWeight(_ position: Position, yards: Int) -> Double {
        switch position {
        case .edge, .dt: return yards < 10 ? 0.35 : yards < 20 ? 0.1 : 0.05
        case .lb: return yards < 10 ? 1.0 : yards < 20 ? 0.5 : 0.3
        case .s: return yards < 10 ? 1.1 : 1.5
        case .cb: return yards < 10 ? 0.8 : yards < 20 ? 1.2 : 1.4
        default: return 0
        }
    }

    /// A run that ended in the field of play was stopped by someone, even when the play resolved the runner's gain
    /// past (or without) a first contact. Credit the defender who finished it. This is box-score crediting only:
    /// it runs after the play has been resolved, draws from its own stream and never touches the result.
    mutating func creditRunFinisher(positions: [Int: Position], seed: UInt64) {
        guard kind == .run, tackle == nil, tackleEligible, points == 0, contactFumble == nil, ranOutOfBounds != true,
              offensiveHolding == nil else { return }
        // The defender the runner ran through is the one who did not make the stop.
        let beaten = firstRunContact.flatMap { $0.escaped ? $0.defenderID : nil }
        let candidates: [(id: Int, weight: Double)] = defensiveUnit.compactMap { id in
            guard id != beaten, let position = positions[id] else { return nil }
            var weight = Self.runFinisherWeight(position, yards: yards)
            if id == runSupportID { weight *= 1.5 }
            return weight > 0 ? (id, weight) : nil
        }
        let total = candidates.reduce(0) { $0 + $1.weight }
        guard total > 0 else { return }
        var draw = RandomSource(seed: seed)
        var pick = draw.unit() * total
        var finisher = candidates[candidates.count - 1].id
        for candidate in candidates {
            pick -= candidate.weight
            if pick < 0 { finisher = candidate.id; break }
        }
        tackle = TackleCredit(playerID: finisher)
    }
}
