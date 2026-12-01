import Foundation

enum InGameInjury {
    /// Participation always carries some exposure. A carry, catch or sack raises it on this snap.
    static func player(in unit: [Athlete], offense: Bool, passer: Int, play: PlayEvent, draw: Double) -> Athlete {
        var exposure: [Int: Double] = [:]
        if offense {
            exposure[passer] = play.pass?.pressured == true ? 0.9 : 0.55
            let involved: Int?
            switch play.kind {
            case .run, .scramble, .fumble: involved = play.carrierID
            case .completion: involved = play.targetID
            case .sack: involved = passer
            default: involved = nil
            }
            if let involved { exposure[involved] = play.readOption?.slid == true || play.pass?.scrambleSlide == true ? 0.85 : 2.5 }
        } else if let contact = play.firstRunContact {
            exposure[contact.defenderID] = 1.65
        } else if let defender = play.defenderID, [.sack, .fumble, .interception].contains(play.kind) {
            exposure[defender] = 1.65
        }
        let weights = unit.map { exposure[$0.id] ?? 1 }
        var ticket = draw * weights.reduce(0, +)
        for (player, weight) in zip(unit, weights) {
            ticket -= weight
            if ticket < 0 { return player }
        }
        return unit[unit.count - 1]
    }

    static func weeks(draw: Double, treatment: Double, kicking: Bool, age: Int) -> Int {
        if kicking {
            // Specialist surveillance found mostly brief absences, with a small long-rehab group.
            if draw >= 0.93 { return 8 + Int((draw - 0.93) / 0.07 * 20) }
            let shorter = Int(pow(draw / 0.93, 1.8) * 7 - (treatment - 0.65))
            return max(0, shorter + (age > 30 && shorter >= 1 ? 1 : 0))
        }
        if draw >= 0.95 { return 18 + Int((draw - 0.95) / 0.05 * 37) }
        if draw >= 0.90 { return 8 + Int((draw - 0.90) / 0.05 * 10) }
        return max(0, Int(pow(draw, 2) * 10 - treatment * 1.5))
    }
}
