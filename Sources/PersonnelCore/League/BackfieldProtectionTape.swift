import Foundation

/// A protection call can release the back when nobody comes. Only an assigned rush
/// tests the pickup. The reference sees the same opponents, independent of the result.
struct BackfieldProtectionTape: Codable, Equatable {
    let protectionSnaps: Int
    var assignments = 0, contacts = 0
    private var expectedContacts = 0.0, variance = 0.0, sensitivity = 0.0

    static func chart(_ player: Athlete, school: CollegeProgram, passingSnaps: Int) -> CollegeAssignment {
        let schoolIndex = CollegeProgram.all.firstIndex { $0.name == school.name } ?? 0
        var tape = RandomSource(seed: UInt64(player.id) &* 229_393 &+ UInt64(schoolIndex + 1) &* 193_939)
        let share: Double
        switch school.offense {
        case .protected: share = 0.34
        case .quick: share = 0.11
        case .zone: share = 0.19
        case .spread: share = 0.13
        }
        let protectionSnaps = Int(Double(passingSnaps) * share * (0.08 + 1.37 * tape.unit()))
        var chart = Self(protectionSnaps: protectionSnaps)
        let help = player.passProtectionHelp
        for _ in 0..<protectionSnaps {
            guard tape.unit() < 0.60 else { continue }
            let rush = 45 + 43 * tape.unit() + (tape.unit() < 0.32 ? 4 : 0)
            let neutral = ProtectionPickup.contactChance(advantage: 70 - rush)
            chart.assignments += 1
            if tape.unit() < ProtectionPickup.contactChance(advantage: help - rush) { chart.contacts += 1 }
            chart.expectedContacts += neutral
            chart.variance += neutral * (1 - neutral)
            chart.sensitivity += (ProtectionPickup.contactChance(advantage: 71 - rush)
                                  - ProtectionPickup.contactChance(advantage: 69 - rush)) / 2
        }
        return CollegeAssignment(roleName: PlayerRole.backfieldProtection.name, unit: "assigned rushers",
                                reps: chart.assignments, wins: chart.contacts, primaryWins: 0, supportingWins: 0,
                                backfieldProtection: chart)
    }

    var reading: CollegeAssignment.Reading {
        guard sensitivity > 0 else { return .init(center: 70, variance: 1_000_000) }
        return .init(center: 70 + (Double(contacts) - expectedContacts) / sensitivity,
                     variance: variance / (sensitivity * sensitivity))
    }

    var finding: String { "Got into the rusher’s path on \(contacts)/\(assignments) assigned pickups." }
    enum Assessment: String {
        case sparse = "Few pass-protection pickups on film."
        case mixed = "Can he pick up the rush consistently?"
        case strong = "Gets into the rusher’s path."
        case concern = "Can miss the rusher in protection."
    }
    var assessment: Assessment {
        guard assignments >= 10 else { return .sparse }
        let advantage = Double(contacts) - expectedContacts
        if advantage > 1.5 * sqrt(variance) { return .strong }
        if advantage < -1.5 * sqrt(variance) { return .concern }
        return .mixed
    }
}
