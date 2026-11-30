import Foundation

public struct TackleCredit: Codable, Equatable {
    public let playerID: Int
    public var assistID: Int? = nil
}

public struct TackleLine: Codable, Equatable {
    public var solo = 0, withAssist = 0, assists = 0
    public var puntReturnStops = 0

    mutating func add(_ sample: Self) {
        solo += sample.solo
        withAssist += sample.withAssist
        assists += sample.assists
        puntReturnStops += sample.puntReturnStops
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
        if puntReturnStops > 0 {
            rows.append(("Recorded special teams tackles", "\(puntReturnStops) · punt returns under 10 yd"))
        }
        return rows
    }

    var facts: [String] { statFacts.map { $0.label + " · " + $0.value } }
}

extension PlayerLine {
    enum TackleRole { case solo, primaryWithHelp, assist, puntCoverage }

    mutating func recordTackle(_ role: TackleRole) {
        if recordedTackles == nil { recordedTackles = TackleLine() }
        switch role {
        case .solo: recordedTackles?.solo += 1
        case .primaryWithHelp: recordedTackles?.withAssist += 1
        case .assist: recordedTackles?.assists += 1
        case .puntCoverage: recordedTackles?.puntReturnStops += 1
        }
    }
}

extension PlayEvent {
    var tackleEligible: Bool {
        guard points == 0, readOption?.slid != true else { return false }
        if let loose = contactFumble, kind != .sack, loose.forcedBy == nil { return false }
        if ranOutOfBounds == true {
            guard kind == .run, readOption == nil, shortYardage == nil, sneak == nil,
                  let stop = runRead?.openStop, stop.forcedOut, defensiveUnit.contains(stop.defenderID) else { return false }
            return tackle.map { $0.playerID == stop.defenderID && $0.assistID == nil } ?? true
        }
        switch kind {
        case .run, .scramble, .completion, .sack, .punt: return true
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
            if let pursuit = pass?.catchPursuit, pursuit.supportTacklerID != nil {
                pass?.catchPursuit = pursuit.beatenDefenderID.map { CatchPursuit(beatenDefenderID: $0, supportTacklerID: nil) }
            }
        }
        guard tackleEligible else {
            tackle = nil
            return
        }
        // The defender who dislodges the ball earns a tackle or an assist.
        // Falling on a loose ball adds no separate tackle after the recovery.
        if kind != .sack, let forcer = contactFumble?.forcedBy, defensiveUnit.contains(forcer) {
            if tackle?.playerID != forcer && tackle?.assistID != forcer { tackle = TackleCredit(playerID: forcer) }
            return
        }
        switch kind {
        case .completion:
            break // The actual receiving-run resolver provided the player who completed the stop.
        case .run:
            let first = runRead?.openStop?.defenderID ?? firstRunTacklerID
            if tackle?.playerID != first { tackle = first.map { TackleCredit(playerID: $0) } }
        case .scramble:
            if let id = pass?.scrambleTacklerID { tackle = TackleCredit(playerID: id) }
        case .sack:
            if let finish = pass?.sackFinish { tackle = TackleCredit(playerID: finish.firstID, assistID: finish.tackleAssistID ?? finish.sharedID) }
        case .punt:
            if let id = puntStopID, returnerID != nil { tackle = TackleCredit(playerID: id) }
        default:
            tackle = nil
        }
    }
}
