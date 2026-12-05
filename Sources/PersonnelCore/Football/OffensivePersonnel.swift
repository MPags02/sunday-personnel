import Foundation

enum OffensivePackage: String, Codable {
    case ten = "10"
    case thirteen = "13"
    case twentyOne = "21"
    case twentyTwo = "22"
    case jumbo

    func extraSlots(twoEnds: Bool = false) -> [Position] {
        switch self {
        case .ten: [.wr, .wr, .wr, .wr]
        case .thirteen: [.wr, .te, .te, .te]
        case .twentyOne: [.wr, .wr, .te, .rb]
        case .twentyTwo: [.wr, .te, .te, .rb]
        case .jumbo: twoEnds ? [.wr, .te, .te, .ot] : [.wr, .wr, .te, .ot]
        }
    }

    var usesLeadBack: Bool { self == .twentyOne || self == .twentyTwo }

    static func call(down: Int, distance: Int, spot: Int, hurry: Bool, draw: Double) -> Self? {
        let short = distance <= 2 || spot >= 95
        let long = distance >= 7 && down >= 3
        let spread = (long || hurry) && !short
        let calls: [(Self, Double)] = [
            (.ten, spread ? 0.042 : short ? 0 : 0.011),
            (.twentyOne, spread ? 0.031 : short ? 0.112 : 0.083),
            (.twentyTwo, spread ? 0.008 : short ? 0.054 : 0.025),
            (.thirteen, spread ? 0.010 : short ? 0.075 : 0.034),
            (.jumbo, spread ? 0 : short ? 0.140 : 0.049)
        ]
        var ticket = draw
        for (package, share) in calls {
            if ticket < share { return package }
            ticket -= share
        }
        return nil
    }

    static func emptyShare(down: Int, distance: Int, spot: Int, hurry: Bool) -> Double {
        guard distance >= 4 && spot >= 8 && spot < 94 else { return 0 }
        return hurry || (down >= 3 && distance >= 6) ? 0.18 : 0.075
    }

    func passRate(from rate: Double) -> Double {
        switch self {
        case .ten: rate + (1 - rate) * 0.42
        case .twentyOne: rate * 0.88
        case .thirteen: rate * 0.80
        case .twentyTwo: rate * 0.75
        case .jumbo: rate * 0.63
        }
    }
}

extension PlayEvent {
    /// The package and the formation are separate. An empty set may have a running back split out.
    public var offensivePersonnel: String? {
        guard let personnel else { return nil }
        return personnel.offensivePackage?.rawValue ?? (personnel.twoTightEnds ? "12" : "11")
    }

    public var emptyBackfield: Bool { personnel?.emptyBackfield == true }
}
