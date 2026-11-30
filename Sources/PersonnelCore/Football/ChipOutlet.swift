extension Athlete {
    /// The back comes from depth. An attached end can turn straight into the flat after contact.
    var chipOutletTime: Double {
        let breakTime = position == .rb ? 2.38 : 2.14
        return min(2.75, max(1.76, breakTime - (skills.awareness - 65) * 0.005 - (skills.speed - 65) * 0.004))
    }

    func calledToChipAndRelease(in attack: Attack, draw: Double) -> Bool {
        guard position == .te || position == .rb else { return false }
        let share: Double
        switch attack {
        case .protected: share = 0.24
        case .spread: share = 0.49
        case .zone: share = 0.57
        case .quick: share = 0.64
        }
        let receiving = (skills.hands - passProtectionHelp) * 0.004
        return draw < min(0.82, max(0.06, share + receiving - (position == .rb ? 0.17 : 0)))
    }
}
