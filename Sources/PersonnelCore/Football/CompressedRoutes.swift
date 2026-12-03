/// Vertical routes inside the opponent's 22 (#37). The end line, the sideline and the safeties squeeze
/// the field, so the coordinator's shot menu changes: a fade to the boundary, a post across the middle
/// and a corner to the pylon, each landing in the end zone or wherever its stem reaches by the throw.
struct CompressedRoutes {
    /// The deepest spot, in yards to the goal line, where the field is compressed.
    static let reach = 21

    let goal: Int
    let shell: Coverage
    let safetyDown: Bool

    /// Whether the first read is a designed end-zone shot. Size, hands and technique at the catch point
    /// matter more than straight-line speed once the field is short.
    func offersPrimary(_ matchup: PassMatchup, split: ReceiverAlignment, down: Int, distance: Int, seed: UInt64) -> Bool {
        let receiver = matchup.receiver
        let scheme: Double
        switch matchup.attack {
        case .quick: scheme = 0.17
        case .zone: scheme = 0.20
        case .spread: scheme = 0.29
        case .protected: scheme = 0.27
        }
        let outside = split == .outside
        let placement = outside ? 1.12 : (split == .slot ? 1.0 : 0.86)
        let catchPoint = receiver.skills.hands * 0.36 + receiver.skills.technique * 0.45
            + (outside ? receiver.skills.speed : receiver.skills.power) * 0.19
        let receiverFit = 0.82 + (catchPoint - 65) * 0.008 + receiver.style.vertical * 0.27
        let passerFit = 0.80 + matchup.quarterback.style.vertical * 0.35
        // Press man leaves the outside receiver alone against the boundary; a safety in the box opens the middle.
        let look = outside && shell == .press ? 1.18 : (safetyDown && !outside ? 1.12 : (shell == .quarters ? 0.92 : 1.0))
        // Outside goal-to-go, a short conversion is the nearer target on a money down.
        let situation = down >= 3 && distance <= 3 && distance < goal ? 0.72 : 1.0
        var choice = RandomSource(seed: seed ^ 0x47d0951c372a9e67)
        return choice.unit() < scheme * placement * receiverFit * passerFit * look * situation
    }

    func landmark(for receiver: Athlete, at split: ReceiverAlignment, seed: UInt64) -> VerticalLandmark {
        var call = RandomSource(seed: seed ^ 0x40fa8a622f727b19)
        let outside = split == .outside
        let room = Double(goal)
        // The fade needs the boundary, the post needs room to cross before the end line and safeties,
        // and the corner is the inside receiver's and tight end's break to the pylon.
        let fade = (outside ? 0.62 : (split == .attached ? 0.24 : 0.34)) * (shell == .press ? 1.18 : 0.94)
        let middle = safetyDown ? 1.18 : (shell == .quarters ? 0.80 : 1.0)
        let post = (outside ? 0.22 : (split == .attached ? 0.26 : 0.38)) * middle * min(1, room / 6)
        let corner = (outside ? 0.16 : (split == .attached ? 0.50 : 0.30)) * min(1, (room + 3) / 7)
        let kind = call.unit() * (fade + post + corner)
        let pattern: VerticalPattern = kind < fade ? .go : (kind < fade + post ? .post : .corner)

        let landing = call.unit(), stem = call.unit()
        // Where the route meets the ball: inside the end zone, unless the stem is still short of it at the throw.
        let endZone: Double, reach: Double, base: Double, perYard: Double
        switch pattern {
        case .go:
            endZone = room + 2 + 6.5 * landing
            reach = 14 + 18 * stem
            (base, perYard) = (1.20, 0.060)
        case .post:
            endZone = room + 1 + 5.5 * landing
            reach = 11 + 16 * stem
            (base, perYard) = (1.98, 0.043)
        case .corner:
            endZone = room + 2 + 6 * landing
            reach = 13 + 16 * stem
            (base, perYard) = (2.02, 0.043)
        }
        let depth = min(goal + 9, max(1, Int(min(endZone, reach).rounded())))
        let technique = (receiver.skills.technique - 70) * 0.004
        let pace = (receiver.skills.speed - 70) * Double(depth) * 0.00025
        let time = base + Double(depth) * perYard + (call.unit() - 0.5) * 0.66 - technique - pace
        return VerticalLandmark(pattern: pattern, depth: depth, window: max(1.15, time))
    }
}
